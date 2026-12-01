class_name ShooterRogueVineBoss
extends ShooterRogueBoss

const CELL_RADIUS := ShooterEnemyBodyFrames.VINE_RADIUS
const SWEEP_FLASH_TIME := 0.18
const CELLS := [
	Vector2(-44, -44), Vector2(0, -44), Vector2(44, -44),
	Vector2(-44, 0), Vector2.ZERO, Vector2(44, 0),
	Vector2(-44, 44), Vector2(0, 44), Vector2(44, 44),
]
const ALL_CELLS: Array[int] = [0, 1, 2, 3, 4, 5, 6, 7, 8]
const GREEN_CORNERS: Array[int] = [0, 2, 6, 8]
const RED_SIDES: Array[int] = [1, 3, 5, 7]

var _seeds_left := 0
var _sweep_aim := Vector2.RIGHT
var _sweep_flash_left := 0.0
var _laser_cell := 1
var _laser_field: ShooterRogueVineField
var _laser_casts_left := 0


func _ready() -> void:
	super._ready()
	target.collision_mask |= ShooterArena.PLAYER_BARRIER
	var base := get_child(0) as CollisionShape2D
	var circle := base.shape as CircleShape2D
	circle.radius = CELL_RADIUS
	for index in CELLS.size():
		var collider := base if index == 0 else CollisionShape2D.new()
		collider.position = CELLS[index]
		if index > 0:
			collider.shape = circle
			add_child(collider)


func _closest_cell(point: Vector2, candidates: Array[int] = ALL_CELLS) -> int:
	var closest := candidates[0]
	var distance := INF
	for index in candidates:
		var candidate := point.distance_squared_to(CELLS[index])
		if candidate < distance:
			closest = index
			distance = candidate
	return closest


func _physics_process(delta: float) -> void:
	if target.health <= 0.0:
		return
	rotation = wrapf(rotation + _rotation_step(delta), -PI, PI)
	_sweep_flash_left = maxf(0.0, _sweep_flash_left - delta)
	super._physics_process(delta)
	if state == State.LASER_FIRE and not is_instance_valid(_laser_field):
		_laser_casts_left -= 1
		if _laser_casts_left > 0:
			_second_wave = true
			if phase == 2:
				warning_hue = GREEN if warning_hue == RED else RED
			_warn(_seconds("double_cast_interval"))
			_prepare_laser()
		else:
			_rest_after_move(_seconds("recovery"))


func _rotation_step(seconds: float) -> float:
	return deg_to_rad(_seconds("rotation_speed")) * seconds


func defense_hue_at(point: Vector2) -> ShooterColor.Hue:
	if not point.is_finite():
		return GREEN
	return GREEN if _closest_cell(to_local(point)) % 2 == 0 else RED


func melee_hit_position(origin: Vector2, aim := Vector2.ZERO, reach := 0.0) -> Vector2:
	var local_origin := to_local(origin)
	if not aim.is_zero_approx():
		var local_end := to_local(origin + aim * reach)
		var nearest := INF
		for cell: Vector2 in CELLS:
			var hit := Geometry2D.segment_intersects_circle(local_origin, local_end, cell, CELL_RADIUS)
			if hit >= 0.0:
				nearest = minf(nearest, hit)
		if is_finite(nearest):
			return to_global(local_origin.lerp(local_end, nearest))
	var center: Vector2 = CELLS[_closest_cell(local_origin)]
	return to_global(center + center.direction_to(local_origin) * CELL_RADIUS)


func boss_projectile_speed() -> float:
	return _seconds("seed_speed")


func _choose_move() -> void:
	var allowed: Array[Move] = [Move.VINES, Move.SEEDS, Move.LASER]
	if global_position.distance_squared_to(target.global_position) <= pow(_seconds("sweep_range"), 2):
		allowed.append(Move.SWEEP)
	_select_move(allowed)


func _base_move_cooldown(move: Move) -> float:
	match move:
		Move.SWEEP:
			return _seconds("sweep_cooldown")
		Move.LASER:
			return _seconds("laser_cooldown")
	return super._base_move_cooldown(move)


func force_move(move: Move) -> void:
	active_move = move
	_second_wave = false
	warning_hue = GREEN
	match move:
		Move.VINES:
			_choose_wave_hue()
			_warn(_seconds("vine_warning"))
			_prepare_vines()
		Move.SEEDS:
			_choose_wave_hue()
			_seeds_left = int(settings["seed_waves"])
			_warn(_seconds("seed_warning"))
		Move.SWEEP:
			_sweep_aim = _target_direction(global_position)
			_warn(_seconds("sweep_warning"))
		Move.LASER:
			_laser_casts_left = mini(phase + int(settings.get("endless_laser_bonus", 0)), 3)
			_choose_wave_hue()
			_warn(_seconds("laser_warning"))
			_prepare_laser()


func _choose_wave_hue() -> void:
	if phase == 2 and _rng.randi_range(0, 1) == 0:
		warning_hue = RED


func _warn(delay: float) -> void:
	state = State.WARNING
	time_left = delay
	_warning_duration = delay
	queue_redraw()


func _release_move() -> void:
	match active_move:
		Move.VINES:
			if _start_second_color():
				_prepare_vines()
				return
		Move.SEEDS:
			_shoot_seeds()
			_seeds_left -= 1
			if _seeds_left > 0:
				_warn(_seconds("seed_interval"))
				return
			if _start_second_color():
				_seeds_left = int(settings["seed_waves"])
				return
		Move.SWEEP:
			_release_sweep()
			_rest_after_move(0.0)
			return
		Move.LASER:
			state = State.LASER_FIRE
			return
	_rest_after_move(_seconds("recovery"))


func _start_second_color() -> bool:
	if phase != 2 or _second_wave:
		return false
	_second_wave = true
	warning_hue = GREEN if warning_hue == RED else RED
	_warn(_seconds("double_cast_interval"))
	return true


func _prepare_vines() -> void:
	var radius := _seconds("vine_width") * 0.5
	var inner := RogueArena.ROOM.grow(-radius - ShooterFighter.BODY_RADIUS)
	for index in range(2):
		var axis := Vector2.from_angle(_rng.randf_range(0.0, PI))
		var point := Vector2(_rng.randf_range(inner.position.x, inner.end.x),
			_rng.randf_range(inner.position.y, inner.end.y))
		var field := _line_field(RogueArena.ray_to_room_edge(point, -axis), RogueArena.ray_to_room_edge(point, axis), radius,
			_seconds("vine_damage"), _seconds("vine_time"))
		field.blocks_player = true
		field.max_health = _seconds("vine_health")
		field.damage_interval = _seconds("vine_interval")
		attack_root.add_child(field)


func _target_direction(origin: Vector2) -> Vector2:
	var direction := origin.direction_to(target.global_position)
	return facing if direction.is_zero_approx() else direction


func _shoot_seeds() -> void:
	var origin := global_position
	var aim := _target_direction(origin)
	var count := int(settings["seed_count"])
	var half_spread := deg_to_rad(_seconds("seed_spread")) * 0.5
	for index in range(count):
		var angle := 0.0 if count == 1 else lerpf(-half_spread, half_spread, float(index) / (count - 1))
		var heading := aim.rotated(angle)
		projectile_requested.emit(origin + heading * 69.0, heading, false, _seconds("seed_damage"), warning_hue)


func _release_sweep() -> void:
	_sweep_flash_left = SWEEP_FLASH_TIME
	var offset := target.global_position - global_position
	var radius := _seconds("sweep_range") + ShooterFighter.BODY_RADIUS
	if offset.length_squared() > radius * radius or absf(_sweep_aim.angle_to(offset)) > _sweep_half_angle():
		return
	var direction := _sweep_aim if offset.is_zero_approx() else offset.normalized()
	target.receive_attack(_seconds("sweep_damage"), GREEN, direction)
	target.colored_knockback(direction * _seconds("sweep_push"), 0.0, GREEN)


func _sweep_half_angle() -> float:
	return deg_to_rad(_seconds("sweep_angle")) * 0.5


func _prepare_laser() -> void:
	var candidates := GREEN_CORNERS if warning_hue == GREEN else RED_SIDES
	_laser_cell = _closest_cell(to_local(target.global_position), candidates)
	var cell: Vector2 = CELLS[_laser_cell]
	# Freeze the warning in world space, starting where the rotating cell will fire.
	var origin := to_global(cell.rotated(_rotation_step(time_left)))
	var aim := _target_direction(origin)
	var field := _line_field(origin, RogueArena.ray_to_room_edge(origin, aim), _seconds("laser_width") * 0.5,
		_seconds("laser_damage"), _seconds("laser_time"))
	field.damage_interval = INF
	_laser_field = field
	field.activated.connect(laser_fired.emit)
	attack_root.add_child(field)
	laser_warned.emit()


func _line_field(from: Vector2, to: Vector2, radius: float, damage: float, duration: float) -> ShooterRogueVineField:
	var field := ShooterRogueVineField.new()
	field.target = target
	field.hue = warning_hue
	field.start = attack_root.to_local(from)
	field.end = attack_root.to_local(to)
	field.radius = radius
	field.damage = damage
	field.warning_left = time_left
	field.active_left = duration
	return field


func _draw() -> void:
	_draw_transition_backlight(218.0, ShooterColor.PALETTE[GREEN])
	var warning_sweep := state == State.WARNING and active_move == Move.SWEEP
	if warning_sweep or _sweep_flash_left > 0.0:
		var angle := _sweep_aim.angle() - global_rotation
		var half_angle := _sweep_half_angle()
		var radius := _seconds("sweep_range")
		var sector := PackedVector2Array([Vector2.ZERO])
		for step in range(25):
			sector.append(Vector2.from_angle(angle + lerpf(-half_angle, half_angle, step / 24.0)) * radius)
		var tint := ShooterColor.PALETTE[GREEN]
		var strength := _sweep_flash_left / SWEEP_FLASH_TIME
		draw_colored_polygon(sector, Color(tint, 0.24 if warning_sweep else 0.38 * strength))
		draw_arc(Vector2.ZERO, radius, angle - half_angle, angle + half_angle, 24,
			Color(tint, 1.0 if warning_sweep else strength * 0.5), 2.0, true)
		if not warning_sweep:
			ShooterVfx.slash(self, Vector2.ZERO, angle, radius, half_angle, true, Color(tint, strength))
	var laser_active := active_move == Move.LASER and (state == State.WARNING or state == State.LASER_FIRE)
	for index in CELLS.size():
		var cell: Vector2 = CELLS[index]
		var tint := ShooterColor.PALETTE[GREEN if index % 2 == 0 else RED]
		var frame_index := body_frame(ShooterEnemyBodyFrames.BOSS_FRAMES, index * 5)
		var frame := ShooterEnemyBodyFrames.get_frame(ShooterEnemyBodyFrames.Shape.VINE_CELL, frame_index)
		var bright := hit_flash > 0.0 or (laser_active and index == _laser_cell)
		draw_set_transform(cell)
		draw_mesh(frame.fill, null, Transform2D.IDENTITY, tint.lightened(0.08))
		draw_polyline(frame.outline, Color.WHITE if bright else tint.darkened(0.65), 2.0, true)
	draw_set_transform(Vector2.ZERO)
	_draw_transition_marker(75.0)
	if state == State.WARNING:
		draw_set_transform(Vector2.ZERO, -global_rotation)
		var bar := Rect2(-33, -78, 66, 5)
		draw_rect(bar.grow(1.5), Color("#0b1116"))
		bar.size.x *= time_left / _warning_duration
		draw_rect(bar, ShooterColor.PALETTE[warning_hue])
