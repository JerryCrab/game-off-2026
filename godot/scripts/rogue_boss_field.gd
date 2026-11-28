class_name ShooterRogueBossField
extends Node2D

enum Kind { FIRE, WATER, VORTEX }

const WALL_HALF_WIDTH := 19.0
var kind: Kind
var target: ShooterPlayer
var hue: ShooterColor.Hue
var warning: float
var lifetime: float
var radius: float
var core_radius: float
var damage: float
var impact_damage: float
var interval: float
var speed: float
var projectile_origin: Vector2
var gap_center: float
var wall_direction := 1.0
var _warning_left: float
var _remaining: float
var _tick_left := 0.0
var _wall_x: float
var _wall_hit := false


func _ready() -> void:
	z_index = 1
	_warning_left = warning
	_remaining = lifetime
	if kind == Kind.WATER:
		_wall_x = RogueArena.ROOM.position.x if wall_direction > 0.0 else RogueArena.ROOM.end.x


func _physics_process(delta: float) -> void:
	if target.health <= 0.0:
		return
	if _warning_left > 0.0:
		_warning_left = maxf(0.0, _warning_left - delta)
		if _warning_left == 0.0 and kind == Kind.FIRE:
			_tick_left = interval
			if _within(radius):
				_hurt(impact_damage)
	else:
		if kind == Kind.WATER:
			_tick_water(delta)
		else:
			_tick_area(delta)
		_remaining -= delta
		if _remaining <= 0.0:
			queue_free()
	queue_redraw()


func _within(distance: float) -> bool:
	return global_position.distance_squared_to(target.global_position) <= distance * distance


func _hurt(amount: float) -> void:
	target.receive_attack(amount, hue, global_position.direction_to(target.global_position))


func _tick_area(delta: float) -> void:
	if kind == Kind.VORTEX and _within(radius):
		var offset := global_position - target.global_position
		target.move_and_collide(offset.limit_length(speed * delta))
	_tick_left = maxf(0.0, _tick_left - delta)
	var threat_radius := core_radius if kind == Kind.VORTEX else radius
	if _within(threat_radius) and _tick_left == 0.0:
		_hurt(damage)
		_tick_left = interval


func _tick_water(delta: float) -> void:
	var previous_x := _wall_x
	_wall_x += wall_direction * speed * delta
	var player := target.global_position
	var reach := WALL_HALF_WIDTH + ShooterFighter.BODY_RADIUS
	var in_sweep := player.x >= minf(previous_x, _wall_x) - reach and player.x <= maxf(previous_x, _wall_x) + reach
	if not _wall_hit and in_sweep and absf(player.y - gap_center) + ShooterFighter.BODY_RADIUS >= radius:
		_wall_hit = true
		target.receive_attack(damage, hue, Vector2(wall_direction, 0))


func _draw() -> void:
	var tint := ShooterColor.PALETTE[hue]
	var pending := _warning_left > 0.0
	if kind == Kind.WATER:
		_draw_water(tint, pending)
		return
	draw_circle(Vector2.ZERO, radius, Color(tint, 0.12 if pending else 0.25), true, -1.0, true)
	draw_circle(Vector2.ZERO, radius, tint, false, 2.0, true)
	if kind == Kind.VORTEX:
		draw_circle(Vector2.ZERO, core_radius, Color(tint, 0.20 if pending else 0.63), true, -1.0, true)
		draw_circle(Vector2.ZERO, core_radius, tint.lightened(0.32), false, 2.0, true)
		if not pending:
			for index in range(3):
				var phase := _remaining * 3.0 + TAU * index / 3.0
				draw_arc(Vector2.ZERO, (radius + core_radius) * 0.5, phase, phase + 1.1, 16, tint, 2.0, true)
	elif pending:
		var progress := 1.0 - _warning_left / warning
		var ball := to_local(projectile_origin).lerp(Vector2.ZERO, progress) - Vector2(0, sin(progress * PI) * 62.0)
		draw_circle(ball, 7.0, tint, true, -1.0, true)
		draw_circle(ball, 3.0, tint.lightened(0.57), true, -1.0, true)


func _draw_water(tint: Color, pending: bool) -> void:
	var room := RogueArena.ROOM
	var start_x := maxf(room.position.x, _wall_x - WALL_HALF_WIDTH)
	var end_x := minf(room.end.x, _wall_x + WALL_HALF_WIDTH)
	if end_x <= start_x:
		return
	var top := Rect2(to_local(Vector2(start_x, room.position.y)),
		Vector2(end_x - start_x, gap_center - radius - room.position.y))
	var bottom := Rect2(to_local(Vector2(start_x, gap_center + radius)),
		Vector2(end_x - start_x, room.end.y - gap_center - radius))
	for segment in [top, bottom]:
		draw_rect(segment, Color(tint, 0.28 if pending else 0.53))
		draw_rect(segment, tint, false, 2)
	if pending:
		var edge := room.position.x if wall_direction > 0.0 else room.end.x
		var guide := to_local(Vector2(edge + wall_direction * 52, gap_center))
		draw_line(guide - Vector2(12, 0), guide + Vector2(12, 0), tint.lightened(0.6), 3, true)
		draw_line(guide - Vector2(0, 12), guide + Vector2(0, 12), tint.lightened(0.6), 3, true)
