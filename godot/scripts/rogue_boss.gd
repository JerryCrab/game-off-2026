class_name ShooterRogueBoss
extends ShooterEnemy

signal phase_changed(phase_number: int)

const RogueRooms := preload("res://scripts/rogue_rooms.gd")

enum Move { DASH, FIRE_RING, FIREBALLS, WATER_WALL, BUBBLES, VORTEX }
enum State { REST, WARNING, DASH, TRANSITION, WALL_RECOVERY }

const RED := ShooterColor.Hue.RED
const BLUE := ShooterColor.Hue.BLUE
const GREEN := ShooterColor.Hue.GREEN
const TIP := Vector2(39, 0)
const LEFT := Vector2(-28, -30)
const RIGHT := Vector2(-28, 30)
const REAR := Vector2(-28, 0)
const TIDE_RADIUS := 33.0
const TRIANGLE_WALK_RANGE := 150.0
const TRIANGLE_RECOVERY_RANGE := 64.0

var variant: int
var phase := 1
var state := State.REST
var active_move := Move.DASH
var attack_root: Node2D
var settings: Dictionary
var ring_projectiles: Array[ShooterProjectile]
var warning_hue := RED
var gap_angle := 0.0
var time_left := 0.85
var _warning_duration := 0.0
var _dash_length := 0.0
var _dash_hit := false
var _second_wave := false
var _last_move := -1
var _move_cooldowns: Dictionary[Move, float]
var _last_defense_hue := RED
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	pigment_experiment = true
	combat_color = RED if _triangle() else GREEN
	_last_defense_hue = combat_color
	max_health = int(settings["health"])
	knockback_scale = 0.0
	collision_layer = ShooterArena.ENEMY
	collision_mask = ShooterArena.WORLD | ShooterArena.PLAYER
	add_to_group(&"shooter_enemies")
	super._ready()
	var collider := get_child(0) as CollisionShape2D
	if _triangle():
		var triangle := ConvexPolygonShape2D.new()
		triangle.points = PackedVector2Array([TIP, LEFT, RIGHT])
		collider.shape = triangle
	else:
		(collider.shape as CircleShape2D).radius = TIDE_RADIUS
	health_changed.connect(_on_health_changed)


func _triangle() -> bool:
	return variant == RogueRooms.Encounter.TRIANGLE


func _seconds(field: String) -> float:
	return float(settings[field])


func defense_hue_at(point: Vector2) -> ShooterColor.Hue:
	if not _triangle():
		return combat_color
	return BLUE if point.is_finite() and to_local(point).y > 0.001 else RED


func melee_hit_position(origin: Vector2, aim := Vector2.ZERO, reach := 0.0) -> Vector2:
	if not _triangle():
		return global_position + global_position.direction_to(origin) * TIDE_RADIUS
	var local_origin := to_local(origin)
	if not aim.is_zero_approx():
		var aimed_hit := _triangle_ray_hit(local_origin, to_local(origin + aim * reach))
		if aimed_hit.is_finite():
			return to_global(aimed_hit)
	var center_hit := _triangle_ray_hit(local_origin, Vector2.ZERO)
	return to_global(center_hit) if center_hit.is_finite() else origin


func _triangle_ray_hit(from: Vector2, to: Vector2) -> Vector2:
	var closest := Vector2.INF
	var distance := INF
	for edge in [[TIP, LEFT], [LEFT, RIGHT], [RIGHT, TIP]]:
		var contact: Variant = Geometry2D.segment_intersects_segment(from, to, edge[0], edge[1])
		if contact is Vector2 and from.distance_squared_to(contact) < distance:
			closest = contact
			distance = from.distance_squared_to(contact)
	return closest


func receive_attack(base_damage: float, attack_color: ShooterColor.Hue,
		impact_direction := Vector2.ZERO, impact_position := Vector2.INF) -> void:
	_last_defense_hue = defense_hue_at(impact_position)
	super.receive_attack(base_damage, attack_color, impact_direction, impact_position)


func resolve_attack_damage(base_damage: float, attack_color: ShooterColor.Hue, _impact: Vector2) -> float:
	if state == State.TRANSITION:
		return 0.0
	return base_damage * float(experiment_settings.damage_multipliers[attack_color][_last_defense_hue])


func damage_feedback_hue() -> ShooterColor.Hue:
	return _last_defense_hue


func _on_health_changed(current: float, maximum: int) -> void:
	if phase != 1 or current <= 0.0 or current > maximum * 0.5:
		return
	phase = 2
	state = State.TRANSITION
	time_left = _seconds("phase_time")
	clear_attacks()
	_dash_hit = false
	collision_mask = ShooterArena.WORLD | ShooterArena.PLAYER
	_second_wave = false
	if _triangle():
		for move: Move in _move_cooldowns:
			_move_cooldowns[move] = minf(_move_cooldowns[move], _move_cooldown())
	if not _triangle():
		combat_color = BLUE
		_last_defense_hue = BLUE
	phase_changed.emit(phase)


func clear_attacks() -> void:
	for node: Node2D in attack_root.get_children():
		node.hide()
		node.set_physics_process(false)
		if node is ShooterFighter:
			node.collision_layer = 0
			node.remove_from_group(&"shooter_enemies")
		node.queue_free()
	for projectile in ring_projectiles:
		if is_instance_valid(projectile):
			projectile.hide()
			projectile.set_physics_process(false)
			projectile.remove_from_group(&"shooter_projectiles")
			projectile.queue_free()
	ring_projectiles.clear()


func _physics_process(delta: float) -> void:
	if target.health <= 0.0:
		return
	time_left = maxf(0.0, time_left - delta)
	for move: Move in _move_cooldowns:
		_move_cooldowns[move] = maxf(0.0, _move_cooldowns[move] - delta)
	match state:
		State.REST:
			if time_left == 0.0:
				_choose_move()
			if _triangle() and state == State.REST:
				_walk_toward_target(delta, _seconds("walk_speed"), TRIANGLE_WALK_RANGE)
		State.WALL_RECOVERY:
			if time_left > 0.0:
				_walk_toward_target(delta, _seconds("walk_speed") * _seconds("wall_speed_scale"), TRIANGLE_RECOVERY_RANGE)
			else:
				state = State.REST
		State.WARNING:
			if time_left == 0.0:
				_release_move()
		State.DASH:
			_tick_charge_dash(delta)
		State.TRANSITION:
			if time_left == 0.0:
				state = State.REST
				time_left = _seconds("recovery")
	tick_feedback(delta)


func _walk_toward_target(delta: float, speed: float, stop_distance: float) -> void:
	var offset := target.global_position - global_position
	var remaining := offset.length() - stop_distance
	if remaining <= 0.0:
		return
	facing = offset.normalized()
	rotation = facing.angle()
	move_and_collide(facing * minf(speed * delta, remaining))


func _choose_move() -> void:
	var distance := global_position.distance_to(target.global_position)
	var allowed: Array[Move] = []
	if _triangle():
		allowed = [Move.FIRE_RING]
		if distance >= 120.0:
			allowed.append(Move.DASH)
		if distance >= 60.0:
			allowed.append(Move.FIREBALLS)
	else:
		allowed = [Move.WATER_WALL, Move.BUBBLES]
		if distance >= 125.0:
			allowed.append(Move.VORTEX)
	var available: Array[Move] = []
	for move in allowed:
		if _move_cooldowns.get(move, 0.0) <= 0.0:
			available.append(move)
	if available.size() > 1:
		available.erase(_last_move)
	if not available.is_empty():
		force_move(available[_rng.randi_range(0, available.size() - 1)])


func force_move(move: Move) -> void:
	if state == State.WALL_RECOVERY:
		return
	active_move = move
	state = State.WARNING
	_second_wave = false
	warning_hue = RED if _triangle() and _rng.randi_range(0, 1) == 0 else BLUE
	var aim := global_position.direction_to(target.global_position)
	match move:
		Move.DASH:
			_aim_charge(aim)
			_dash_length = _distance_to_room_edge()
			time_left = _seconds("dash_warning")
		Move.FIRE_RING:
			gap_angle = aim.angle() + _rng.randf_range(-0.7, 0.7)
			time_left = _seconds("ring_warning")
		Move.FIREBALLS:
			time_left = _seconds("fire_warning")
			_prepare_fireballs(aim)
		Move.WATER_WALL:
			time_left = _seconds("water_warning")
			_prepare_water_wall()
		Move.BUBBLES:
			time_left = _seconds("bubble_warning")
		Move.VORTEX:
			time_left = _seconds("vortex_warning")
			_prepare_vortex()
	_warning_duration = time_left
	queue_redraw()


func _release_move() -> void:
	match active_move:
		Move.DASH:
			state = State.DASH
			_dash_hit = false
			return
		Move.FIRE_RING:
			_shoot_ring()
			if phase == 2 and not _second_wave:
				_second_wave = true
				warning_hue = BLUE if warning_hue == RED else RED
				gap_angle += deg_to_rad(_seconds("double_ring_offset"))
				time_left = _seconds("double_ring_interval")
				_warning_duration = time_left
				return
		Move.FIREBALLS:
			if phase == 2 and not _second_wave:
				_second_wave = true
				warning_hue = BLUE if warning_hue == RED else RED
				time_left = _seconds("double_fire_interval")
				_warning_duration = time_left
				_prepare_fireballs(global_position.direction_to(target.global_position))
				return
		Move.WATER_WALL:
			_rest_after_move(_seconds("water_recovery") + _water_travel_time())
			return
		Move.BUBBLES:
			_release_bubbles()
		Move.VORTEX:
			_rest_after_move(_seconds("vortex_time"))
			return
	_rest_after_move(_seconds("recovery"))


func _rest_after_move(seconds: float, recovery_state := State.REST) -> void:
	state = recovery_state
	time_left = seconds
	_last_move = active_move
	_move_cooldowns[active_move] = _move_cooldown() + seconds


func _move_cooldown() -> float:
	var base := _seconds("cooldown")
	return base * _seconds("phase_two_cooldown_scale") if _triangle() and phase == 2 else base


func _aim_charge(aim: Vector2) -> void:
	if not aim.is_zero_approx():
		facing = aim
		rotation = facing.angle()


func _distance_to_room_edge() -> float:
	var start := global_position
	var finish := start + facing * 2048.0
	var rect := RogueArena.ROOM
	var top_right := Vector2(rect.end.x, rect.position.y)
	var bottom_left := Vector2(rect.position.x, rect.end.y)
	for edge in [[rect.position, top_right], [top_right, rect.end], [rect.end, bottom_left], [bottom_left, rect.position]]:
		var contact: Variant = Geometry2D.segment_intersects_segment(start, finish, edge[0], edge[1])
		if contact is Vector2:
			return start.distance_to(contact)
	return 0.0


func _tick_charge_dash(delta: float) -> void:
	var start := global_position
	var impact := move_and_collide(facing * _seconds("dash_speed") * delta)
	if not start.is_equal_approx(global_position):
		dash_traveled.emit(start, global_position)
	if impact == null:
		return
	if impact.get_collider() == target:
		if not _dash_hit:
			_dash_hit = true
			var hue := defense_hue_at(impact.get_position())
			target.receive_attack(_seconds("dash_damage"), hue, facing, impact.get_position())
			target.colored_knockback(facing * _seconds("dash_push"), 0.0, hue)
		collision_mask = ShooterArena.WORLD
		return
	collision_mask = ShooterArena.WORLD | ShooterArena.PLAYER
	if _triangle() and phase == 2 and not _second_wave:
		_second_wave = true
		_dash_hit = false
		_aim_charge(global_position.direction_to(target.global_position))
		return
	var duration := _seconds("wall_stun")
	if phase == 2:
		duration *= _seconds("phase_two_wall_scale")
	_rest_after_move(duration, State.WALL_RECOVERY)


func _shoot_ring() -> void:
	var count := int(settings["ring_count"])
	var half_gap := deg_to_rad(_seconds("ring_gap")) * 0.5
	for index in range(count):
		var angle := TAU * index / count
		if absf(angle_difference(gap_angle, angle)) < half_gap:
			continue
		var direction := Vector2.from_angle(angle)
		projectile_requested.emit(global_position + direction * 34.0, direction,
			false, _seconds("ring_damage"), warning_hue)


func _prepare_fireballs(aim: Vector2) -> void:
	var heading := facing if aim.is_zero_approx() else aim
	var spread := heading.orthogonal() * 69.0
	var bounds := RogueArena.ROOM.grow(-14.0)
	var margin := spread.abs() * 2.0
	var center := target.global_position.clamp(bounds.position + margin, bounds.end - margin)
	for offset in [0, 1, -1, 2, -2]:
		var hazard := _field(ShooterRogueBossField.Kind.FIRE, center + spread * offset)
		hazard.projectile_origin = global_position
		hazard.radius = _seconds("fire_radius")
		hazard.lifetime = _seconds("fire_time")
		hazard.impact_damage = _seconds("fire_damage")
		hazard.damage = _seconds("fire_tick_damage")
		hazard.interval = _seconds("fire_interval")
		attack_root.add_child(hazard)


func _water_travel_time() -> float:
	return (RogueArena.ROOM.size.x + ShooterRogueBossField.WALL_HALF_WIDTH) / _seconds("water_speed")


func _prepare_water_wall() -> void:
	var hazard := _field(ShooterRogueBossField.Kind.WATER, Vector2.ZERO)
	var room := RogueArena.ROOM
	var half_gap := _seconds("water_gap") * 0.5
	var margin := half_gap + 16.0
	hazard.wall_direction = 1.0 if _rng.randi_range(0, 1) == 0 else -1.0
	hazard.gap_center = clampf(target.global_position.y + _rng.randf_range(-85.0, 85.0),
		room.position.y + margin, room.end.y - margin)
	hazard.radius = half_gap
	hazard.speed = _seconds("water_speed")
	hazard.damage = _seconds("water_damage")
	hazard.lifetime = _water_travel_time()
	attack_root.add_child(hazard)


func _prepare_vortex() -> void:
	var hazard := _field(ShooterRogueBossField.Kind.VORTEX, target.global_position)
	hazard.radius = _seconds("vortex_radius")
	hazard.core_radius = minf(hazard.radius, _seconds("vortex_core"))
	hazard.speed = _seconds("vortex_speed")
	hazard.damage = _seconds("vortex_damage")
	hazard.interval = _seconds("vortex_interval")
	hazard.lifetime = _seconds("vortex_time")
	attack_root.add_child(hazard)


func _field(kind: ShooterRogueBossField.Kind, origin: Vector2) -> ShooterRogueBossField:
	var hazard := ShooterRogueBossField.new()
	hazard.kind = kind
	hazard.target = target
	hazard.position = attack_root.to_local(origin)
	hazard.warning = time_left
	hazard.hue = warning_hue
	return hazard


func _release_bubbles() -> void:
	var count := int(settings["bubble_count"])
	for index in range(count):
		var bubble := ShooterRogueBossBubble.new()
		bubble.target = target
		bubble.experiment_settings = experiment_settings
		bubble.max_health = int(settings["bubble_health"])
		bubble.move_speed = _seconds("bubble_speed")
		bubble.duration = _seconds("bubble_time")
		bubble.damage = _seconds("bubble_damage")
		bubble.position = attack_root.to_local(global_position + Vector2.from_angle(TAU * index / count) * 49.0)
		attack_root.add_child(bubble)


func _draw() -> void:
	var blue := ShooterColor.PALETTE[BLUE]
	if state == State.WARNING:
		_draw_warning()
	if _triangle():
		draw_colored_polygon(PackedVector2Array([TIP, LEFT, REAR]), ShooterColor.PALETTE[RED])
		draw_colored_polygon(PackedVector2Array([TIP, REAR, RIGHT]), blue)
		draw_polyline(PackedVector2Array([TIP, LEFT, RIGHT, TIP]), Color("#ecd8dc"), 2.0, true)
		draw_line(TIP, REAR, Color("#18222a"), 2.0, true)
	else:
		var outer := ShooterColor.PALETTE[GREEN] if phase == 1 else blue
		draw_circle(Vector2.ZERO, 30.0, outer, false, 6.0, true)
		draw_circle(Vector2.ZERO, 20.0, blue, false, 5.0, true)
	if hit_flash > 0.0 or state == State.TRANSITION:
		draw_circle(Vector2.ZERO, 40.0, Color("#fff4d3"), false, 2.0, true)
	if state == State.WALL_RECOVERY:
		draw_arc(Vector2.ZERO, 43.0, -PI * 0.8, PI * 0.8, 28, Color("#f2c14e"), 2.5, true)
		draw_set_transform(Vector2.ZERO, -rotation)
		draw_string(ThemeDB.fallback_font, Vector2(-44, -47), "撞墙减速", HORIZONTAL_ALIGNMENT_CENTER, 88, 14, Color("#f2c14e"))
	if state == State.WARNING:
		draw_set_transform(Vector2.ZERO, -rotation)
		var bounds := Rect2(-33, -51, 66, 5)
		draw_rect(bounds.grow(1.5), Color("#0b1116"))
		bounds.size.x *= time_left / _warning_duration
		draw_rect(bounds, ShooterColor.PALETTE[warning_hue])


func _draw_warning() -> void:
	var tint := ShooterColor.PALETTE[warning_hue]
	match active_move:
		Move.DASH:
			var width := maxf(0.0, _dash_length - 1.0)
			draw_rect(Rect2(0, -30, width, 30), Color(ShooterColor.PALETTE[RED], 0.24))
			draw_rect(Rect2(0, 0, width, 30), Color(ShooterColor.PALETTE[BLUE], 0.24))
			draw_line(Vector2.ZERO, Vector2(width, 0), Color("#f4ced4"), 1.5, true)
		Move.FIRE_RING:
			var local_angle := gap_angle - rotation
			var half_gap := deg_to_rad(_seconds("ring_gap")) * 0.5
			draw_arc(Vector2.ZERO, 57.0, local_angle + half_gap, local_angle + TAU - half_gap, 50, tint, 3.0, true)
			for angle in [local_angle - half_gap, local_angle + half_gap]:
				var ray := Vector2.from_angle(angle)
				draw_line(ray * 46.0, ray * 85.0, tint, 2.0, true)
		Move.BUBBLES:
			var count := int(settings["bubble_count"])
			for index in range(count):
				draw_circle(Vector2.from_angle(TAU * index / count) * 49.0, 9.0, tint, false, 2.0, true)
