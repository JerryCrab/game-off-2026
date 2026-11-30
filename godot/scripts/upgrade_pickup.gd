class_name ShooterUpgradePickup
extends Node2D

const REACH := 39.0

var upgrade: ShooterUpgrade
## 敌人掉的能力：走过去自动拾取，不用按 F。
var auto_collect := false
var in_reach := false:
	set(value):
		if in_reach != value:
			in_reach = value
			queue_redraw()


func _ready() -> void:
	z_index = 1


func _draw() -> void:
	var tint := Color("#fff1a8") if in_reach else Color("#d2b768")
	if auto_collect:
		tint = Color("#f2c14e") if upgrade.rarity == ShooterUpgrade.RARE else Color("#8fe3d6")
	draw_circle(Vector2.ZERO, 20.0, Color("#17242b"))
	draw_circle(Vector2.ZERO, 20.0, tint, false, 3.0 if auto_collect and upgrade.rarity == ShooterUpgrade.RARE else 2.0, true)
	if upgrade.icon == null:
		draw_string(ThemeDB.fallback_font, Vector2(-20, 7), "稀" if upgrade.rarity == ShooterUpgrade.RARE else "能",
			HORIZONTAL_ALIGNMENT_CENTER, 40, 18, tint)
	if upgrade.icon != null:
		draw_texture_rect(upgrade.icon, Rect2(-12, -12, 24, 24), false)
	var caption := "F · " + upgrade.title if in_reach and not auto_collect else upgrade.title
	var font := ThemeDB.fallback_font
	draw_string_outline(font, Vector2(-62, 39), caption, HORIZONTAL_ALIGNMENT_CENTER, 124, 15, 5, Color("#121820"))
	draw_string(font, Vector2(-62, 39), caption, HORIZONTAL_ALIGNMENT_CENTER, 124, 15, tint)
