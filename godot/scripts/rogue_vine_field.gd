class_name ShooterRogueVineField
extends Node2D

var target: ShooterPlayer
var hue: ShooterColor.Hue
var start: Vector2
var end: Vector2
var radius: float
var damage: float
var damage_interval: float
var splash_duration := 0.0
var warning_left: float
var active_left: float
var blocks_player: bool
var _barrier: StaticBody2D
var _hit_left := 0.0


func _ready() -> void:
	z_index = 1
	if not blocks_player:
		return
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_barrier = StaticBody2D.new()
	_barrier.collision_layer = 0
	_barrier.collision_mask = 0
	_barrier.position = (start + end) * 0.5
	_barrier.rotation = (end - start).angle() - PI * 0.5
	var capsule := CapsuleShape2D.new()
	capsule.radius = radius
	capsule.height = start.distance_to(end) + radius * 2.0
	var collider := CollisionShape2D.new()
	collider.shape = capsule
	_barrier.add_child(collider)
	add_child(_barrier)


func _physics_process(delta: float) -> void:
	if target.health <= 0.0:
		return
	if warning_left > 0.0:
		warning_left = maxf(0.0, warning_left - delta)
		if warning_left > 0.0:
			return
		if _barrier != null:
			_barrier.collision_layer = ShooterArena.PLAYER_BARRIER
	else:
		active_left -= delta
		if active_left <= 0.0:
			queue_free()
			return
	_hit_left = maxf(0.0, _hit_left - delta)
	if _hit_left == 0.0:
		var player_at := to_local(target.global_position)
		var contact := Geometry2D.get_closest_point_to_segment(player_at, start, end)
		# Leave room for the safe margin used by CharacterBody2D at a solid vine.
		if contact.distance_to(player_at) <= radius + ShooterFighter.BODY_RADIUS + 1.0:
			var push_direction := contact.direction_to(player_at) if blocks_player else start.direction_to(end)
			target.receive_splash_attack(damage, hue, push_direction, splash_duration)
			_hit_left = damage_interval
	queue_redraw()


func _draw() -> void:
	var tint := ShooterColor.PALETTE[hue]
	var pending := warning_left > 0.0
	var fill_alpha := 0.22 if pending else (0.28 if blocks_player else 0.76)
	var fill := Color(tint, fill_alpha)
	draw_line(start, end, fill, radius * 2.0, true)
	draw_circle(start, radius, fill, true, -1.0, true)
	draw_circle(end, radius, fill, true, -1.0, true)
	if blocks_player and not pending:
		ShooterVfx.vine_strip(self, start, end, radius * 2.0, tint.lightened(0.12))
		return
	if not blocks_player:
		var beam := end - start
		if not beam.is_zero_approx():
			ShooterVfx.centered(self, ShooterVfx.LASER, (start + end) * 0.5,
				Vector2(beam.length(), radius * 3.0), Color(tint.lightened(0.25), 0.35 if pending else 0.84),
				beam.angle())
	if pending:
		draw_dashed_line(start, end, tint.lightened(0.45), 2.0, 12.0, true, true)
	else:
		draw_line(start, end, tint.lightened(0.5), 2.0, true)
