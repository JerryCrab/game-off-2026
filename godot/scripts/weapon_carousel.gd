class_name ShooterWeaponCarousel
extends Control
## 右下角的武器轮换预览（v0.6.48）：当前武器在中间的大卡片上，上一把、下一把露在上下两侧。
## 切换武器时整列上下滚动到新武器（数字键、滚轮、Tab 都走这里），滚动方向跟换武器的方向一致。

const WeaponThumbnail := preload("res://scripts/weapon_thumbnail.gd")

const CARD_SIZE := Vector2(196, 62)
const SIDE_SCALE := 0.78
const SPACING := 58.0
const SCROLL_TIME := 0.18
const PANEL := Color(0.055, 0.09, 0.11, 0.82)
const BORDER := Color("#405b64")
const TEXT := Color("#d8e8eb")
const GOLD := Color("#f2c14e")

var slots: Array[ShooterWeapon] = []
var current_index := 0
var rainbow_ammo := 0
## 滚动中的偏移（单位：格）。切换瞬间设成新旧两格的差，随后补间回 0。
var scroll := 0.0
var _tween: Tween


func _init() -> void:
	name = "WeaponCarousel"
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(CARD_SIZE.x + 8.0, CARD_SIZE.y + 2.0 * SPACING)
	size = custom_minimum_size


## 武器栏或当前武器变了就更新；只换了当前武器时播放滚动动画。
func show_slots(weapons: Array[ShooterWeapon], equipped: ShooterWeapon, ammo := 0) -> void:
	var index := maxi(0, weapons.find(equipped))
	if rainbow_ammo != ammo:
		rainbow_ammo = ammo
		queue_redraw()
	if weapons == slots and index == current_index:
		return
	var animate := weapons == slots and not slots.is_empty()
	var delta := index - current_index
	slots.assign(weapons)
	current_index = index
	if animate and slots.size() > 1:
		## 走最短的方向：从最后一格滚到第一格时往下滚一格，而不是往上滚一整列。
		var count := slots.size()
		if delta > count / 2.0:
			delta -= count
		elif delta < -count / 2.0:
			delta += count
		_start_scroll(float(delta))
	else:
		if _tween != null:
			_tween.kill()
		scroll = 0.0
	queue_redraw()


func _start_scroll(from: float) -> void:
	if _tween != null:
		_tween.kill()
	scroll = from
	_tween = create_tween()
	_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_method(_set_scroll, from, 0.0, SCROLL_TIME)


func _set_scroll(value: float) -> void:
	scroll = value
	queue_redraw()


func _draw() -> void:
	if slots.is_empty():
		return
	var count := slots.size()
	var center := Vector2(size.x * 0.5, size.y * 0.5)
	## 先画两侧，再画中间，中间的卡片盖在上面。
	var entries: Array = []
	var reach := 0 if count == 1 else 2
	for step in range(-reach, reach + 1):
		var offset := float(step) + scroll
		if absf(offset) > 1.6:
			continue
		var slot := posmod(current_index + step, count)
		entries.append([offset, slot])
	entries.sort_custom(func(a: Array, b: Array) -> bool: return absf(a[0]) > absf(b[0]))
	for entry: Array in entries:
		_draw_card(center + Vector2(0.0, entry[0] * SPACING), slots[entry[1]], entry[1], absf(entry[0]))


func _draw_card(at: Vector2, weapon: ShooterWeapon, slot: int, distance: float) -> void:
	var focus := clampf(1.0 - distance, 0.0, 1.0)
	var scale := lerpf(SIDE_SCALE, 1.0, focus)
	var alpha := lerpf(0.5, 1.0, focus)
	var extent := CARD_SIZE * scale
	var box := Rect2(at - extent * 0.5, extent)
	var tint := GOLD if weapon.special else TEXT
	draw_rect(box, Color(PANEL, PANEL.a * alpha))
	draw_rect(box, Color(tint if focus > 0.5 else BORDER, alpha), false, lerpf(1.0, 2.0, focus))
	var icon_center := box.position + Vector2(36.0 * scale, extent.y * 0.5)
	WeaponThumbnail.draw(self, weapon, icon_center, 48.0 * scale, Color(tint, alpha))
	var font := ThemeDB.fallback_font
	var font_size := int(round(lerpf(13.0, 17.0, focus)))
	var text_left := box.position.x + 70.0 * scale
	var title_y := at.y + font_size * 0.35
	var text_width := box.end.x - text_left - 22.0 * scale
	if weapon.kind == ShooterWeapon.Kind.RAINBOW:
		title_y = at.y - 2.0 * scale
		var ammo_text := GameText.f("弹药 %d/%d", [rainbow_ammo, ShooterWeapon.RAINBOW_AMMO])
		draw_string(font, Vector2(text_left, at.y + 17.0 * scale), ammo_text,
			HORIZONTAL_ALIGNMENT_LEFT, text_width, int(round(13.0 * scale)), Color(tint, alpha))
	draw_string(font, Vector2(text_left, title_y), weapon.display_title(),
		HORIZONTAL_ALIGNMENT_LEFT, text_width, font_size, Color(tint, alpha))
	draw_string(font, Vector2(box.end.x - 20.0 * scale, box.position.y + 15.0 * scale), str(slot + 1),
		HORIZONTAL_ALIGNMENT_CENTER, 14.0 * scale, int(round(12.0 * scale)), Color(tint, alpha * 0.8))
