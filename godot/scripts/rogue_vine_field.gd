class_name ShooterRogueVineField
extends Node2D

signal activated

const DAMAGEABLE_GROUP := &"shooter_breakable_vines"
const HEALTH_DISPLAY_TIME := 1.0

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
var max_health: float
var health: float
var _barrier: StaticBody2D
var _hit_left := 0.0
var _health_display_left := 0.0
var _active := false
var _last_impact: Vector2


func _ready() -> void:
	z_index = 1
	if not blocks_player:
		return
	health = max_health
	if max_health > 0.0:
		add_to_group(DAMAGEABLE_GROUP)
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
	if not _active:
		_active = true
		activated.emit()
	_hit_left = maxf(0.0, _hit_left - delta)
	_health_display_left = maxf(0.0, _health_display_left - delta)
	if _hit_left == 0.0:
		var player_at := to_local(target.global_position)
		var contact := Geometry2D.get_closest_point_to_segment(player_at, start, end)
		# Leave room for the safe margin used by CharacterBody2D at a solid vine.
		if contact.distance_to(player_at) <= radius + ShooterFighter.BODY_RADIUS + 1.0:
			var push_direction := contact.direction_to(player_at) if blocks_player else start.direction_to(end)
			target.receive_splash_attack(damage, hue, push_direction, splash_duration)
			_hit_left = damage_interval
	queue_redraw()


func can_take_damage() -> bool:
	return blocks_player and health > 0.0 and warning_left <= 0.0 and active_left > 0.0 and not is_queued_for_deletion()


func take_player_damage(amount: float, impact: Vector2) -> void:
	if amount <= 0.0 or not can_take_damage():
		return
	health = maxf(0.0, health - amount)
	if health == 0.0:
		hide()
		set_physics_process(false)
		_barrier.set_deferred("collision_layer", 0)
		queue_free()
		return
	_last_impact = Geometry2D.get_closest_point_to_segment(to_local(impact), start, end)
	_health_display_left = HEALTH_DISPLAY_TIME
	queue_redraw()


func melee_contact(origin: Vector2, aim: Vector2, reach: float, half_angle: float) -> Vector2:
	var from := to_global(start)
	var to := to_global(end)
	var closest := Geometry2D.get_closest_point_to_segment(origin, from, to)
	var reach_to_center := reach + radius
	if origin.distance_squared_to(closest) > reach_to_center * reach_to_center:
		return Vector2.INF
	if absf(aim.angle_to(closest - origin)) <= half_angle:
		return closest
	# A swing can still clip a long vine where it crosses the edge of the arc.
	for angle: float in [-half_angle, half_angle]:
		var point: Variant = Geometry2D.segment_intersects_segment(
			origin, origin + aim.rotated(angle) * reach_to_center, from, to)
		if point != null:
			return point
	return Vector2.INF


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
		if _health_display_left > 0.0:
			var bar := Rect2(_last_impact + Vector2(-22.0, -radius - 10.0), Vector2(44.0, 5.0))
			draw_rect(bar, Color("#142128"))
			bar.size.x *= health / max_health
			draw_rect(bar, tint.lightened(0.45))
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
