class_name ShooterRogueHUD
extends Control

const PANEL := Color("#142128")
const BORDER := Color("#405b64")
const GOLD := Color("#f2c14e")
const TEXT := Color("#d8e8eb")
const DIM := Color("#839da3")
const HEALTH := Color("#41d6bf")
const PANEL_BOUNDS := Rect2(28, 184, 264, 624)
const ROUTE_BOUNDS := Rect2(326, 20, 936, 72)
const BOSS_BOUNDS := Rect2(326, 132, 936, 37)

var room_label: Label
var _health: Label
var _color: Label
var _stats: Label
var _statuses: Label
var _boss_label: Label
var _boss_progress := -1.0
var _health_ratio := 0.0
var _ratios: Array[float] = [0.0, 0.0, 0.0]
var _pigment_labels: Array[Label]
var _route: Array[Dictionary]
var _route_step := 0
var _route_branch := false
var _branch_completed := false
var _displayed_color := -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label("玩家状态", Vector2(46, 204), Vector2(226, 25), 20, TEXT)
	_health = _label("", Vector2(46, 242), Vector2(226, 22), 16, HEALTH, "PlayerHealth")
	_color = _label("", Vector2(46, 291), Vector2(226, 24), 18, TEXT, "PlayerColor")
	for index in range(3):
		var hue := ShooterColor.PIGMENTS[index]
		_pigment_labels.append(_label("", Vector2(46, 328 + index * 44), Vector2(226, 20), 16,
			ShooterColor.PALETTE[hue], "PlayerPigment%d" % index))
	_stats = _label("", Vector2(46, 472), Vector2(226, 133), 16, TEXT, "WeaponStats")
	_statuses = _label("", Vector2(46, 616), Vector2(226, 96), 15, GOLD, "CombatStatuses")
	_label("强化与遗物", Vector2(46, 722), Vector2(226, 23), 15, DIM)
	room_label = _label("", Vector2(326, 98), Vector2(936, 26), 22, TEXT, "RoomStatus")
	room_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_label = _label("", BOSS_BOUNDS.position + Vector2(12, 2), Vector2(912, 22), 15, TEXT, "BossStatus")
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
	add_child(label)
	return label


func set_route(rooms: Array[Dictionary], step: int, branch: bool, branch_completed: bool) -> void:
	_route = rooms
	_route_step = step
	_route_branch = branch
	_branch_completed = branch_completed
	queue_redraw()


func set_boss(name_text: String, health: float, maximum: float, phase: String) -> void:
	_boss_progress = clampf(health / maximum, 0.0, 1.0) if maximum > 0.0 else -1.0
	_boss_label.visible = _boss_progress >= 0.0
	_boss_label.text = "%s   %s / %s   %s" % [name_text, _number(health), _number(maximum), phase]
	queue_redraw()


func refresh_player(player: ShooterPlayer) -> void:
	_health.text = "生命   %s / %d" % [_number(player.health), player.max_health]
	var health_ratio := clampf(player.health / player.max_health, 0.0, 1.0)
	if _health_ratio != health_ratio:
		_health_ratio = health_ratio
		queue_redraw()
	if _displayed_color != player.combat_color:
		_displayed_color = player.combat_color
		_color.text = "当前颜色   " + ShooterColor.LABELS[player.combat_color]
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
	var speed := "移速  %s px/s" % _number(base_speed)
	if not is_equal_approx(base_speed, fire_speed):
		speed += "\n攻击时移速  %s px/s" % _number(fire_speed)
	var damage := "攻击力  %s" % _number(player.weapon_output(weapon))
	if weapon.projectile_count > 1:
		damage += " / 颗 · %d 颗" % weapon.projectile_count
	var interval := "攻击间隔  %s 秒" % _number(weapon.interval)
	if weapon.windup > 0.0:
		interval += "\n攻击前摇  %s 秒" % _number(weapon.windup)
	_stats.text = "武器  %s\n%s\n%s\n%s" % [weapon.title, speed, damage, interval]
	var statuses := player.timed_combat_statuses()
	var lines: PackedStringArray = []
	for status in statuses:
		if statuses[status] > 0.0:
			lines.append("%s  %.1f 秒" % [status, ceilf(statuses[status] * 10.0) / 10.0])
	_statuses.text = "\n".join(lines)


static func _number(value: float) -> String:
	return String.num(value, 2).trim_suffix(".0")


func _draw() -> void:
	draw_rect(PANEL_BOUNDS, PANEL)
	draw_rect(PANEL_BOUNDS, BORDER, false, 1.0)
	_bar(Rect2(46, 272, 228, 9), _health_ratio, HEALTH)
	for index in range(3):
		_bar(Rect2(46, 354 + index * 44, 228, 6), _ratios[index], ShooterColor.PALETTE[ShooterColor.PIGMENTS[index]])
	for index in range(5):
		var slot := Rect2(46 + index * 46, 754, 37, 35)
		draw_rect(slot, Color("#101c22"))
		draw_rect(slot, BORDER, false, 1.0)
	_draw_route()
	if _boss_progress >= 0.0:
		draw_rect(BOSS_BOUNDS, PANEL)
		_bar(Rect2(BOSS_BOUNDS.position + Vector2(12, 27), Vector2(912, 5)), _boss_progress, Color("#ee777b"))


func _bar(bounds: Rect2, ratio: float, tint: Color) -> void:
	draw_rect(bounds, Color("#273a41"))
	bounds.size.x *= ratio
	if bounds.size.x > 0.0:
		draw_rect(bounds, tint)


func _draw_route() -> void:
	if _route.is_empty():
		return
	var spacing := minf(124.0, (ROUTE_BOUNDS.size.x - 110.0) / _route.size())
	var first := ROUTE_BOUNDS.get_center() - Vector2(spacing * _route.size() * 0.5, 13)
	for index in range(_route.size()):
		var at := first + Vector2(index * spacing, 0)
		var entry := _route[index]
		var current := index == _route_step and not _route_branch
		var passed := index < _route_step or (index == _route_step and _route_branch)
		draw_line(at, at + Vector2(spacing, 0), HEALTH.darkened(0.45) if passed else BORDER, 2.0, true)
		if entry.get("branch", false):
			var branch_at := at + Vector2(spacing * 0.42, 35.0)
			var branch_tint := GOLD if _route_branch else (HEALTH.darkened(0.45) if _branch_completed else BORDER)
			draw_line(at, branch_at, branch_tint, 2.0, true)
			_route_node(branch_at, str(entry.get("branch_id", "S")), 12.0, _route_branch, _branch_completed, "treasury")
		_route_node(at, str(entry["id"]), 19.0, current, passed, str(entry.get("type", "combat")))
	_route_node(first + Vector2(spacing * _route.size(), 0), "终", 19.0, false, false, "combat")


func _route_node(at: Vector2, caption: String, radius: float, current: bool, passed: bool, kind: String) -> void:
	var tint := GOLD if current else (HEALTH if passed else DIM)
	var fill := Color("#183137") if kind == "tutorial" else PANEL
	if kind == "treasury":
		fill = Color("#352d1f")
	if kind == "boss":
		fill = Color("#40262b")
	draw_circle(at, radius, fill, true, -1.0, true)
	draw_circle(at, radius, tint, false, 3.0 if current else 1.4, true)
	draw_string(ThemeDB.fallback_font, at + Vector2(-radius, 5), caption,
		HORIZONTAL_ALIGNMENT_CENTER, 2.0 * radius, 15, tint)
