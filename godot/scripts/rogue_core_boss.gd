class_name ShooterRogueCoreBoss
extends ShooterRogueBoss

signal interlude_started
signal summons_requested

const BLACK := ShooterColor.Hue.BLACK
const CORE_RADIUS := 33.0
const FIRST_RING_PROGRESS := 0.12
const LAST_RING_PROGRESS := 0.84

enum Barrage { RETURNING, WARNING, ACTIVE }

var _barrage := Barrage.RETURNING
var _barrage_elapsed := 0.0
var _barrage_angle := 0.0
var _barrage_start_angle := 0.0
var _barrage_beams: Array[ShooterRogueVineField]
var _next_ring := 0
var _fan_left := 0.0
var _laser: ShooterRogueVineField
var _laser_casts_left := 0
var _vortex: ShooterRogueBossField
var _fire_trails: Array[ShooterRogueBossField]
var _fire_left := 0.0
var _second_fireball := false
var _stain_left := 0.0


func _ready() -> void:
	super._ready()
	combat_color = BLACK
	collision_mask = ShooterArena.WORLD
	target.add_collision_exception_with(self)
	var shape := (get_child(0) as CollisionShape2D).shape as CircleShape2D
	shape.radius = CORE_RADIUS


func melee_hit_position(origin: Vector2, _aim := Vector2.ZERO, _reach := 0.0) -> Vector2:
	return global_position + global_position.direction_to(origin) * CORE_RADIUS


func resolve_attack_damage(base_damage: float, attack_color: ShooterColor.Hue, impact: Vector2) -> float:
	var damage := super.resolve_attack_damage(base_damage, attack_color, impact)
	if phase == 1:
		return minf(damage, maxf(0.0, health - max_health * 0.5))
	return damage


func boss_projectile_speed() -> float:
	return _seconds("projectile_speed")


func boss_splash_duration() -> float:
	return _seconds("splash_time") if phase == 2 else 0.0


func _base_move_cooldown(move: Move) -> float:
	return _seconds("summon_cooldown") if move == Move.SUMMON else super._base_move_cooldown(move)


func _physics_process(delta: float) -> void:
	if target.health <= 0.0:
		return
	if state == State.TRANSITION:
		_tick_interlude(delta)
		tick_feedback(delta)
		return
	if phase == 2:
		_tick_fire(delta)
	_contact_left = maxf(0.0, _contact_left - delta)
	if state == State.REST:
		var speed := _seconds("walk_speed")
		if phase == 2:
			speed *= _seconds("phase_two_speed_scale")
		_walk_toward_target(delta, speed, CORE_RADIUS + ShooterFighter.BODY_RADIUS)
	if state != State.DASH and _contact_left == 0.0 and _touches_player(global_position, global_position):
		var splash_hue := _random_hue() if phase == 2 and combat_color == BLACK else combat_color
		target.receive_splash_attack(_seconds("contact_damage"), combat_color, _aim_at(global_position),
			boss_splash_duration(), splash_hue)
		_contact_left = _seconds("contact_interval")
	super._physics_process(delta)
	if state == State.LASER_FIRE and not is_instance_valid(_laser):
		_laser_casts_left -= 1
		if _laser_casts_left > 0:
			_second_wave = true
			if phase == 2:
				warning_hue = _random_hue()
			_warn(_seconds("chain_interval"))
			_prepare_laser()
		else:
			_rest_after_move(_seconds("recovery"))


func _touches_player(from: Vector2, to: Vector2) -> bool:
	var closest := Geometry2D.get_closest_point_to_segment(target.global_position, from, to)
	var reach := CORE_RADIUS + ShooterFighter.BODY_RADIUS + 0.6
	return closest.distance_squared_to(target.global_position) <= reach * reach


func _aim_at(origin: Vector2) -> Vector2:
	var heading := origin.direction_to(target.global_position)
	return facing if heading.is_zero_approx() else heading


func _random_hue() -> ShooterColor.Hue:
	return ShooterColor.PIGMENTS[_rng.randi_range(0, ShooterColor.PIGMENTS.size() - 1)]


func _choose_move() -> void:
	var allowed: Array[Move] = [Move.VORTEX, Move.LASER]
	if phase == 1 and global_position.distance_to(target.global_position) >= 120.0:
		allowed.append(Move.DASH)
	if phase == 2:
		allowed = [Move.SEEDS, Move.LASER, Move.BUBBLES, Move.FIRE_RING, Move.SUMMON]
	_select_move(allowed)


func force_move(move: Move) -> void:
	if state == State.TRANSITION or (phase == 2 and move == Move.DASH):
		return
	active_move = move
	_second_wave = false
	warning_hue = _random_hue() if phase == 2 else GREEN
	match move:
		Move.DASH:
			warning_hue = RED
			_aim_charge(_aim_at(global_position))
		Move.VORTEX:
			warning_hue = BLUE
	if phase == 1:
		combat_color = warning_hue
	_warn(_seconds("laser_warning") if move == Move.LASER else _seconds("attack_warning"))
	match move:
		Move.VORTEX:
			_vortex = _prepare_vortex()
		Move.LASER:
			_laser_casts_left = mini(2 + int(settings.get("endless_laser_bonus", 0)), 3)
			_prepare_laser()


func _warn(duration: float) -> void:
	state = State.WARNING
	time_left = duration
	_warning_duration = duration
	queue_redraw()


func _release_move() -> void:
	match active_move:
		Move.DASH:
			_launch_dash()
			return
		Move.VORTEX:
			_emit_ring(_vortex.global_position, int(settings["ring_count"]), RED,
				_aim_at(_vortex.global_position).angle(), deg_to_rad(_seconds("ring_gap")) * 0.5)
			if _queue_second_wave():
				_vortex = _prepare_vortex()
				return
		Move.LASER:
			if phase == 1 and not _second_wave:
				_emit_bubbles(BLUE)
			state = State.LASER_FIRE
			return
		Move.SEEDS:
			_emit_fan(_aim_at(global_position), ShooterColor.Hue.WHITE)
		Move.BUBBLES:
			_emit_bubbles(ShooterColor.Hue.WHITE)
		Move.FIRE_RING:
			_emit_ring(global_position, int(settings["ring_count"]), ShooterColor.Hue.WHITE)
		Move.SUMMON:
			state = State.SUMMON_WAIT
			summons_requested.emit()
			return
	_finish_attack_wave()


func finish_summon_wave() -> void:
	if state == State.SUMMON_WAIT:
		_finish_attack_wave()


func _finish_attack_wave() -> void:
	if phase != 2 or not _queue_second_wave():
		_rest_after_move(_seconds("recovery"))


func _queue_second_wave() -> bool:
	if _second_wave:
		return false
	_second_wave = true
	if phase == 2:
		warning_hue = _random_hue()
	_warn(_seconds("chain_interval"))
	return true


func _launch_dash() -> void:
	state = State.DASH
	_dash_hit = false
	_emit_fan(facing, GREEN)


func _tick_charge_dash(delta: float) -> void:
	var from := global_position
	var impact := move_and_collide(facing * _seconds("dash_speed") * delta)
	if not from.is_equal_approx(global_position):
		dash_traveled.emit(from, global_position)
	if not _dash_hit and _touches_player(from, global_position):
		_dash_hit = true
		target.receive_attack(_seconds("dash_damage"), RED, facing)
		target.colored_knockback(facing * _seconds("dash_push"), 0.0, RED)
	if impact != null:
		_record_wall_impact(impact.get_position(), impact.get_normal())
		if not _second_wave:
			_second_wave = true
			_aim_charge(_aim_at(global_position))
			_launch_dash()
		else:
			_contact_left = _seconds("contact_interval")
			_rest_after_move(_seconds("recovery"))


func _emit_fan(heading: Vector2, hue: ShooterColor.Hue) -> void:
	var count := int(settings["fan_count"])
	var half := deg_to_rad(_seconds("fan_angle")) * 0.5
	for index in count:
		var angle := lerpf(-half, half, float(index) / (count - 1))
		var ray := heading.rotated(angle)
		var tint := _random_hue() if hue == ShooterColor.Hue.WHITE else hue
		projectile_requested.emit(global_position + ray * (CORE_RADIUS + 5.0), ray, false, _seconds("fan_damage"), tint)


func _emit_ring(origin: Vector2, count: int, hue: ShooterColor.Hue, gap_angle := 0.0, half_gap := 0.0) -> void:
	for index in count:
		var angle := TAU * index / count
		if absf(angle_difference(gap_angle, angle)) < half_gap:
			continue
		var ray := Vector2.from_angle(angle)
		var tint := _random_hue() if hue == ShooterColor.Hue.WHITE else hue
		projectile_requested.emit(origin + ray * (CORE_RADIUS + 5.0), ray, false, _seconds("ring_damage"), tint)


func _prepare_laser() -> void:
	_laser = _beam(_aim_at(global_position), warning_hue, time_left, _seconds("laser_time"), INF)
	laser_warned.emit()


func _beam(heading: Vector2, hue: ShooterColor.Hue, warning: float, lifetime: float, interval: float,
		audible := true) -> ShooterRogueVineField:
	var field := ShooterRogueVineField.new()
	field.target = target
	field.hue = hue
	field.start = attack_root.to_local(global_position)
	field.end = attack_root.to_local(RogueArena.ray_to_room_edge(global_position, heading))
	field.radius = _seconds("laser_width") * 0.5
	field.damage = _seconds("laser_damage")
	field.warning_left = warning
	field.active_left = lifetime
	field.damage_interval = interval
	field.splash_duration = boss_splash_duration()
	if audible:
		field.activated.connect(laser_fired.emit)
	attack_root.add_child(field)
	return field


func _emit_bubbles(hue: ShooterColor.Hue) -> void:
	var count := int(settings["bubble_count"])
	var bounds := RogueArena.ROOM.grow(-ShooterRogueBossBubble.RADIUS - 1.0)
	for index in count:
		var tint := _random_hue() if hue == ShooterColor.Hue.WHITE else hue
		var at := global_position + Vector2.from_angle(TAU * index / count) * (CORE_RADIUS + 20.0)
		_spawn_bubble(at.clamp(bounds.position, bounds.end), tint)


func _on_health_changed(current: float, maximum: int) -> void:
	if phase != 1 or state == State.TRANSITION or current <= 0.0 or current > maximum * 0.5:
		return
	state = State.TRANSITION
	combat_color = BLACK
	_barrage = Barrage.RETURNING
	clear_attacks()
	interlude_started.emit()


func _tick_interlude(delta: float) -> void:
	match _barrage:
		Barrage.RETURNING:
			var center := RogueArena.ROOM.get_center()
			move_and_collide((center - global_position).limit_length(_seconds("center_speed") * delta))
			if global_position.is_equal_approx(center):
				_begin_barrage()
		Barrage.WARNING:
			time_left = maxf(0.0, time_left - delta)
			if time_left == 0.0:
				_barrage = Barrage.ACTIVE
		Barrage.ACTIVE:
			_tick_barrage(delta)


func _begin_barrage() -> void:
	_barrage = Barrage.WARNING
	time_left = _seconds("barrage_warning")
	_barrage_start_angle = _aim_at(global_position).angle() + PI / 3.0
	_barrage_angle = _barrage_start_angle
	for index in ShooterColor.PIGMENTS.size():
		var heading := Vector2.from_angle(_barrage_angle + TAU * index / 3.0)
		_barrage_beams.append(_beam(heading, ShooterColor.PIGMENTS[index], time_left,
			_seconds("barrage_time"), _seconds("barrage_beam_interval"), index == 0))
	laser_warned.emit()


func _tick_barrage(delta: float) -> void:
	var duration := _seconds("barrage_time")
	_barrage_elapsed = minf(_barrage_elapsed + delta, duration)
	var progress := _barrage_elapsed / duration
	_barrage_angle = _barrage_start_angle + PI * (1.0 - absf(2.0 * progress - 1.0))
	for index in _barrage_beams.size():
		var beam := _barrage_beams[index]
		if is_instance_valid(beam):
			var heading := Vector2.from_angle(_barrage_angle + TAU * index / 3.0)
			beam.end = attack_root.to_local(RogueArena.ray_to_room_edge(global_position, heading))
	_fan_left -= delta
	if _fan_left <= 0.0 and progress < 0.92:
		_emit_fan(_aim_at(global_position), _random_hue())
		_fan_left = _seconds("barrage_fan_interval")
	var waves := int(settings["barrage_ring_waves"])
	var next_progress := lerpf(FIRST_RING_PROGRESS, LAST_RING_PROGRESS, float(_next_ring) / (waves - 1))
	if _next_ring < waves and progress >= next_progress:
		var hue := ShooterColor.PIGMENTS[_next_ring % ShooterColor.PIGMENTS.size()]
		_emit_ring(global_position, int(settings["barrage_ring_count"]), hue)
		_next_ring += 1
	if progress == 1.0:
		clear_attacks()
		_barrage_beams.clear()
		_move_cooldowns.clear()
		phase = 2
		_fire_left = _seconds("fire_cycle")
		state = State.REST
		time_left = _seconds("recovery")
		phase_changed.emit(phase)


func _tick_fire(delta: float) -> void:
	_fire_left -= delta
	if _fire_left <= 0.0:
		_launch_fireball()
		var gap := _seconds("chain_interval")
		_fire_left = maxf(gap, _seconds("fire_cycle") - gap) if _second_fireball else gap
		_second_fireball = not _second_fireball
	var stain := BLACK
	for index in range(_fire_trails.size() - 1, -1, -1):
		var trail := _fire_trails[index]
		if not is_instance_valid(trail):
			_fire_trails.remove_at(index)
		elif stain == BLACK and trail.covers(global_position):
			stain = trail.hue
	if stain != BLACK:
		combat_color = stain
		_stain_left = _seconds("stain_time")
		return
	_stain_left = maxf(0.0, _stain_left - delta)
	if _stain_left == 0.0:
		combat_color = BLACK


func _launch_fireball() -> void:
	var radius := _seconds("fire_radius")
	var bounds := RogueArena.ROOM.grow(-radius)
	var at := target.global_position.clamp(bounds.position, bounds.end)
	var field := _field(ShooterRogueBossField.Kind.FIRE, at)
	field.hue = _random_hue()
	field.splash_duration = boss_splash_duration()
	field.warning = _seconds("fire_warning")
	field.projectile_origin = global_position
	field.radius = radius
	field.lifetime = _seconds("fire_time")
	field.impact_damage = _seconds("fire_damage")
	field.damage = _seconds("fire_tick_damage")
	field.interval = _seconds("fire_interval")
	attack_root.add_child(field)
	_fire_trails.append(field)


func _draw() -> void:
	_draw_transition_backlight(157.0)
	var shell := Color("#a8aaba") if combat_color == BLACK else ShooterColor.PALETTE[combat_color]
	if state == State.WARNING and active_move == Move.DASH:
		var edge := to_local(RogueArena.ray_to_room_edge(global_position, facing))
		draw_line(Vector2.ZERO, edge, Color(shell, 0.25), CORE_RADIUS * 2.0, true)
		draw_dashed_line(Vector2.ZERO, edge, shell, 2.0, 14.0, true, true)
	var frame := ShooterEnemyBodyFrames.get_frame(ShooterEnemyBodyFrames.Shape.CORE, body_frame(ShooterEnemyBodyFrames.CORE_FRAMES))
	var base := ShooterColor.PALETTE[BLACK]
	draw_mesh(frame.fill, null, Transform2D.IDENTITY, base.lightened(0.09))
	var flash := clampf(hit_flash / HIT_FLASH_TIME, 0.0, 1.0)
	draw_polyline(frame.outline, shell.lightened(flash * 0.35), 3.5 + flash, true)
	draw_circle(Vector2.ZERO, 13.0, base, true, -1.0, true)
	draw_circle(Vector2.ZERO, 13.0, shell.darkened(0.65), false, 2.0, true)
	_draw_wall_sparks()
	_draw_transition_marker(54.0)
	if state == State.WARNING:
		draw_set_transform(Vector2.ZERO, -rotation)
		var bar := Rect2(-35.0, -56.0, 70.0, 5.0)
		draw_rect(bar.grow(1.5), Color("#0b1116"))
		bar.size.x *= time_left / _warning_duration
		draw_rect(bar, ShooterColor.PALETTE[warning_hue])
