class_name ShooterWeaponWheel
extends CanvasLayer
## 长按 Tab 呼出的全屏武器轮盘：武器栏里每把武器一格，鼠标指向选择，松开 Tab 确认。
## 和换色轮盘一样，呼出期间由玩家设置 Engine.time_scale 进入子弹时间；轮盘自身按真实时间绘制。

const WeaponThumbnail := preload("res://scripts/weapon_thumbnail.gd")

const INNER_RADIUS := 104.0
const OUTER_RADIUS := 250.0
const POP_OUT := 18.0
const DEAD_ZONE := 64.0
const GAP_DEGREES := 3.0
const TINT := Color("#c9d6dc")
const SPECIAL_TINT := Color("#f2d27a")

var player: ShooterPlayer
var selected := -1
var _slots: Array[ShooterWeapon] = []
var _canvas: Control


func _ready() -> void:
	layer = 40
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_wheel)
	add_child(_canvas)
	hide()


func open(slots: Array[ShooterWeapon]) -> void:
	_slots = slots
	selected = -1
	show()
	_canvas.queue_redraw()


## 关闭轮盘，返回选中的格子序号；停在中间时返回 -1。
func close() -> int:
	hide()
	return selected


func _sector() -> float:
	return 360.0 / maxi(1, _slots.size())


func _process(_delta: float) -> void:
	if not visible:
		return
	var center := _canvas.size * 0.5
	var pointer := _canvas.get_local_mouse_position() - center
	if pointer.length() < DEAD_ZONE or _slots.is_empty():
		selected = -1
	else:
		var sector := _sector()
		var angle := fposmod(rad_to_deg(pointer.angle()) + 90.0 + sector * 0.5, 360.0)
		selected = int(angle / sector) % _slots.size()
	_canvas.queue_redraw()


func _draw_wheel() -> void:
	var center := _canvas.size * 0.5
	_canvas.draw_rect(Rect2(Vector2.ZERO, _canvas.size), Color(0.02, 0.03, 0.05, 0.62))
	var font := ThemeDB.fallback_font
	var sector := _sector()
	for index in range(_slots.size()):
		var weapon := _slots[index]
		var active := index == selected
		var current := player != null and player.weapon == weapon
		var start := deg_to_rad(-90.0 - sector * 0.5 + index * sector + GAP_DEGREES * 0.5)
		var end := deg_to_rad(-90.0 - sector * 0.5 + (index + 1) * sector - GAP_DEGREES * 0.5)
		var shift := Vector2.from_angle((start + end) * 0.5) * (POP_OUT if active else 0.0)
		var outer := OUTER_RADIUS + (10.0 if active else 0.0)
		var points := PackedVector2Array()
		for step in range(25):
			points.append(center + shift + Vector2.from_angle(lerpf(start, end, step / 24.0)) * outer)
		for step in range(24, -1, -1):
			points.append(center + shift + Vector2.from_angle(lerpf(start, end, step / 24.0)) * INNER_RADIUS)
		var tint := SPECIAL_TINT if weapon.special else TINT
		_canvas.draw_colored_polygon(points, Color(tint, 0.9 if active else 0.3))
		var edge := Color.WHITE if active else (Color(tint, 0.95) if current else Color(1, 1, 1, 0.18))
		points.append(points[0])
		_canvas.draw_polyline(points, edge, 4.0 if active else (3.0 if current else 1.5), true)
		var label_at := center + shift + Vector2.from_angle((start + end) * 0.5) * (INNER_RADIUS + outer) * 0.5
		var text_color := Color("#101219") if active else Color(1, 1, 1, 0.95)
		var icon_at := label_at + Vector2(0, -9)
		if current:
			_canvas.draw_arc(icon_at, 34, 0.0, TAU, 32, text_color, 2.5, true)
		WeaponThumbnail.draw(_canvas, weapon, icon_at, 55.0, text_color)
		var detail := "%d%s" % [index + 1, GameText.t(" · 特殊") if weapon.special else ""]
		_canvas.draw_string(font, label_at + Vector2(-60.0, 45.0), detail, HORIZONTAL_ALIGNMENT_CENTER, 120.0, 16, text_color)
	_canvas.draw_circle(center, INNER_RADIUS - 8.0, Color(0.04, 0.06, 0.08, 0.9), true, -1.0, true)
	var title_text := GameText.t("保持当前武器")
	if selected >= 0:
		title_text = _slots[selected].display_title()
	_canvas.draw_string(font, center + Vector2(-90.0, 8.0), title_text, HORIZONTAL_ALIGNMENT_CENTER, 180.0, 26, Color.WHITE)
	_canvas.draw_string(font, Vector2(0.0, _canvas.size.y - 40.0), GameText.t("子弹时间 · 鼠标指向选择 · 松开 Tab 确认"),
		HORIZONTAL_ALIGNMENT_CENTER, _canvas.size.x, 18, Color(1, 1, 1, 0.7))
