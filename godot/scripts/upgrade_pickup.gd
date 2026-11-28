class_name ShooterUpgradePickup
extends Node2D

const REACH := 39.0

var upgrade: ShooterUpgrade
var in_reach := false:
	set(value):
		if in_reach != value:
			in_reach = value
			queue_redraw()


func _ready() -> void:
	z_index = 1


func _draw() -> void:
	var tint := Color("#fff1a8") if in_reach else Color("#d2b768")
	draw_circle(Vector2.ZERO, 20.0, Color("#17242b"))
	draw_circle(Vector2.ZERO, 20.0, tint, false, 2.0, true)
	if upgrade.icon != null:
		draw_texture_rect(upgrade.icon, Rect2(-12, -12, 24, 24), false)
	var caption := "F · " + upgrade.title if in_reach else upgrade.title
	var font := ThemeDB.fallback_font
	draw_string_outline(font, Vector2(-62, 39), caption, HORIZONTAL_ALIGNMENT_CENTER, 124, 15, 5, Color("#121820"))
	draw_string(font, Vector2(-62, 39), caption, HORIZONTAL_ALIGNMENT_CENTER, 124, 15, tint)
