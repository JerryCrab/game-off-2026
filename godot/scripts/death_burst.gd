class_name ShooterDeathBurst
extends GPUParticles2D
## 独立于敌人结算的一次性视觉节点。

static var _shard: ImageTexture


static func spawn(
	parent: Node2D, at: Vector2, away_from: Vector2, hues: Array[ShooterColor.Hue], strength := 1.0
) -> ShooterDeathBurst:
	var burst := ShooterDeathBurst.new()
	burst.position = parent.to_local(at)
	burst.z_index = 3
	burst.emitting = false
	burst.one_shot = true
	burst.explosiveness = 1.0
	burst.amount = roundi(24.0 * strength)
	burst.lifetime = 0.46 + strength * 0.10
	burst.randomness = 0.28
	burst.local_coords = false
	var reach := 22.0 + 230.0 * sqrt(strength) * burst.lifetime
	burst.visibility_rect = Rect2(-reach, -reach, reach * 2.0, reach * 2.0)
	if _shard == null:
		_shard = _make_shard()
	burst.texture = _shard
	var direction := away_from.direction_to(at)
	if direction.is_zero_approx():
		direction = Vector2.RIGHT
	burst.process_material = _make_material(hues, strength, direction)
	parent.add_child(burst)
	return burst


func _ready() -> void:
	var cleanup := Timer.new()
	cleanup.one_shot = true
	cleanup.wait_time = lifetime + 0.16
	cleanup.autostart = true
	cleanup.timeout.connect(queue_free)
	add_child(cleanup)
	emitting = true


static func _make_material(
	hues: Array[ShooterColor.Hue], strength: float, direction: Vector2
) -> ParticleProcessMaterial:
	var motion_scale := sqrt(strength)
	var shard_scale := 2.0 * motion_scale
	var material := ParticleProcessMaterial.new()
	material.particle_flag_disable_z = true
	material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	material.emission_sphere_radius = 5.0 * strength
	material.direction = Vector3(direction.x, direction.y, 0.0)
	material.spread = 38.0
	material.initial_velocity_min = 76.0 * motion_scale
	material.initial_velocity_max = 166.0 * motion_scale
	material.gravity = Vector3(0.0, 34.0, 0.0)
	material.damping_min = 44.0 * motion_scale
	material.damping_max = 77.0 * motion_scale
	material.angle_min = -180.0
	material.angle_max = 180.0
	material.angular_velocity_min = -300.0
	material.angular_velocity_max = 300.0
	material.scale_min = 0.52 * shard_scale
	material.scale_max = 1.10 * shard_scale
	material.color_initial_ramp = _palette_ramp(hues)
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.36, 1.0])
	fade.colors = PackedColorArray([Color.WHITE, Color.WHITE, Color(1.0, 1.0, 1.0, 0.0)])
	material.color_ramp = _gradient_texture(fade)
	return material


static func _palette_ramp(hues: Array[ShooterColor.Hue]) -> GradientTexture1D:
	var gradient := Gradient.new()
	gradient.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	var offsets := PackedFloat32Array()
	var colors := PackedColorArray()
	for hue in hues:
		var tint := ShooterColor.PALETTE[hue]
		# 黑色使用冷灰提亮小碎片，使其在深色地面上仍然可见。
		if hue == ShooterColor.Hue.BLACK:
			tint = tint.lightened(0.29)
		colors.append(tint)
		colors.append(tint.lightened(0.36))
	for index in colors.size():
		offsets.append(float(index) / colors.size())
	gradient.offsets = offsets
	gradient.colors = colors
	return _gradient_texture(gradient)


static func _gradient_texture(gradient: Gradient) -> GradientTexture1D:
	var texture := GradientTexture1D.new()
	texture.gradient = gradient
	return texture


static func _make_shard() -> ImageTexture:
	var rows := [
		"........", ".###....", "..####..", "..#####.",
		"...####.", "...###..", "....#...", "........",
	]
	var image := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	for y in rows.size():
		for x in 8:
			if rows[y][x] == "#":
				image.set_pixel(x, y, Color.WHITE if x > 2 else Color("#b6bfca"))
	return ImageTexture.create_from_image(image)
