class_name ShooterWeaponPickup
extends Node2D

const PICKUP_RADIUS := 44.0

var rainbow_ammo := ShooterWeapon.RAINBOW_AMMO

@export var weapon: ShooterWeapon:
	set(value):
		weapon = value
		queue_redraw()
## 玩家阵亡时掉下的武器，画金色边框和「遗落」字样。
var lost := false:
	set(value):
		lost = value
		queue_redraw()


func _draw() -> void:
	if weapon == null:
		return
	var tile := Rect2(-14, -14, 28, 28)
	var tint := Color("#c7dae5")
	draw_rect(tile, Color("#1e323b"))
	draw_rect(tile, Color("#f2c14e") if lost else Color("#6b8995"), false, 2.5 if lost else 1.5)
	if lost:
		draw_string(ThemeDB.fallback_font, Vector2(-35, -20), GameText.t("遗落"),
			HORIZONTAL_ALIGNMENT_CENTER, 70.0, 13, Color("#f2c14e"))
	if weapon.projectile_count == 0:
		var length := 16.0 if weapon.kind == ShooterWeapon.Kind.KNIFE else 22.0
		draw_line(Vector2(-1, 1), Vector2(1, -1) * length * 0.38, tint, 3.0, true)
		draw_line(Vector2(-6, 3), Vector2(-3, 6), tint, 2.0, true)
	else:
		var length := 12.0 if weapon.kind == ShooterWeapon.Kind.PISTOL else 20.0
		draw_line(Vector2(-length / 2, -3), Vector2(length / 2, -3), tint, 3.0, true)
		draw_line(Vector2(-5, -3), Vector2(-5, 6), tint, 3.0, true)
		if weapon.kind == ShooterWeapon.Kind.SHOTGUN:
			draw_line(Vector2(-2, 1), Vector2(length / 2, 1), tint, 1.5, true)
		elif weapon.kind == ShooterWeapon.Kind.RAINBOW:
			for index in range(3):
				draw_line(Vector2(-length / 2, -6 + index * 2.5), Vector2(length / 2, -6 + index * 2.5),
					ShooterColor.PALETTE[ShooterColor.PIGMENTS[index]], 2.0, true)
	draw_string(ThemeDB.fallback_font, Vector2(-35, 31), weapon.display_title(),
		HORIZONTAL_ALIGNMENT_CENTER, 70.0, 14, tint)
