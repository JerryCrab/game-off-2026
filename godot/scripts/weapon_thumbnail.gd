extends RefCounted

const SILHOUETTES := [
	[Vector2(-22, 5), Vector2(-16, -4), Vector2(-6, -4), Vector2(-6, -8), Vector2(22, -2),
		Vector2(9, 4), Vector2(-6, 4), Vector2(-8, 8)],
	[Vector2(-24, 6), Vector2(-18, 1), Vector2(-10, 1), Vector2(-10, -5), Vector2(-6, -7),
		Vector2(-6, -3), Vector2(14, -6), Vector2(24, 0), Vector2(14, 5), Vector2(-6, 3),
		Vector2(-6, 8), Vector2(-11, 8), Vector2(-11, 5), Vector2(-19, 9)],
	[Vector2(-17, -8), Vector2(21, -8), Vector2(21, -2), Vector2(2, -2), Vector2(-4, 4),
		Vector2(-9, 4), Vector2(-12, 11), Vector2(-20, 11), Vector2(-15, -2)],
	[Vector2(-23, -4), Vector2(-15, -4), Vector2(-12, -9), Vector2(5, -9), Vector2(5, -5),
		Vector2(24, -5), Vector2(24, 0), Vector2(5, 0), Vector2(3, 10), Vector2(-5, 10),
		Vector2(-5, 2), Vector2(-14, 2), Vector2(-19, 8), Vector2(-24, 8)],
	[Vector2(-24, 1), Vector2(-14, -3), Vector2(-10, -6), Vector2(24, -6), Vector2(24, 0),
		Vector2(6, 0), Vector2(6, 4), Vector2(-9, 4), Vector2(-17, 10), Vector2(-24, 10)],
	[Vector2(-23, -5), Vector2(-14, -5), Vector2(-8, -10), Vector2(12, -10), Vector2(17, -6),
		Vector2(24, -6), Vector2(24, 2), Vector2(10, 2), Vector2(1, 6), Vector2(-8, 6),
		Vector2(-13, 11), Vector2(-23, 11), Vector2(-18, 2)],
]


static func draw(canvas: CanvasItem, weapon: ShooterWeapon, center: Vector2, width: float, tint: Color) -> void:
	if weapon.thumbnail != null:
		var original := weapon.thumbnail.get_size()
		var scale := minf(width / original.x, width * 0.65 / original.y)
		var size := original * scale
		canvas.draw_texture_rect(weapon.thumbnail, Rect2(center - size * 0.5, size), false, tint)
		return
	var points := PackedVector2Array()
	for point: Vector2 in SILHOUETTES[weapon.kind]:
		points.append(center + point * (width / 48.0))
	canvas.draw_colored_polygon(points, tint)
	if weapon.kind == ShooterWeapon.Kind.RAINBOW:
		for index in 3:
			var hue := ShooterColor.PIGMENTS[index]
			canvas.draw_circle(center + Vector2(-5 + index * 6, -2) * (width / 48.0), width * 0.04,
				ShooterColor.PALETTE[hue], true, -1.0, true)
