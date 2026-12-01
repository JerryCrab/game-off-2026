class_name ShooterRogueHUD
extends Control
## 肉鸽战斗 HUD（v0.6.48 起不再有侧边栏）：地图铺满屏幕，信息叠在四角。
## - 左上：生命条和红、绿、蓝三条颜料槽，槽下面一排强化图标（鼠标悬停显示说明）。
## - 右下：武器轮换预览（ShooterWeaponCarousel），换武器时上下滚动。
## - 顶部：路线图和 Boss 血条；右上：房间名和波次。
## - 底部中间：横幅、提示、拾取说明（make_room_footer）。
## 玩家走到左上或右下的面板下面时，面板变淡，不挡视线。

const PANEL := Color("#142128")
const BORDER := Color("#405b64")
const GOLD := Color("#f2c14e")
const TEXT := Color("#d8e8eb")
const DIM := Color("#839da3")
const HEALTH := Color("#41d6bf")
const OUTLINE := Color("#0b1418")
const DESIGN_SIZE := Vector2i(1408, 840)
## 房间居中摆放时的左上角（visual_lab 的 HUD 展示页按这个摆地图）。
const BOARD_POSITION := (Vector2(DESIGN_SIZE) - RogueArena.ROOM.size) * 0.5
const MARGIN := 16.0
const BAR_WIDTH := 236.0
const HEALTH_BAR_HEIGHT := 18.0
const PIGMENT_BAR_HEIGHT := 13.0
const BAR_GAP := 6.0
const BAR_LABEL_WIDTH := 34.0
const VITALS_BOUNDS := Rect2(MARGIN, MARGIN, BAR_WIDTH + BAR_LABEL_WIDTH + 16.0,
	HEALTH_BAR_HEIGHT + 3.0 * (PIGMENT_BAR_HEIGHT + BAR_GAP) + 16.0)
const UPGRADE_SIZE := 30.0
const UPGRADE_COLUMNS := 8
const UPGRADE_TOP := VITALS_BOUNDS.end.y + 6.0
const CAROUSEL_SIZE := Vector2(204, 178)
const CAROUSEL_BOUNDS := Rect2(Vector2(DESIGN_SIZE) - CAROUSEL_SIZE - Vector2(MARGIN, MARGIN), CAROUSEL_SIZE)
const ROOM_INFO_BOUNDS := Rect2(DESIGN_SIZE.x - MARGIN - 300.0, MARGIN, 300.0, 90.0)
const ROUTE_BOUNDS := Rect2(DESIGN_SIZE.x * 0.5 - 260.0, MARGIN, 520.0, 50.0)
const BOSS_BOUNDS := Rect2(DESIGN_SIZE.x * 0.5 - 280.0, ROUTE_BOUNDS.end.y + 6.0, 560.0, 34.0)
const FOOTER_TEXT_SIZE := 18
const FOOTER_BANNER_SIZE := 20
const FOOTER_BOUNDS := Rect2(DESIGN_SIZE.x * 0.5 - 420.0, DESIGN_SIZE.y - 196.0, 840.0, 186.0)
## 玩家在面板下面时，面板淡到这个透明度。
const OCCLUDED_ALPHA := 0.3

var room_label: Label
var _health: Label
var _pigment_labels: Array[Label] = []
var _bar_labels: Array[Label] = []
var _upgrade_icons: GridContainer
var _boss_label: Label
var _room_details: Label
var _room_phase: Label
var _route_map: Control
var _carousel: ShooterWeaponCarousel
var _vitals: Control
var _boss_progress := -1.0
var _health_ratio := 0.0
var _ratios: Array[float] = [0.0, 0.0, 0.0]
var _route: Array[Dictionary]
var _route_step := 0
var _endless_stage := 0
var _displayed_color := -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(DESIGN_SIZE)
	_vitals = Control.new()
	_vitals.name = "PlayerVitals"
	_vitals.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vitals.position = VITALS_BOUNDS.position
	_vitals.size = VITALS_BOUNDS.size
	_vitals.draw.connect(_draw_vitals)
	add_child(_vitals)
	var top := 8.0
	_health = _bar_label(top, HEALTH_BAR_HEIGHT, 13, "PlayerHealth")
	var health_tag := _side_tag("", top, HEALTH_BAR_HEIGHT, HEALTH)
	GameText.bind_text(health_tag, "血")
	_bar_labels.append(health_tag)
	top += HEALTH_BAR_HEIGHT + BAR_GAP
	for index in range(3):
		var hue := ShooterColor.PIGMENTS[index]
		_pigment_labels.append(_bar_label(top, PIGMENT_BAR_HEIGHT, 11, "PlayerPigment%d" % index))
		_bar_labels.append(_side_tag(["R", "G", "B"][index], top, PIGMENT_BAR_HEIGHT, ShooterColor.PALETTE[hue]))
		top += PIGMENT_BAR_HEIGHT + BAR_GAP
	_upgrade_icons = GridContainer.new()
	_upgrade_icons.name = "UpgradeInventory"
	_upgrade_icons.columns = UPGRADE_COLUMNS
	_upgrade_icons.position = Vector2(MARGIN + 8.0, UPGRADE_TOP)
	_upgrade_icons.add_theme_constant_override("h_separation", 5)
	_upgrade_icons.add_theme_constant_override("v_separation", 5)
	add_child(_upgrade_icons)
	_carousel = ShooterWeaponCarousel.new()
	_carousel.position = CAROUSEL_BOUNDS.position
	_carousel.size = CAROUSEL_BOUNDS.size
	add_child(_carousel)
	var room_info := VBoxContainer.new()
	room_info.name = "RoomInfo"
	room_info.position = ROOM_INFO_BOUNDS.position
	room_info.size = ROOM_INFO_BOUNDS.size
	room_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	room_info.add_theme_constant_override("separation", 2)
	add_child(room_info)
	room_label = _info_label(room_info, 16, TEXT, "RoomStatus")
	_room_phase = _info_label(room_info, 14, GOLD, "RoomPhase")
	_room_phase.hide()
	## 关卡介绍不再显示（侧边栏去掉了），文字仍保留给测试和以后的界面用。
	_room_details = _info_label(room_info, 14, DIM, "RoomDetails")
	_room_details.hide()
	_route_map = Control.new()
	_route_map.name = "RouteMap"
	_route_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_route_map.position = ROUTE_BOUNDS.position
	_route_map.size = ROUTE_BOUNDS.size
	_route_map.draw.connect(_draw_route)
	add_child(_route_map)
	_boss_label = _label("", BOSS_BOUNDS.position, Vector2(BOSS_BOUNDS.size.x, 20), 15, TEXT, "BossStatus")
	_boss_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_label.hide()


func _label(value: String, at: Vector2, extent: Vector2, font_size: int, tint: Color, id := "") -> Label:
	var label := Label.new()
	if not id.is_empty():
		label.name = id
	label.text = value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.position = at
	label.size = extent
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	label.add_theme_color_override("font_outline_color", OUTLINE)
	label.add_theme_constant_override("outline_size", 5)
	add_child(label)
	return label


## 数值写在条里面，靠右。
func _bar_label(top: float, height: float, font_size: int, id: String) -> Label:
	var label := _label("", Vector2(8.0, top), Vector2(BAR_WIDTH - 6.0, height), font_size, TEXT, id)
	label.reparent(_vitals, false)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_constant_override("outline_size", 4)
	return label


## 条右边的「血 / R / G / B」。
func _side_tag(value: String, top: float, height: float, tint: Color) -> Label:
	var label := _label(value, Vector2(8.0 + BAR_WIDTH + 6.0, top - 3.0), Vector2(BAR_LABEL_WIDTH, height + 6.0),
		15, tint)
	label.reparent(_vitals, false)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label


func _info_label(column: Control, font_size: int, tint: Color, id: String) -> Label:
	var label := _label("", Vector2.ZERO, Vector2.ZERO, font_size, tint, id)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.reparent(column, false)
	return label


## run_step 在暗门房间里仍停在主线那一关。
func set_route(rooms: Array[Dictionary], step: int, endless_stage: int = 0) -> void:
	_route = rooms
	_route_step = step
	_endless_stage = endless_stage
	_route_map.queue_redraw()


func set_room_description(text: String) -> void:
	_room_details.text = text


func refresh_language(inventory: ShooterUpgradeInventory) -> void:
	GameText.refresh_texts(_vitals)
	_route_map.queue_redraw()
	_carousel.queue_redraw()
	refresh_upgrades(inventory)


func set_boss(name_text: String, health: float, maximum: float, phase: String) -> void:
	_boss_progress = clampf(health / maximum, 0.0, 1.0) if maximum > 0.0 else -1.0
	_boss_label.visible = _boss_progress >= 0.0
	_boss_label.text = "%s   %s / %s" % [name_text, _number(health), _number(maximum)]
	if not phase.is_empty():
		_boss_label.text += "   ·   " + phase
	_room_phase.text = "%s · %s" % [name_text, phase] if _boss_progress >= 0.0 else ""
	queue_redraw()


func refresh_player(player: ShooterPlayer) -> void:
	_health.text = "%s / %d" % [_number(player.health), player.max_health]
	var health_ratio := clampf(player.health / player.max_health, 0.0, 1.0)
	if _health_ratio != health_ratio:
		_health_ratio = health_ratio
		_vitals.queue_redraw()
	if _displayed_color != player.combat_color:
		_displayed_color = player.combat_color
		_vitals.queue_redraw()
	for index in range(3):
		var hue := ShooterColor.PIGMENTS[index]
		var amount := player.pigment_amount(hue)
		var limit := player.pigment_limit(hue)
		_pigment_labels[index].text = "%s / %s" % [_number(amount), _number(limit)]
		var ratio := clampf(amount / limit, 0.0, 1.0) if limit > 0.0 else 0.0
		if _ratios[index] != ratio:
			_ratios[index] = ratio
			_vitals.queue_redraw()
	var slots := player.weapon_slots()
	if slots.is_empty():
		slots.append(player.weapon)
	_carousel.show_slots(slots, player.weapon, player.player_state.rainbow_ammo)


## 玩家在屏幕上的位置：在左上或右下面板下面时把面板调淡。
func set_player_screen_position(at: Vector2) -> void:
	var near := Vector2(26, 26)
	var top_left := Rect2(Vector2.ZERO, Vector2(VITALS_BOUNDS.end.x, _upgrade_icons.get_rect().end.y)).grow_individual(
		0, 0, near.x, near.y)
	var vitals_alpha := OCCLUDED_ALPHA if top_left.has_point(at) else 1.0
	_vitals.modulate.a = move_toward(_vitals.modulate.a, vitals_alpha, 0.12)
	_upgrade_icons.modulate.a = _vitals.modulate.a
	var carousel_alpha := OCCLUDED_ALPHA if CAROUSEL_BOUNDS.grow(near.x).has_point(at) else 1.0
	_carousel.modulate.a = move_toward(_carousel.modulate.a, carousel_alpha, 0.12)


## 底部中间的消息区：文字靠下，多了可以滚动，不会盖住整张地图。
static func make_room_footer(parent: Node) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = "RoomMessageScroll"
	scroll.position = FOOTER_BOUNDS.position
	scroll.size = FOOTER_BOUNDS.size
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(scroll)
	var footer := VBoxContainer.new()
	footer.name = "RoomMessages"
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.custom_minimum_size.y = FOOTER_BOUNDS.size.y
	footer.alignment = BoxContainer.ALIGNMENT_END
	footer.add_theme_constant_override("separation", 0)
	scroll.add_child(footer)
	return footer


func refresh_upgrades(inventory: ShooterUpgradeInventory) -> void:
	for child in _upgrade_icons.get_children():
		_upgrade_icons.remove_child(child)
		child.queue_free()
	var stacks := inventory.snapshot()
	for id in stacks:
		var upgrade := inventory.definition(id)
		var badge := Control.new()
		badge.name = String(id)
		badge.custom_minimum_size = Vector2(UPGRADE_SIZE, UPGRADE_SIZE)
		badge.mouse_filter = Control.MOUSE_FILTER_STOP
		badge.tooltip_text = GameText.f("%s（%d 层）\n%s", [upgrade.display_title(), stacks[id], upgrade.display_description()])
		badge.draw.connect(_draw_upgrade_badge.bind(badge, upgrade, int(stacks[id])))
		_upgrade_icons.add_child(badge)


func _draw_upgrade_badge(badge: Control, upgrade: ShooterUpgrade, stacks: int) -> void:
	var rare := upgrade.rarity == ShooterUpgrade.RARE
	var center := badge.size * 0.5
	var radius := UPGRADE_SIZE * 0.5 - 1.0
	badge.draw_circle(center, radius, Color(PANEL, 0.85), true, -1.0, true)
	badge.draw_circle(center, radius, GOLD if rare else BORDER, false, 1.5, true)
	if upgrade.icon != null:
		badge.draw_texture_rect(upgrade.icon, Rect2(center - Vector2(10, 10), Vector2(20, 20)), false)
	else:
		badge.draw_string(ThemeDB.fallback_font, Vector2(0, center.y + 5), GameText.t("稀") if rare else GameText.t("能"),
			HORIZONTAL_ALIGNMENT_CENTER, badge.size.x, 13, GOLD if rare else TEXT)
	if stacks > 1:
		var font := ThemeDB.fallback_font
		var at := Vector2(badge.size.x - 13, badge.size.y + 1)
		badge.draw_string_outline(font, at, str(stacks), HORIZONTAL_ALIGNMENT_RIGHT, 14, 11, 4, OUTLINE)
		badge.draw_string(font, at, str(stacks), HORIZONTAL_ALIGNMENT_RIGHT, 14, 11, TEXT)


static func _number(value: float) -> String:
	return String.num(value, 2).trim_suffix(".0")


func _draw_vitals() -> void:
	_vitals.draw_rect(Rect2(Vector2.ZERO, _vitals.size), Color(PANEL, 0.55))
	var top := 8.0
	_bar(Rect2(8.0, top, BAR_WIDTH, HEALTH_BAR_HEIGHT), _health_ratio, HEALTH)
	top += HEALTH_BAR_HEIGHT + BAR_GAP
	for index in range(3):
		var hue := ShooterColor.PIGMENTS[index]
		var bounds := Rect2(8.0, top, BAR_WIDTH, PIGMENT_BAR_HEIGHT)
		_bar(bounds, _ratios[index], ShooterColor.PALETTE[hue])
		## 当前颜色的槽描金边。
		if _displayed_color == hue:
			_vitals.draw_rect(bounds.grow(1.5), GOLD, false, 1.5)
		top += PIGMENT_BAR_HEIGHT + BAR_GAP


func _bar(bounds: Rect2, ratio: float, tint: Color) -> void:
	_vitals.draw_rect(bounds, Color("#1c2b31"))
	var fill := bounds
	fill.size.x *= ratio
	if fill.size.x > 0.0:
		_vitals.draw_rect(fill, tint)
	_vitals.draw_rect(bounds, Color(BORDER, 0.9), false, 1.0)


func _draw() -> void:
	if _boss_progress >= 0.0:
		var bar := Rect2(BOSS_BOUNDS.position + Vector2(0, 22), Vector2(BOSS_BOUNDS.size.x, 9))
		draw_rect(bar.grow(2.0), Color(PANEL, 0.8))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * _boss_progress, bar.size.y)), Color("#ee777b"))
		draw_rect(bar, Color(BORDER, 0.9), false, 1.0)


func _draw_route() -> void:
	if _route.is_empty():
		return
	var campaign := _endless_stage == 0
	var node_count := _route.size() + int(campaign)
	var spacing := minf(100.0, (ROUTE_BOUNDS.size.x - 50.0) / maxi(1, node_count - 1))
	var first := Vector2((ROUTE_BOUNDS.size.x - spacing * (node_count - 1)) * 0.5, 17.0)
	for index in range(node_count - 1):
		var at := first + Vector2(spacing * index, 0.0)
		_route_map.draw_line(at, at + Vector2(spacing, 0.0), HEALTH.darkened(0.45) if index < _route_step else BORDER, 2.0, true)
	for index in range(node_count):
		var entry := _route[index] if index < _route.size() else {"id": GameText.t("终")}
		var at := first + Vector2(spacing * index, 0.0)
		var current := index == _route_step
		var tint := GOLD if current else (HEALTH if index < _route_step else DIM)
		var fill := Color("#40262b") if entry.get("type") == "boss" else PANEL
		_route_map.draw_circle(at, 14.0, fill, true, -1.0, true)
		_route_map.draw_circle(at, 14.0, tint, false, 3.0 if current else 1.4, true)
		_route_map.draw_string(ThemeDB.fallback_font, at + Vector2(-14, 5), str(entry["id"]),
			HORIZONTAL_ALIGNMENT_CENTER, 28.0, 13, tint)
	if not campaign:
		_route_map.draw_string(ThemeDB.fallback_font, Vector2(0, ROUTE_BOUNDS.size.y - 2.0),
			GameText.f("无尽第 %d 大关", _endless_stage), HORIZONTAL_ALIGNMENT_CENTER, ROUTE_BOUNDS.size.x, 15, TEXT)
