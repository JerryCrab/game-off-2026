class_name ShooterRogueBoss
extends ShooterEnemy

signal phase_changed(phase_number: int)
signal laser_warned
signal laser_fired

const RogueRooms := preload("res://scripts/rogue_rooms.gd")

enum Move { DASH, FIRE_RING, FIREBALLS, WATER_WALL, BUBBLES, VORTEX, VINES, SEEDS, SWEEP, LASER, SUMMON }
enum State { REST, WARNING, DASH, TRANSITION, WALL_RECOVERY, WATER_SWEEP, LASER_FIRE, SUMMON_WAIT }

const RED := ShooterColor.Hue.RED
const BLUE := ShooterColor.Hue.BLUE
const GREEN := ShooterColor.Hue.GREEN
const TIP := ShooterEnemyBodyFrames.TRIANGLE_TIP
const LEFT := ShooterEnemyBodyFrames.TRIANGLE_LEFT
const RIGHT := ShooterEnemyBodyFrames.TRIANGLE_RIGHT
const REAR := ShooterEnemyBodyFrames.TRIANGLE_REAR
const TIDE_RADIUS := ShooterEnemyBodyFrames.TIDE_RADIUS
const BUBBLE_SPAWN_RADIUS := TIDE_RADIUS + ShooterRogueBossBubble.RADIUS + 4.0
const TRIANGLE_WALK_RANGE := 150.0
const TRIANGLE_RECOVERY_RANGE := 64.0
const WALL_IMPACT_TIME := 0.22
const TRANSITION_LIGHT := Color("#d5f0ff")

var variant: int
var phase := 1
var state := State.REST
var active_move := Move.DASH
var attack_root: Node2D
var settings: Dictionary
var attack_projectiles: Array[ShooterProjectile]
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
var _contact_left := 0.0
var _water_axis := Vector2.AXIS_X
var _water_wall: ShooterRogueBossField
var _wall_hit_point := Vector2.ZERO
var _wall_hit_normal := Vector2.LEFT
var _wall_impact_left := 0.0
var _transition_light_phase := 0.0


func _ready() -> void:
	_rng.randomize()
	body_animation_fps = ShooterEnemyBodyFrames.BOSS_FPS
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
	elif _tide():
		(collider.shape as CircleShape2D).radius = TIDE_RADIUS
		collision_mask = ShooterArena.WORLD
		target.add_collision_exception_with(self)
		facing = Vector2.from_angle(_rng.randf_range(0.0, TAU))
	health_changed.connect(_on_health_changed)


func _triangle() -> bool:
	return variant == RogueRooms.Encounter.TRIANGLE


func _tide() -> bool:
	return variant == RogueRooms.Encounter.RING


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
		impact_direction := Vector2.ZERO, impact_position := Vector2.INF) -> float:
	_last_defense_hue = defense_hue_at(impact_position)
	return super.receive_attack(base_damage, attack_color, impact_direction, impact_position)


func resolve_attack_damage(base_damage: float, attack_color: ShooterColor.Hue, _impact: Vector2) -> float:
	if state == State.TRANSITION:
		return 0.0
	return base_damage * (float(experiment_settings.damage_multipliers[attack_color][_last_defense_hue])
		+ counter_bonus_against(attack_color, _last_defense_hue))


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
	_second_wave = false
	for move: Move in _move_cooldowns:
		_move_cooldowns[move] = minf(_move_cooldowns[move], _move_cooldown(move))
	if _triangle():
		collision_mask = ShooterArena.WORLD | ShooterArena.PLAYER
	elif _tide():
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
	for projectile in attack_projectiles:
		if is_instance_valid(projectile):
			projectile.hide()
			projectile.set_physics_process(false)
			projectile.remove_from_group(&"shooter_projectiles")
			projectile.queue_free()
	attack_projectiles.clear()


func _physics_process(delta: float) -> void:
	if target.health <= 0.0:
		return
	if _tide():
		_tick_tide_motion(delta)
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
		State.WATER_SWEEP:
			if not is_instance_valid(_water_wall):
				_finish_water_sweep()
		State.TRANSITION:
			if time_left == 0.0:
				state = State.REST
				time_left = _seconds("recovery")
	tick_feedback(delta)


func _tick_tide_motion(delta: float) -> void:
	_contact_left = maxf(0.0, _contact_left - delta)
	var speed := _seconds("move_speed")
	if phase == 2:
		speed *= _seconds("phase_two_speed_scale")
	var distance := speed * delta
	var contact_damage := _seconds("contact_damage")
	# Keep the unused part of the step after a wall impact, including at corners.
	for bounce in range(3):
		var start := global_position
		var impact := move_and_collide(facing * distance)
		if contact_damage > 0.0 and _contact_left == 0.0:
			var closest := Geometry2D.get_closest_point_to_segment(target.global_position, start, global_position)
			var reach := TIDE_RADIUS + ShooterFighter.BODY_RADIUS
			if closest.distance_squared_to(target.global_position) <= reach * reach:
				target.receive_attack(contact_damage, BLUE, facing, closest)
				_contact_left = _seconds("contact_interval")
		if impact == null:
			return
		facing = impact.get_normal().rotated(_rng.randf_range(-PI * 0.38, PI * 0.38))
		distance = impact.get_remainder().length()
		if distance <= 0.01:
			return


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
	_select_move(allowed)


func _select_move(allowed: Array[Move]) -> void:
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
			_water_axis = Vector2.AXIS_X if _rng.randi_range(0, 1) == 0 else Vector2.AXIS_Y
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
			state = State.WATER_SWEEP
			return
		Move.BUBBLES:
			_release_bubbles()
			if _start_second_tide_wave():
				return
		Move.VORTEX:
			if _start_second_tide_wave():
				_prepare_vortex()
				return
	_rest_after_move(_seconds("recovery"))


func _finish_water_sweep() -> void:
	if _start_second_tide_wave():
		state = State.WARNING
		_water_axis = Vector2.AXIS_Y if _water_axis == Vector2.AXIS_X else Vector2.AXIS_X
		_prepare_water_wall()
		return
	_rest_after_move(_seconds("water_recovery"))


func _start_second_tide_wave() -> bool:
	if phase != 2 or _second_wave:
		return false
	_second_wave = true
	time_left = _seconds("double_cast_interval")
	_warning_duration = time_left
	return true


func _rest_after_move(seconds: float, recovery_state := State.REST) -> void:
	state = recovery_state
	time_left = seconds
	_last_move = active_move
	_move_cooldowns[active_move] = _move_cooldown(active_move) + seconds


func _move_cooldown(move: Move) -> float:
	var base := _base_move_cooldown(move)
	return base * _seconds("phase_two_cooldown_scale") if phase == 2 else base


func _base_move_cooldown(_move: Move) -> float:
	return _seconds("cooldown")


func death_burst_hues() -> Array[ShooterColor.Hue]:
	var hues: Array[ShooterColor.Hue] = []
	match variant:
		RogueRooms.Encounter.TRIANGLE:
			hues = [RED, BLUE]
		RogueRooms.Encounter.RING:
			hues = [BLUE]
			if phase == 1:
				hues.append(GREEN)
		RogueRooms.Encounter.VINE:
			hues = [GREEN, RED]
		_:
			hues = [ShooterColor.Hue.BLACK]
			if combat_color != ShooterColor.Hue.BLACK:
				hues.append(combat_color)
	return hues


func boss_projectile_speed() -> float:
	return _seconds("ring_speed")


func boss_splash_duration() -> float:
	return 0.0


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
	_record_wall_impact(impact.get_position(), impact.get_normal())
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
	var count := clampi(int(settings.get("fireball_count", 5)), 1, 7)
	var margin := spread.abs() * float(count / 2)
	var center := target.global_position.clamp(bounds.position + margin, bounds.end - margin)
	var offsets := [0, 1, -1, 2, -2, 3, -3]
	for index in count:
		var offset: int = offsets[index]
		var hazard := _field(ShooterRogueBossField.Kind.FIRE, center + spread * offset)
		hazard.projectile_origin = global_position
		hazard.radius = _seconds("fire_radius")
		hazard.lifetime = _seconds("fire_time")
		hazard.impact_damage = _seconds("fire_damage")
		hazard.damage = _seconds("fire_tick_damage")
		hazard.interval = _seconds("fire_interval")
		attack_root.add_child(hazard)


func _water_travel_time() -> float:
	return (RogueArena.ROOM.size[_water_axis] + ShooterRogueBossField.WALL_HALF_WIDTH) / _seconds("water_speed")


func _prepare_water_wall() -> void:
	var hazard := _field(ShooterRogueBossField.Kind.WATER, Vector2.ZERO)
	var room := RogueArena.ROOM
	var half_gap := _seconds("water_gap") * 0.5
	var margin := half_gap + 16.0
	var gap_axis := 1 - _water_axis
	hazard.wall_axis = _water_axis
	hazard.wall_direction = 1.0 if _rng.randi_range(0, 1) == 0 else -1.0
	hazard.gap_center = clampf(target.global_position[gap_axis] + _rng.randf_range(-85.0, 85.0),
		room.position[gap_axis] + margin, room.end[gap_axis] - margin)
	hazard.radius = half_gap
	hazard.speed = _seconds("water_speed")
	hazard.damage = _seconds("water_damage")
	hazard.lifetime = _water_travel_time()
	_water_wall = hazard
	attack_root.add_child(hazard)


func _prepare_vortex() -> ShooterRogueBossField:
	var radius := _seconds("vortex_radius")
	var bounds := RogueArena.ROOM.grow(-radius)
	var landing := Vector2(_rng.randf_range(bounds.position.x, bounds.end.x),
		_rng.randf_range(bounds.position.y, bounds.end.y))
	var hazard := _field(ShooterRogueBossField.Kind.VORTEX, landing)
	hazard.radius = radius
	hazard.core_radius = minf(hazard.radius, _seconds("vortex_core"))
	hazard.speed = _seconds("vortex_speed")
	hazard.damage = _seconds("vortex_damage")
	hazard.interval = _seconds("vortex_interval")
	hazard.lifetime = _seconds("vortex_time")
	attack_root.add_child(hazard)
	return hazard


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
		_spawn_bubble(_bubble_spawn_point(index, count), BLUE)


func _spawn_bubble(at: Vector2, hue: ShooterColor.Hue) -> void:
	var bubble := ShooterRogueBossBubble.new()
	bubble.target = target
	bubble.experiment_settings = experiment_settings
	bubble.max_health = int(settings["bubble_health"])
	bubble.one_hit = true
	bubble.move_speed = _seconds("bubble_speed")
	bubble.duration = _seconds("bubble_time")
	bubble.damage = _seconds("bubble_damage")
	bubble.hue = hue
	bubble.splash_duration = boss_splash_duration()
	bubble.position = attack_root.to_local(at)
	attack_root.add_child(bubble)
	var world := attack_root.get_parent() as Node2D
	if world != null:
		bubble.died.connect(func() -> void:
			ShooterDeathBurst.spawn(world, bubble.global_position, target.global_position, [bubble.hue], 0.7))


func _bubble_spawn_point(index: int, count: int) -> Vector2:
	var bounds := RogueArena.ROOM.grow(-ShooterRogueBossBubble.RADIUS - 1.0)
	var point := global_position + Vector2.from_angle(TAU * index / count) * BUBBLE_SPAWN_RADIUS
	return point.clamp(bounds.position, bounds.end)


func tick_feedback(delta: float) -> void:
	_wall_impact_left = maxf(0.0, _wall_impact_left - delta)
	_transition_light_phase = fposmod(_transition_light_phase + delta * TAU * 0.85, TAU) if state == State.TRANSITION else 0.0
	super.tick_feedback(delta)


func _draw_transition_backlight(diameter: float, tint := TRANSITION_LIGHT) -> void:
	if state == State.TRANSITION:
		var strength := 0.72 + 0.10 * sin(_transition_light_phase)
		ShooterVfx.centered(self, ShooterVfx.STATE_BACKLIGHT, Vector2.ZERO, Vector2.ONE * diameter,
			Color(tint, strength))


func _draw_transition_marker(label_height: float) -> void:
	if state != State.TRANSITION:
		return
	var pulse := sin(_transition_light_phase)
	ShooterVfx.centered(self, ShooterVfx.STATE_STAR, Vector2.ZERO, Vector2.ONE * (31.0 + pulse * 4.0),
		Color(TRANSITION_LIGHT, 0.82 + pulse * 0.12))
	draw_set_transform(Vector2.ZERO, -global_rotation)
	draw_string_outline(ThemeDB.fallback_font, Vector2(-35, -label_height), GameText.t("无敌"),
		HORIZONTAL_ALIGNMENT_CENTER, 70, 14, 4, Color("#101923"))
	draw_string(ThemeDB.fallback_font, Vector2(-35, -label_height), GameText.t("无敌"),
		HORIZONTAL_ALIGNMENT_CENTER, 70, 14, TRANSITION_LIGHT)
	draw_set_transform(Vector2.ZERO)


func _record_wall_impact(point: Vector2, normal: Vector2) -> void:
	_wall_hit_point = point
	_wall_hit_normal = normal
	_wall_impact_left = WALL_IMPACT_TIME


func _draw_wall_sparks() -> void:
	if _wall_impact_left <= 0.0:
		return
	var remaining := _wall_impact_left / WALL_IMPACT_TIME
	for index in range(-2, 3):
		var direction := _wall_hit_normal.rotated(index * 0.50)
		var distance := lerpf(30.0 - absf(index) * 4.0, 5.0, remaining)
		var spot := to_local(_wall_hit_point + direction * distance)
		var size := Vector2(38.0 - absf(index) * 5.0, 8.0) * 2.0
		draw_set_transform(spot, direction.angle() - global_rotation)
		draw_texture_rect_region(ShooterVfx.IMPACT_SPARK, Rect2(-size * 0.5, size),
			Rect2(7, 112, 201, 32), Color(1.0, 0.74, 0.32, remaining))
	draw_set_transform(Vector2.ZERO)


func _draw() -> void:
	var blue := ShooterColor.PALETTE[BLUE]
	var flash := clampf(hit_flash / HIT_FLASH_TIME, 0.0, 1.0)
	var backlight := ShooterColor.PALETTE[RED] if _triangle() else blue
	_draw_transition_backlight(145.0 if _triangle() else 172.0, backlight)
	if state == State.WARNING:
		_draw_warning()
	var index := body_frame(ShooterEnemyBodyFrames.BOSS_FRAMES)
	if _triangle():
		var frame := ShooterEnemyBodyFrames.get_frame(ShooterEnemyBodyFrames.Shape.BOSS_TRIANGLE, index)
		draw_mesh(frame.fill, null, Transform2D.IDENTITY, ShooterColor.PALETTE[RED].lightened(0.08))
		draw_mesh(frame.second_fill, null, Transform2D.IDENTITY, blue.lightened(0.08))
		draw_polyline(frame.outline, Color("#ecd8dc").lerp(Color.WHITE, flash), 2.0 + flash, true)
		draw_line(TIP, REAR, Color("#18222a"), 2.0, true)
	else:
		var outer := ShooterColor.PALETTE[GREEN] if phase == 1 else blue
		var outer_frame := ShooterEnemyBodyFrames.get_frame(ShooterEnemyBodyFrames.Shape.TIDE_OUTER, index)
		var inner_frame := ShooterEnemyBodyFrames.get_frame(ShooterEnemyBodyFrames.Shape.TIDE_INNER, index + 4)
		draw_mesh(outer_frame.fill, null, Transform2D.IDENTITY, outer.lightened(0.08 + flash * 0.28))
		draw_mesh(inner_frame.fill, null, Transform2D.IDENTITY, blue.lightened(0.08 + flash * 0.28))
	_draw_wall_sparks()
	_draw_transition_marker(48.0 if _triangle() else 58.0)
	if state == State.WALL_RECOVERY:
		draw_set_transform(Vector2.ZERO, -global_rotation)
		draw_string(ThemeDB.fallback_font, Vector2(-44, -47), GameText.t("撞墙减速"), HORIZONTAL_ALIGNMENT_CENTER, 88, 14, Color("#f2c14e"))
	if state == State.WARNING:
		draw_set_transform(Vector2.ZERO, -rotation)
		var bounds := Rect2(-33, -51.0 if _triangle() else -TIDE_RADIUS - 16.0, 66, 5)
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
				draw_circle(to_local(_bubble_spawn_point(index, count)), 9.0, tint, false, 2.0, true)
