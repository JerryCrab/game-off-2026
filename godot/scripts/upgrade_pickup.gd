class_name ShooterUpgradePickup
extends Node2D

const REACH := 39.0

var upgrade: ShooterUpgrade


func _ready() -> void:
	z_index = 1


func _draw() -> void:
	var tint := Color("#f2c14e") if upgrade.rarity == ShooterUpgrade.RARE else Color("#8fe3d6")
	draw_circle(Vector2.ZERO, 20.0, Color("#17242b"))
	draw_circle(Vector2.ZERO, 20.0, tint, false, 2.0, true)
	if upgrade.icon == null:
		draw_string(ThemeDB.fallback_font, Vector2(-20, 7), GameText.t("稀") if upgrade.rarity == ShooterUpgrade.RARE else GameText.t("能"),
			HORIZONTAL_ALIGNMENT_CENTER, 40, 18, tint)
	if upgrade.icon != null:
		draw_texture_rect(upgrade.icon, Rect2(-12, -12, 24, 24), false)
	var font := ThemeDB.fallback_font
	draw_string_outline(font, Vector2(-62, 39), upgrade.display_title(), HORIZONTAL_ALIGNMENT_CENTER, 124, 15, 5, Color("#121820"))
	draw_string(font, Vector2(-62, 39), upgrade.display_title(), HORIZONTAL_ALIGNMENT_CENTER, 124, 15, tint)
