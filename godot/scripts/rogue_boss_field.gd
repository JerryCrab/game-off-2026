class_name ShooterRogueBossField
extends Node2D

enum Kind { FIRE, WATER, VORTEX }

const WALL_HALF_WIDTH := 19.0
const WATER_FRAME_COUNT := 18
const WATER_FRAME_TIME := 0.06
const WATER_FRAME_WIDTH := 96.0
## 图集每格两侧的透明留白固定，裁出真正的水流后按命中宽度等比平铺。
const WATER_STREAM := Rect2(25, 0, 46, 180)
var kind: Kind
var target: ShooterPlayer
var hue: ShooterColor.Hue
var warning: float
var lifetime: float
var radius: float
var core_radius: float
var damage: float
var impact_damage: float
var splash_duration := 0.0
var interval: float
var speed: float
var projectile_origin: Vector2
var gap_center: float
var wall_axis := Vector2.AXIS_X
var wall_direction := 1.0
var _warning_left: float
var _remaining: float
var _tick_left := 0.0
var _wall_position: float
var _wall_hit := false


func _ready() -> void:
	z_index = 1
	_warning_left = warning
	_remaining = lifetime
	if kind == Kind.WATER:
		_wall_position = _water_edge()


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


func covers(point: Vector2) -> bool:
	return _warning_left == 0.0 and not is_queued_for_deletion() and global_position.distance_squared_to(point) <= radius * radius


func _hurt(amount: float) -> void:
	target.receive_splash_attack(amount, hue, global_position.direction_to(target.global_position), splash_duration)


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
	var previous := _wall_position
	_wall_position += wall_direction * speed * delta
	var player := target.global_position
	var along := player[wall_axis]
	var reach := WALL_HALF_WIDTH + ShooterFighter.BODY_RADIUS
	var in_sweep := along >= minf(previous, _wall_position) - reach and along <= maxf(previous, _wall_position) + reach
	if not _wall_hit and in_sweep and absf(player[1 - wall_axis] - gap_center) + ShooterFighter.BODY_RADIUS >= radius:
		_wall_hit = true
		target.receive_attack(damage, hue, _water_vector(wall_direction, 0.0))


func _water_edge() -> float:
	var room := RogueArena.ROOM
	return room.position[wall_axis] if wall_direction > 0.0 else room.end[wall_axis]


func _water_vector(along: float, across: float) -> Vector2:
	return Vector2(along, across) if wall_axis == Vector2.AXIS_X else Vector2(across, along)


func _draw() -> void:
	var tint := ShooterColor.PALETTE[hue]
	var pending := _warning_left > 0.0
	if kind == Kind.WATER:
		_draw_water(tint, pending)
		return
	draw_circle(Vector2.ZERO, radius, Color(tint, 0.12 if pending else 0.25), true, -1.0, true)
	if kind == Kind.VORTEX:
		draw_circle(Vector2.ZERO, radius, tint, false, 2.0, true)
		if not pending:
			var size := Vector2.ONE * radius * 1.88
			ShooterVfx.centered(self, ShooterVfx.SWIRL, Vector2.ZERO, size,
				Color(tint.lightened(0.22), 0.72), -_remaining * 3.0)
		ShooterVfx.vortex_core(self, core_radius, _remaining * 6.0,
			Color(tint.lightened(0.18), 0.40 if pending else 0.96))
	elif pending:
		for segment in 12:
			var start := TAU * segment / 12.0
			draw_arc(Vector2.ZERO, radius, start, start + TAU / 20.0, 6, tint, 1.6, true)
		var progress := 1.0 - _warning_left / warning
		var ball := to_local(projectile_origin).lerp(Vector2.ZERO, progress) - Vector2(0, sin(progress * PI) * 62.0)
		var frame := posmod(floori((warning - _warning_left) * 24.0), 30)
		var texture := ShooterVfx.FIREBALL if hue == ShooterColor.Hue.RED else ShooterVfx.FIREBALL_NEUTRAL
		ShooterVfx.sheet_frame(self, texture, Vector2i(6, 5), frame, ball, Vector2(23, 26),
			tint.lightened(0.25))
		draw_circle(ball, 2.5, tint.lightened(0.58), true, -1.0, true)
	else:
		var frame := posmod(floori((lifetime - _remaining) * 23.0), 30)
		var size := Vector2.ONE * radius * 1.94
		var texture := ShooterVfx.FIRE_RING if hue == ShooterColor.Hue.RED else ShooterVfx.FIRE_RING_NEUTRAL
		ShooterVfx.sheet_frame(self, texture, Vector2i(6, 5), frame, Vector2.ZERO, size,
			Color(tint.lightened(0.16), 0.88))


func _draw_water(tint: Color, pending: bool) -> void:
	var room := RogueArena.ROOM
	var start := maxf(room.position[wall_axis], _wall_position - WALL_HALF_WIDTH)
	var end := minf(room.end[wall_axis], _wall_position + WALL_HALF_WIDTH)
	if end <= start:
		return
	var gap_axis := 1 - wall_axis
	var gap_start := clampf(gap_center - radius, room.position[gap_axis], room.end[gap_axis])
	var gap_end := clampf(gap_center + radius, room.position[gap_axis], room.end[gap_axis])
	var elapsed := warning - _warning_left + lifetime - _remaining
	var frame := posmod(floori(elapsed / WATER_FRAME_TIME), WATER_FRAME_COUNT)
	var horizontal := wall_axis == Vector2.AXIS_Y
	var wall_width := end - start
	var clip := _wall_position + WALL_HALF_WIDTH - end if horizontal else start - (_wall_position - WALL_HALF_WIDTH)
	var source_scale := WATER_STREAM.size.x / (WALL_HALF_WIDTH * 2.0)
	var source_x := frame * WATER_FRAME_WIDTH + WATER_STREAM.position.x + clip * source_scale
	var source_width := wall_width * source_scale
	var tile_length := WATER_STREAM.size.y / source_scale
	for segment in [Vector2(room.position[gap_axis], gap_start), Vector2(gap_end, room.end[gap_axis])]:
		var span: float = segment.y - segment.x
		if span <= 0.0:
			continue
		var origin := to_local(_water_vector(end if horizontal else start, segment.x))
		draw_set_transform(origin, -PI * 0.5 if horizontal else 0.0)
		var bounds := Rect2(0.0, 0.0, wall_width, span)
		draw_rect(bounds, Color(tint, 0.12 if pending else 0.20))
		for index in ceili(span / tile_length):
			var offset := index * tile_length
			var length := minf(tile_length, span - offset)
			var source := Rect2(source_x, 0.0, source_width, length * source_scale)
			draw_texture_rect_region(ShooterVfx.WATERFALL, Rect2(0.0, offset, wall_width, length),
				source, Color(tint, 0.35 if pending else 0.90))
		if pending:
			draw_rect(bounds, Color(tint, 0.65), false, 1.5)
		draw_set_transform(Vector2.ZERO)
	if pending:
		var guide := to_local(_water_vector(_water_edge() + wall_direction * 52, gap_center))
		draw_line(guide - Vector2(12, 0), guide + Vector2(12, 0), tint.lightened(0.6), 3, true)
		draw_line(guide - Vector2(0, 12), guide + Vector2(0, 12), tint.lightened(0.6), 3, true)
