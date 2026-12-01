class_name ShooterRogueHUD
extends Control

const WeaponThumbnail := preload("res://scripts/weapon_thumbnail.gd")

const PANEL := Color("#142128")
const BORDER := Color("#405b64")
const GOLD := Color("#f2c14e")
const TEXT := Color("#d8e8eb")
const DIM := Color("#839da3")
const HEALTH := Color("#41d6bf")
const DESIGN_SIZE := Vector2i(1408, 840)
const BOARD_POSITION := (Vector2(DESIGN_SIZE) - RogueArena.ROOM.size) * 0.5
const PANEL_BOUNDS := Rect2(20, BOARD_POSITION.y, BOARD_POSITION.x - 40, RogueArena.ROOM.size.y)
const PANEL_PADDING := 14.0
const PANEL_CONTENT_WIDTH := PANEL_BOUNDS.size.x - 2.0 * PANEL_PADDING
const GROUP_GAP := 21.0
const PIGMENT_BAR_TOP := 165.0
const PIGMENT_ROW_HEIGHT := 43.0
const PIGMENT_BAR_HEIGHT := 6.0
const WEAPON_TITLE_TOP := PIGMENT_BAR_TOP + 2.0 * PIGMENT_ROW_HEIGHT + PIGMENT_BAR_HEIGHT + GROUP_GAP
const MAX_COMBAT_STATUS_HEIGHT := 46.0
const FOOTER_TEXT_SIZE := 18
const FOOTER_BANNER_SIZE := 20
const ROUTE_BOUNDS := Rect2(BOARD_POSITION.x, 4, RogueArena.ROOM.size.x, 51)
const SIDE_BOUNDS := Rect2(BOARD_POSITION.x + RogueArena.ROOM.size.x + 44, BOARD_POSITION.y,
	BOARD_POSITION.x - 64, RogueArena.ROOM.size.y)
const FOOTER_BOUNDS := Rect2(BOARD_POSITION + Vector2(0, RogueArena.ROOM.size.y + 4),
	Vector2(RogueArena.ROOM.size.x, DESIGN_SIZE.y - BOARD_POSITION.y - RogueArena.ROOM.size.y - 4))
const BOSS_BOUNDS := Rect2(BOARD_POSITION.x, 80, RogueArena.ROOM.size.x, 22)

var room_label: Label
var _health: Label
var _color: Label
var _stats: Label
var _statuses: Label
var _status_scroll: ScrollContainer
var _upgrade_heading: Label
var _upgrade_scroll: ScrollContainer
var _upgrade_icons: GridContainer
var _empty_upgrades: Label
var _boss_label: Label
var _room_details: Label
var _room_phase: Label
var _weapon_slots: GridContainer
var _shown_weapons: Array[ShooterWeapon] = []
var _equipped_weapon: ShooterWeapon
var _boss_progress := -1.0
var _health_ratio := 0.0
var _ratios: Array[float] = [0.0, 0.0, 0.0]
var _pigment_labels: Array[Label]
var _route: Array[Dictionary]
var _route_step := 0
var _endless_stage := 0
var _displayed_color := -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel_label(GameText.t("玩家状态"), 20, 25, 19, TEXT)
	_health = _panel_label("", 56, 22, 16, HEALTH, "PlayerHealth")
	_color = _panel_label("", 104, 24, 17, TEXT, "PlayerColor")
	for index in range(3):
		var hue := ShooterColor.PIGMENTS[index]
		_pigment_labels.append(_panel_label("", 141 + index * PIGMENT_ROW_HEIGHT, 20, 15,
			ShooterColor.PALETTE[hue], "PlayerPigment%d" % index))
	_panel_label(GameText.t("武器"), WEAPON_TITLE_TOP, 19, 15, TEXT, "WeaponHeading")
	_weapon_slots = GridContainer.new()
	_weapon_slots.name = "WeaponThumbnails"
	_weapon_slots.columns = 6
	_weapon_slots.add_theme_constant_override("h_separation", 1)
	_weapon_slots.position = PANEL_BOUNDS.position + Vector2(PANEL_PADDING, WEAPON_TITLE_TOP + 25.0)
	add_child(_weapon_slots)
	_stats = _panel_label("", 0, 0, 14, TEXT, "WeaponStats")
	_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_scroll = ScrollContainer.new()
	_status_scroll.name = "CombatStatusScroll"
	_status_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_status_scroll)
	_statuses = _side_label(_status_scroll, 15, GOLD, "CombatStatuses")
	_statuses.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_upgrade_heading = _panel_label(GameText.t("强化与遗物"), 0, 23, 15, DIM, "UpgradeHeading")
	_empty_upgrades = _panel_label(GameText.t("暂无强化"), 0, 26, 14, DIM)
	_upgrade_scroll = ScrollContainer.new()
	_upgrade_scroll.name = "UpgradeInventory"
	_upgrade_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_upgrade_scroll)
	_upgrade_icons = GridContainer.new()
	_upgrade_icons.columns = 4
	_upgrade_scroll.add_child(_upgrade_icons)
	var room_info := VBoxContainer.new()
	room_info.position = SIDE_BOUNDS.position + Vector2(12, 15)
	room_info.size = SIDE_BOUNDS.size - Vector2(24, 27)
	room_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	room_info.add_theme_constant_override("separation", 12)
	add_child(room_info)
	room_label = _side_label(room_info, 19, TEXT, "RoomStatus")
	_room_phase = _side_label(room_info, 15, GOLD, "RoomPhase")
	_room_phase.hide()
	_room_details = _side_label(room_info, 15, TEXT, "RoomDetails")
	_boss_label = _label("", BOSS_BOUNDS.position + Vector2(9, 1),
		Vector2(BOSS_BOUNDS.size.x - 18, 20), 14, TEXT, "BossStatus")
	_boss_label.hide()


func _panel_label(value: String, top: float, height: float, font_size: int, tint: Color, id := "") -> Label:
	return _label(value, PANEL_BOUNDS.position + Vector2(PANEL_PADDING, top),
		Vector2(PANEL_CONTENT_WIDTH, height), font_size, tint, id)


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
	add_child(label)
	return label


func _side_label(column: Control, font_size: int, tint: Color, id: String) -> Label:
	var label := _label("", Vector2.ZERO, Vector2.ZERO, font_size, tint, id)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.reparent(column, false)
	return label


## run_step stays on the parent room during a hidden encounter.
func set_route(rooms: Array[Dictionary], step: int, endless_stage: int = 0) -> void:
	_route = rooms
	_route_step = step
	_endless_stage = endless_stage
	queue_redraw()


func set_room_description(text: String) -> void:
	_room_details.text = text


func set_boss(name_text: String, health: float, maximum: float, phase: String) -> void:
	_boss_progress = clampf(health / maximum, 0.0, 1.0) if maximum > 0.0 else -1.0
	_boss_label.visible = _boss_progress >= 0.0
	_boss_label.text = "%s   %s / %s" % [name_text, _number(health), _number(maximum)]
	_room_phase.text = "%s · %s" % [name_text, phase] if _boss_progress >= 0.0 else ""
	_room_phase.visible = _boss_progress >= 0.0
	queue_redraw()


func refresh_player(player: ShooterPlayer) -> void:
	_health.text = GameText.f("生命   %s / %d", [_number(player.health), player.max_health])
	var health_ratio := clampf(player.health / player.max_health, 0.0, 1.0)
	if _health_ratio != health_ratio:
		_health_ratio = health_ratio
		queue_redraw()
	if _displayed_color != player.combat_color:
		_displayed_color = player.combat_color
		_color.text = GameText.t("当前颜色   ") + ShooterColor.LABELS[player.combat_color]
		_color.add_theme_color_override("font_color", ShooterColor.PALETTE[player.combat_color])
	for index in range(3):
		var hue := ShooterColor.PIGMENTS[index]
		var amount := player.pigment_amount(hue)
		var limit := player.pigment_limit(hue)
		_pigment_labels[index].text = "%s   %s / %s" % [ShooterColor.LABELS[hue], _number(amount), _number(limit)]
		var ratio := clampf(amount / limit, 0.0, 1.0)
		if _ratios[index] != ratio:
			_ratios[index] = ratio
			queue_redraw()
	var weapon := player.configured_weapon()
	var base_speed := player.movement_speed_limit(false)
	var fire_speed := player.movement_speed_limit(true)
	var speed := GameText.f("移速  %s px/s", _number(base_speed))
	if not is_equal_approx(base_speed, fire_speed):
		speed += GameText.f("\n攻击时移速  %s px/s", _number(fire_speed))
	var damage := GameText.f("攻击力  %s", _number(player.weapon_output(weapon)))
	if weapon.projectile_count > 1:
		damage += GameText.f(" / 颗 · %d 颗", weapon.projectile_count)
	var interval := GameText.f("攻击间隔  %s s", _number(player.player_state.attack_interval(weapon)))
	if weapon.windup > 0.0:
		interval += GameText.f("\n攻击前摇  %s 秒", _number(player.player_state.attack_windup(weapon)))
	_refresh_weapon_icons(player)
	_stats.text = "%s\n%s\n%s" % [speed, damage, interval]
	var statuses := player.timed_combat_statuses()
	var lines: PackedStringArray = []
	for status in statuses:
		if statuses[status] > 0.0:
			lines.append(GameText.f("%s  %.1f 秒", [status, ceilf(statuses[status] * 10.0) / 10.0]))
	_statuses.text = "\n".join(lines)
	_layout_sidebar()


func _layout_sidebar() -> void:
	var stats_top := _weapon_slots.position.y + _weapon_slots.get_combined_minimum_size().y + GROUP_GAP
	_stats.position.y = stats_top
	_stats.size.y = _stats.get_minimum_size().y
	var status_top := stats_top + _stats.size.y + GROUP_GAP
	var status_height := 0.0 if _statuses.text.is_empty() else minf(
		_statuses.get_minimum_size().y, MAX_COMBAT_STATUS_HEIGHT)
	_status_scroll.position = Vector2(_stats.position.x, status_top)
	_status_scroll.size = Vector2(PANEL_CONTENT_WIDTH, status_height)
	_status_scroll.visible = status_height > 0.0
	_upgrade_heading.position.y = status_top
	if _status_scroll.visible:
		_upgrade_heading.position.y += status_height + GROUP_GAP
	var list_top := _upgrade_heading.get_rect().end.y + 6.0
	_empty_upgrades.position.y = list_top + 3.0
	_upgrade_scroll.position = Vector2(_stats.position.x, list_top)
	_upgrade_scroll.size = Vector2(PANEL_CONTENT_WIDTH, maxf(0.0, PANEL_BOUNDS.end.y - PANEL_PADDING - list_top))


## Keep the map free of message text even when several messages wrap at once.
static func make_room_footer(parent: Node) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = "RoomMessageScroll"
	scroll.position = FOOTER_BOUNDS.position
	scroll.size = FOOTER_BOUNDS.size
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	var footer := VBoxContainer.new()
	footer.name = "RoomMessages"
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_theme_constant_override("separation", 0)
	scroll.add_child(footer)
	return footer


func refresh_upgrades(inventory: ShooterUpgradeInventory) -> void:
	for child in _upgrade_icons.get_children():
		_upgrade_icons.remove_child(child)
		child.queue_free()
	var stacks := inventory.snapshot()
	_empty_upgrades.visible = stacks.is_empty()
	for id in stacks:
		var upgrade := inventory.definition(id)
		var badge := Panel.new()
		badge.name = String(id)
		badge.custom_minimum_size = Vector2(30, 37)
		badge.tooltip_text = GameText.f("%s（%d 层）\n%s", [upgrade.title, stacks[id], upgrade.description])
		_upgrade_icons.add_child(badge)
		var icon := TextureRect.new()
		icon.texture = upgrade.icon
		icon.position = Vector2(4, 0)
		icon.size = Vector2(22, 22)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.add_child(icon)
		if upgrade.icon == null:
			var mark := Label.new()
			mark.text = GameText.t("稀") if upgrade.rarity == ShooterUpgrade.RARE else GameText.t("能")
			mark.size = Vector2(30, 22)
			mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			mark.add_theme_color_override("font_color", GOLD if upgrade.rarity == ShooterUpgrade.RARE else TEXT)
			mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
			badge.add_child(mark)
		var count := Label.new()
		count.text = "×%d" % stacks[id]
		count.position = Vector2(0, 20)
		count.size.x = 30
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		count.add_theme_font_size_override("font_size", 12)
		count.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.add_child(count)


func _refresh_weapon_icons(player: ShooterPlayer) -> void:
	var slots := player.weapon_slots()
	if slots.is_empty():
		slots.append(player.weapon)
	if slots == _shown_weapons and player.weapon == _equipped_weapon:
		return
	_shown_weapons = slots
	_equipped_weapon = player.weapon
	for old in _weapon_slots.get_children():
		_weapon_slots.remove_child(old)
		old.queue_free()
	for index in slots.size():
		var weapon := slots[index]
		var equipped := weapon == _equipped_weapon
		var cell := Control.new()
		cell.name = "WeaponSlot%d" % (index + 1)
		cell.tooltip_text = weapon.title
		cell.mouse_filter = Control.MOUSE_FILTER_PASS
		cell.custom_minimum_size = Vector2(27, 39)
		_weapon_slots.add_child(cell)
		cell.draw.connect(_draw_weapon_icon.bind(cell, weapon, equipped, index + 1))


func _draw_weapon_icon(cell: Control, weapon: ShooterWeapon, equipped: bool, index: int) -> void:
	var tint := GOLD if weapon.special else TEXT
	var box := Rect2(0.0, 0.0, cell.size.x, 27.0)
	cell.draw_rect(box, Color("#253943") if equipped else Color("#101c23"))
	cell.draw_rect(box, tint if equipped else BORDER, false, 2.0 if equipped else 1.0)
	WeaponThumbnail.draw(cell, weapon, box.get_center(), 23.0, tint)
	cell.draw_string(ThemeDB.fallback_font, Vector2(0, 38), str(index),
		HORIZONTAL_ALIGNMENT_CENTER, cell.size.x, 11, tint)


static func _number(value: float) -> String:
	return String.num(value, 2).trim_suffix(".0")


func _draw() -> void:
	draw_rect(PANEL_BOUNDS, PANEL)
	draw_rect(PANEL_BOUNDS, BORDER, false, 1.0)
	var content_left := PANEL_BOUNDS.position.x + PANEL_PADDING
	var panel_top := PANEL_BOUNDS.position.y
	_bar(Rect2(content_left, panel_top + 84, PANEL_CONTENT_WIDTH, 8), _health_ratio, HEALTH)
	for index in range(3):
		_bar(Rect2(content_left, panel_top + PIGMENT_BAR_TOP + index * PIGMENT_ROW_HEIGHT,
			PANEL_CONTENT_WIDTH, PIGMENT_BAR_HEIGHT),
			_ratios[index], ShooterColor.PALETTE[ShooterColor.PIGMENTS[index]])
	_draw_route()
	if _boss_progress >= 0.0:
		draw_rect(BOSS_BOUNDS, PANEL)
		_bar(Rect2(BOSS_BOUNDS.position + Vector2(9, 17), Vector2(BOSS_BOUNDS.size.x - 18, 3)),
			_boss_progress, Color("#ee777b"))


func _bar(bounds: Rect2, ratio: float, tint: Color) -> void:
	draw_rect(bounds, Color("#273a41"))
	bounds.size.x *= ratio
	if bounds.size.x > 0.0:
		draw_rect(bounds, tint)


func _draw_route() -> void:
	if _route.is_empty():
		return
	var has_finish := _endless_stage == 0
	var intervals := _route.size() if has_finish else _route.size() - 1
	var spacing := minf(124.0, (ROUTE_BOUNDS.size.x - 110.0) / maxi(1, intervals))
	var first := ROUTE_BOUNDS.get_center() - Vector2(spacing * intervals * 0.5, 9)
	for index in range(_route.size()):
		var at := first + Vector2(index * spacing, 0)
		var entry := _route[index]
		var current := index == _route_step
		var passed := index < _route_step
		if index < intervals:
			draw_line(at, at + Vector2(spacing, 0), HEALTH.darkened(0.45) if passed else BORDER, 2.0, true)
		_route_node(at, str(entry["id"]), 14.0, current, passed, str(entry.get("type", "combat")))
	if has_finish:
		_route_node(first + Vector2(spacing * intervals, 0), GameText.t("终"), 14.0, false, false, "combat")
	else:
		draw_string(ThemeDB.fallback_font, Vector2(ROUTE_BOUNDS.position.x, ROUTE_BOUNDS.end.y),
			GameText.f("无尽第 %d 大关", _endless_stage), HORIZONTAL_ALIGNMENT_CENTER, ROUTE_BOUNDS.size.x, 15, TEXT)


func _route_node(at: Vector2, caption: String, radius: float, current: bool, passed: bool, kind: String) -> void:
	var tint := GOLD if current else (HEALTH if passed else DIM)
	var fill := Color("#183137") if kind == "tutorial" else PANEL
	if kind == "boss":
		fill = Color("#40262b")
	draw_circle(at, radius, fill, true, -1.0, true)
	draw_circle(at, radius, tint, false, 3.0 if current else 1.4, true)
	draw_string(ThemeDB.fallback_font, at + Vector2(-radius, 5), caption,
		HORIZONTAL_ALIGNMENT_CENTER, 2.0 * radius, 13, tint)
