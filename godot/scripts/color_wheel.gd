class_name ShooterColorWheel
extends CanvasLayer
## 长按 Shift 呼出的全屏换色轮盘：白、红、绿、蓝、黑五格，鼠标指向选择，松开 Shift 确认。
## 呼出期间由玩家设置 Engine.time_scale 进入子弹时间；轮盘自身按真实时间绘制。

const ORDER: Array[ShooterColor.Hue] = [
	ShooterColor.Hue.WHITE, ShooterColor.Hue.RED, ShooterColor.Hue.GREEN,
	ShooterColor.Hue.BLUE, ShooterColor.Hue.BLACK,
]
const INNER_RADIUS := 104.0
const OUTER_RADIUS := 250.0
const POP_OUT := 18.0
const DEAD_ZONE := 64.0
const GAP_DEGREES := 3.0

var player: ShooterPlayer
var selected := -1
var _canvas: Control


func _ready() -> void:
	layer = 40
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_wheel)
	add_child(_canvas)
	hide()


func open() -> void:
	selected = -1
	show()
	_canvas.queue_redraw()


## 关闭轮盘，返回选中的颜色；没选（停在中间或指向不可用的格子）返回 -1。
func close() -> int:
	hide()
	return int(ORDER[selected]) if selected >= 0 else -1


## 这一格现在能不能选：白色随时可选；彩色要有颜料；黑色还没有获得方式，暂时锁定。
func is_available(hue: ShooterColor.Hue) -> bool:
	if hue == ShooterColor.Hue.WHITE:
		return true
	if hue == ShooterColor.Hue.BLACK:
		return false
	return player != null and player.pigment_amount(hue) > 0.0


func _process(_delta: float) -> void:
	if not visible:
		return
	var center := _canvas.size * 0.5
	var offset := _canvas.get_local_mouse_position() - center
	if offset.length() < DEAD_ZONE:
		selected = -1
	else:
		var angle := fposmod(rad_to_deg(offset.angle()) + 90.0 + 36.0, 360.0)
		var index := int(angle / 72.0) % ORDER.size()
		selected = index if is_available(ORDER[index]) else -1
	_canvas.queue_redraw()


func _draw_wheel() -> void:
	var center := _canvas.size * 0.5
	_canvas.draw_rect(Rect2(Vector2.ZERO, _canvas.size), Color(0.02, 0.03, 0.05, 0.62))
	var font := ThemeDB.fallback_font
	for index in range(ORDER.size()):
		var hue := ORDER[index]
		var available := is_available(hue)
		var active := index == selected
		var current := player != null and player.combat_color == hue
		var start := deg_to_rad(-90.0 - 36.0 + index * 72.0 + GAP_DEGREES * 0.5)
		var end := deg_to_rad(-90.0 - 36.0 + (index + 1) * 72.0 - GAP_DEGREES * 0.5)
		var shift := Vector2.from_angle((start + end) * 0.5) * (POP_OUT if active else 0.0)
		var outer := OUTER_RADIUS + (10.0 if active else 0.0)
		var points := PackedVector2Array()
		for step in range(25):
			points.append(center + shift + Vector2.from_angle(lerpf(start, end, step / 24.0)) * outer)
		for step in range(24, -1, -1):
			points.append(center + shift + Vector2.from_angle(lerpf(start, end, step / 24.0)) * INNER_RADIUS)
		var tint := ShooterColor.PALETTE[hue]
		if hue == ShooterColor.Hue.BLACK:
			tint = Color("#2a2f3a")
		var alpha := 0.9 if active else (0.42 if available else 0.14)
		_canvas.draw_colored_polygon(points, Color(tint, alpha))
		var edge := Color.WHITE if active else (Color(tint.lightened(0.3), 0.9) if current else Color(1, 1, 1, 0.18))
		points.append(points[0])
		_canvas.draw_polyline(points, edge, 4.0 if active else (3.0 if current else 1.5), true)
		var label_at := center + shift + Vector2.from_angle((start + end) * 0.5) * (INNER_RADIUS + outer) * 0.5
		var title := ShooterColor.LABELS[hue]
		var detail := ""
		if hue == ShooterColor.Hue.BLACK:
			detail = GameText.t("未解锁")
		elif hue == ShooterColor.Hue.WHITE:
			detail = GameText.t("不耗颜料")
		elif player != null:
			detail = "%d / %d" % [roundi(player.pigment_amount(hue)), roundi(player.pigment_limit(hue))]
			if not available:
				detail = GameText.t("空")
		var text_color := Color("#101219") if active and hue != ShooterColor.Hue.BLACK else Color(1, 1, 1, 0.95 if available else 0.45)
		_canvas.draw_string(font, label_at + Vector2(-60.0, -2.0), title, HORIZONTAL_ALIGNMENT_CENTER, 120.0, 30, text_color)
		_canvas.draw_string(font, label_at + Vector2(-60.0, 24.0), detail, HORIZONTAL_ALIGNMENT_CENTER, 120.0, 16, text_color)
	_canvas.draw_circle(center, INNER_RADIUS - 8.0, Color(0.04, 0.06, 0.08, 0.9), true, -1.0, true)
	var title_text := GameText.t("保持当前颜色")
	var hint := GameText.t("鼠标移到格子上选择")
	if selected >= 0:
		var hue := ORDER[selected]
		title_text = ShooterColor.LABELS[hue] + GameText.t("色")
		match hue:
			ShooterColor.Hue.WHITE:
				hint = GameText.t("打黑色 ×1 · 不耗颜料")
			ShooterColor.Hue.RED:
				hint = GameText.t("红克绿")
			ShooterColor.Hue.GREEN:
				hint = GameText.t("绿克蓝")
			ShooterColor.Hue.BLUE:
				hint = GameText.t("蓝克红")
	_canvas.draw_string(font, center + Vector2(-90.0, -4.0), title_text, HORIZONTAL_ALIGNMENT_CENTER, 180.0, 26, Color.WHITE)
	_canvas.draw_string(font, center + Vector2(-90.0, 24.0), hint, HORIZONTAL_ALIGNMENT_CENTER, 180.0, 15, Color("#b7cdd4"))
	_canvas.draw_string(font, Vector2(0.0, _canvas.size.y - 40.0), GameText.t("子弹时间 · 鼠标指向选择 · 松开 Shift 确认"),
		HORIZONTAL_ALIGNMENT_CENTER, _canvas.size.x, 18, Color(1, 1, 1, 0.7))
