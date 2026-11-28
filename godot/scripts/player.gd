class_name ShooterPlayer
extends ShooterFighter

signal pigment_changed(hue: ShooterColor.Hue, amount: float)
signal weapon_context_changed
signal weapon_projectile_requested(
	origin: Vector2, direction: Vector2, damage: float, hue: ShooterColor.Hue, speed: float, reach: float
)

const DEFAULT_WEAPON: ShooterWeapon = preload("res://resources/weapons/knife.tres")
const SWING_TIME := 0.15
const MELEE_HALF_ANGLE := PI * 0.30
const GUARD_BREAK_RING_TIME := 0.55
const COLOR_FLASH_TIME := 0.30
const BODY_GLOW_FRAMES: Array[int] = [0, 1, 2, 3, 2, 1]
const BODY_GLOW_FRAME_TIME := 0.10
const BODY_GLOW_CYCLE := BODY_GLOW_FRAME_TIME * 6.0
const WEAKNESS_TINT := Color("#d9befa")
const TRAIL_SPACING := 7.0
const BODY_PUSH_SCALE := 2.5
const ABSORB_FLASH_TIME := 0.3

@export_range(1, 1000, 1) var shot_damage := 22
@export_range(0.05, 5.0, 0.01) var shot_interval := 0.22
@export_range(1, 1000, 1) var melee_damage := 40
@export_range(0.05, 5.0, 0.01) var melee_interval := 0.48
@export_range(32.0, 160.0) var melee_range := 76.0

var tuning := ShooterTuning.new()
var arena: ShooterArena
var player_state := ShooterPlayerState.new()
var weapon: ShooterWeapon:
	get: return player_state.weapon
	set(value): player_state.weapon = value
var nearby_weapon: ShooterWeaponPickup
var _shot_cooldown := 0.0
var _attack_cooldown := 0.0
var _weapon_windup := 0.0
var _winding_weapon: ShooterWeapon
var _automatic_fire_time := 0.0
var _swing_left := 0.0
var _swing_direction := Vector2.RIGHT
var _swing_color := ShooterColor.Hue.WHITE
var _swing_origin: Vector2
var _swing_reach := 0.0
var _swing_half_angle := 0.0
var _swing_heavy := false
var _aim_position: Vector2
var external_pointer := false
var color_wheel_parent: Node
var _board_shoot := false
var _wait_for_shoot_release := false
var _wait_for_melee_release := false
var _last_switch_interval: float
var _body_glow_time := BODY_GLOW_FRAME_TIME * 2.0
var _color_flash_left := 0.0
var _color_flash_hue := ShooterColor.Hue.WHITE
var _knockback_velocity := Vector2.ZERO
var _break_ring_left := 0.0
var _break_origin := Vector2.ZERO
var _break_color := ShooterColor.Hue.WHITE
var _push_velocity := Vector2.ZERO
## 拖尾点：全局坐标、出现后的秒数、当时的颜色。被击退、攻击位移时同样留下。
var _trail_points := PackedVector2Array()
var _trail_ages := PackedFloat32Array()
var _trail_hues: Array[ShooterColor.Hue] = []
var _trail_anchor := Vector2.INF
var _absorb_left := 0.0
var _absorb_hue := ShooterColor.Hue.WHITE
## Shift 输入（按真实时间计，不受子弹时间影响）：按下时刻、上一次单击的时刻、轮盘。
var _shift_down_at := -1.0
var _last_tap_at := -100.0
var _wheel: ShooterColorWheel


func _init() -> void:
	_fighter_state = player_state
	weapon = DEFAULT_WEAPON


func _ready() -> void:
	super._ready()
	_aim_position = get_global_mouse_position()


func _input(event: InputEvent) -> void:
	if not external_pointer and event is InputEventMouseMotion:
		_aim_position = get_canvas_transform().affine_inverse() * event.position


func set_board_pointer(position: Vector2, inside: bool, event: InputEventMouse) -> void:
	if inside:
		_aim_position = position
	else:
		_board_shoot = false
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_board_shoot = inside and event.pressed and not event.canceled


func _process(_delta: float) -> void:
	if pigment_experiment and experiment_settings != null and is_instance_valid(color_wheel_parent):
		_update_shift_input()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_PAUSED, NOTIFICATION_DISABLED, NOTIFICATION_EXIT_TREE]:
		_close_wheel(false)
		_shift_down_at = -1.0


## 单击 Shift：红 → 绿 → 蓝 循环（只在有颜料的颜色里切）；双击：切回白色；
## 长按：呼出轮盘并进入子弹时间，松开时切到指向的颜色。
func _update_shift_input() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var locked := health <= 0.0 or player_state.splash_left > 0.0 or player_state.stagger_left > 0.0 or player_state.push_left > 0.0
	if Input.is_action_just_pressed("shift_color"):
		_shift_down_at = now
	if _shift_down_at < 0.0:
		return
	if Input.is_action_pressed("shift_color"):
		if not locked and not wheel_open() and now - _shift_down_at >= experiment_settings.shift_hold_time:
			_open_wheel()
		return
	_shift_down_at = -1.0
	if wheel_open():
		var picked := _close_wheel(true)
		if picked >= 0 and not locked:
			_switch_to(picked as ShooterColor.Hue, true)
		return
	if locked:
		return
	if now - _last_tap_at <= experiment_settings.shift_double_time:
		_last_tap_at = -100.0
		_switch_to(ShooterColor.Hue.WHITE, true)
		return
	_last_tap_at = now
	_cycle_pigment_color()


func wheel_open() -> bool:
	return _wheel != null and _wheel.visible


func _open_wheel() -> void:
	if _wheel == null:
		_wheel = ShooterColorWheel.new()
		_wheel.player = self
		if is_instance_valid(color_wheel_parent):
			color_wheel_parent.add_child(_wheel)
			tree_exiting.connect(_wheel.queue_free, CONNECT_ONE_SHOT)
		else:
			add_child(_wheel)
	_wheel.open()
	Engine.time_scale = experiment_settings.wheel_time_scale


func _close_wheel(keep_choice: bool) -> int:
	if not wheel_open():
		return -1
	Engine.time_scale = 1.0
	var picked := _wheel.close()
	return picked if keep_choice else -1


func _cycle_pigment_color() -> void:
	if not is_zero_approx(player_state.switch_cooldown):
		return
	var colors := ShooterColor.PIGMENTS
	var current := colors.find(combat_color)
	for offset in range(1, colors.size() + 1):
		var hue := colors[(current + offset) % colors.size()]
		if hue != combat_color and pigment_amount(hue) > 0.0:
			_switch_to(hue, false)
			return


## 切到指定颜色。force 时无视换色冷却（双击切白、轮盘选择）；切完都会重新开始冷却。
func _switch_to(hue: ShooterColor.Hue, force: bool) -> void:
	if hue == combat_color or player_state.splash_left > 0.0:
		return
	if not force and not is_zero_approx(player_state.switch_cooldown):
		return
	if hue == ShooterColor.Hue.BLACK or (hue in ShooterColor.PIGMENTS and pigment_amount(hue) <= 0.0):
		return
	combat_color = hue
	_color_flash_hue = hue
	_color_flash_left = COLOR_FLASH_TIME
	_last_switch_interval = experiment_settings.switch_interval
	player_state.switch_cooldown = _last_switch_interval


## 按造成的伤害扣颜料（pigment_per_damage 大于 0 时）。白色不扣。
func charge_pigment(hue: ShooterColor.Hue, dealt: float) -> void:
	if not pigment_experiment or experiment_settings == null or hue not in ShooterColor.PIGMENTS:
		return
	var rate := experiment_settings.pigment_per_damage
	if rate <= 0.0 or dealt <= 0.0:
		return
	_set_pigment(hue, pigment_amount(hue) - dealt * rate)


func resume_input() -> void:
	if not external_pointer:
		_aim_position = get_global_mouse_position()
	_board_shoot = false
	_wait_for_shoot_release = Input.is_action_pressed("shoot")
	_wait_for_melee_release = Input.is_action_pressed("melee")


func _physics_process(delta: float) -> void:
	_body_glow_time = fposmod(_body_glow_time + delta, BODY_GLOW_CYCLE)
	_update_trail(delta)
	_absorb_left = maxf(0.0, _absorb_left - delta)
	_shot_cooldown = maxf(0.0, _shot_cooldown - delta)
	_attack_cooldown = maxf(0.0, _attack_cooldown - delta)
	_swing_left = maxf(0.0, _swing_left - delta)
	if pigment_experiment:
		player_state.weakness_left = maxf(0.0, player_state.weakness_left - delta)
		if is_zero_approx(player_state.weakness_left):
			player_state.weakness_left = 0.0
		_break_ring_left = maxf(0.0, _break_ring_left - delta)
		_color_flash_left = maxf(0.0, _color_flash_left - delta)
		player_state.switch_cooldown = maxf(0.0, player_state.switch_cooldown - delta)
		if player_state.splash_left > 0.0:
			player_state.splash_left = maxf(0.0, player_state.splash_left - delta)
			if player_state.splash_left == 0.0 and combat_color in ShooterColor.PIGMENTS and pigment_amount(combat_color) <= 0.0:
				combat_color = ShooterColor.Hue.WHITE
		if player_state.stagger_left > 0.0:
			_update_stagger(delta)
			tick_feedback(delta)
			return
		if player_state.push_left > 0.0:
			_update_push(delta)
			tick_feedback(delta)
			return
	var shoot_held := Input.is_action_pressed("shoot")
	var shooting := shoot_held and (not external_pointer or _board_shoot) and not wheel_open()
	_wait_for_shoot_release = _wait_for_shoot_release and shoot_held
	_wait_for_melee_release = _wait_for_melee_release and Input.is_action_pressed("melee")
	var speed := movement_speed_limit(shooting and not _wait_for_shoot_release)
	var wanted := Input.get_vector("move_left", "move_right", "move_up", "move_down") * speed
	velocity = _inertial_velocity(wanted, delta)
	if not wanted.is_zero_approx() and wanted.dot(velocity) > 0.0:
		_push_blocking_enemy(wanted * delta)
	move_and_slide()
	if not pigment_experiment and arena != null:
		combat_color = arena.color_at(global_position, combat_color)
	var aim := global_position.direction_to(_aim_position)
	if not aim.is_zero_approx():
		facing = aim
	if pigment_experiment:
		if not is_instance_valid(color_wheel_parent) and player_state.splash_left == 0.0 and Input.is_action_just_pressed("shift_color"):
			_cycle_pigment_color()
		_update_weapon_pickup()
		_update_weapon_attack(delta, shooting and not _wait_for_shoot_release)
	elif not _wait_for_melee_release and Input.is_action_just_pressed("melee") and _attack_cooldown == 0.0:
		_attack_cooldown = melee_interval
		var damage := ShooterTuning.scaled_stat(melee_damage, tuning.player_melee_damage)
		_swing(damage, combat_color, melee_range, MELEE_HALF_ANGLE)
	elif shooting and not _wait_for_shoot_release and _shot_cooldown == 0.0:
		_shot_cooldown = shot_interval
		var damage := ShooterTuning.scaled_stat(shot_damage, tuning.player_shot_damage)
		projectile_requested.emit(global_position, facing, true, damage, combat_color)
	tick_feedback(delta)


## 在实际移动前给挡路的小怪让出空间，墙体和 Boss 仍由正常碰撞处理。
func _push_blocking_enemy(motion: Vector2) -> void:
	var hit := move_and_collide(motion, true)
	if hit == null:
		return
	var enemy := hit.get_collider() as ShooterEnemy
	if enemy != null and motion.dot(hit.get_normal()) < 0.0:
		enemy.yield_to_player(hit.get_remainder() * BODY_PUSH_SCALE)


## 惯性：速度按起步加速度 / 停下减速度向目标速度靠拢。转向时按起步加速度算。
func _inertial_velocity(wanted: Vector2, delta: float) -> Vector2:
	if not pigment_experiment or experiment_settings == null:
		return wanted
	var rate := experiment_settings.player_acceleration
	if wanted.is_zero_approx():
		rate = experiment_settings.player_deceleration
	if rate <= 0.0:
		return wanted
	return velocity.move_toward(wanted, rate * delta)


func _update_trail(delta: float) -> void:
	var lifetime: float = experiment_settings.player_trail_time if experiment_settings != null else 0.0
	for index in range(_trail_ages.size() - 1, -1, -1):
		_trail_ages[index] += delta
		if _trail_ages[index] >= lifetime:
			_trail_points.remove_at(index)
			_trail_ages.remove_at(index)
			_trail_hues.remove_at(index)
	if lifetime <= 0.0 or health <= 0.0:
		_trail_anchor = Vector2.INF
		return
	if not _trail_anchor.is_finite():
		_trail_anchor = global_position
		return
	var distance := _trail_anchor.distance_to(global_position)
	if distance < TRAIL_SPACING:
		return
	var steps := mini(6, floori(distance / TRAIL_SPACING))
	for step in range(1, steps + 1):
		_trail_points.append(_trail_anchor.lerp(global_position, float(step) / steps))
		_trail_ages.append(0.0)
		_trail_hues.append(combat_color)
	_trail_anchor = global_position


func _draw_trail() -> void:
	if experiment_settings == null or experiment_settings.player_trail_time <= 0.0:
		return
	var lifetime := experiment_settings.player_trail_time
	for index in range(_trail_points.size()):
		var remaining := clampf(1.0 - _trail_ages[index] / lifetime, 0.0, 1.0)
		if remaining <= 0.0:
			continue
		var tint := ShooterColor.PALETTE[_trail_hues[index]]
		draw_circle(to_local(_trail_points[index]), BODY_RADIUS * (0.3 + 0.6 * remaining),
			Color(tint, 0.32 * remaining), true, -1.0, true)


func _update_weapon_pickup() -> void:
	var nearest: ShooterWeaponPickup
	var nearest_distance := ShooterWeaponPickup.PICKUP_RADIUS * ShooterWeaponPickup.PICKUP_RADIUS
	for node in get_tree().get_nodes_in_group(&"shooter_weapon_pickups"):
		var pickup := node as ShooterWeaponPickup
		var distance := global_position.distance_squared_to(pickup.global_position)
		if distance <= nearest_distance and pickup.weapon != null and has_clear_shot(pickup.global_position):
			nearest = pickup
			nearest_distance = distance
	var changed := nearest != nearby_weapon
	nearby_weapon = nearest
	if nearby_weapon != null and _weapon_windup == 0.0 and Input.is_action_just_pressed("swap_weapon"):
		var previous := weapon
		weapon = nearby_weapon.weapon
		nearby_weapon.weapon = previous
		_automatic_fire_time = 0.0
		changed = true
	if changed:
		weapon_context_changed.emit()


func _update_weapon_attack(delta: float, shooting: bool) -> void:
	var automatic := weapon.kind == ShooterWeapon.Kind.AUTOMATIC
	if not automatic or not shooting:
		_automatic_fire_time = 0.0
	if _weapon_windup > 0.0:
		_weapon_windup = maxf(0.0, _weapon_windup - delta)
		if _weapon_windup == 0.0:
			_fire_weapon(_winding_weapon)
		return
	if shooting and (automatic or Input.is_action_just_pressed("shoot")) and is_zero_approx(_attack_cooldown):
		_winding_weapon = configured_weapon()
		_attack_cooldown = player_state.attack_interval(_winding_weapon)
		_weapon_windup = player_state.attack_windup(_winding_weapon)
		if _weapon_windup == 0.0:
			_fire_weapon(_winding_weapon)
	if automatic and shooting:
		_automatic_fire_time += delta


func _fire_weapon(attack_weapon: ShooterWeapon = null) -> void:
	if attack_weapon == null:
		attack_weapon = configured_weapon()
	var damage := weapon_output(attack_weapon)
	var attack_color := combat_color
	if (attack_color in ShooterColor.PIGMENTS and experiment_settings.pigment_per_damage <= 0.0
			and attack_weapon.kind != ShooterWeapon.Kind.RAINBOW):
		_set_pigment(attack_color, pigment_amount(attack_color) - attack_weapon.pigment_cost)
	if attack_weapon.projectile_count == 0:
		_swing(damage, attack_color, attack_weapon.reach,
			deg_to_rad(attack_weapon.sweep_degrees) * 0.5, attack_weapon)
	else:
		var half_spread := deg_to_rad(attack_weapon.spread_degrees) * 0.5
		var automatic := attack_weapon.kind == ShooterWeapon.Kind.AUTOMATIC
		if automatic:
			half_spread *= clampf(_automatic_fire_time / attack_weapon.spread_ramp_time, 0.0, 1.0)
		for index in range(attack_weapon.projectile_count):
			var angle := 0.0
			if automatic or attack_weapon.projectile_count == 1:
				angle = randf_range(-half_spread, half_spread) if half_spread > 0.0 else 0.0
			elif attack_weapon.projectile_count > 1:
				angle = lerpf(-half_spread, half_spread, float(index) / (attack_weapon.projectile_count - 1))
			weapon_projectile_requested.emit(global_position, facing.rotated(angle), damage, attack_color,
				attack_weapon.projectile_speed, attack_weapon.reach)
	if attack_weapon.player_displacement != 0.0:
		move_and_collide(facing * attack_weapon.player_displacement)


func configured_weapon() -> ShooterWeapon:
	return player_state.configured_weapon()


func movement_speed_limit(attacking: bool) -> float:
	return player_state.movement_speed(pigment_experiment and attacking)


func weapon_output(attack_weapon: ShooterWeapon) -> float:
	return player_state.weapon_output(attack_weapon)


func timed_combat_statuses() -> Dictionary[String, float]:
	return player_state.timed_combat_statuses()


func _swing(
	damage: float, hue: ShooterColor.Hue, reach: float, half_angle: float, melee_weapon: ShooterWeapon = null
) -> void:
	_swing_left = SWING_TIME
	_swing_direction = facing
	_swing_color = hue
	_swing_origin = global_position
	_swing_reach = reach
	_swing_half_angle = half_angle
	_swing_heavy = melee_weapon != null and melee_weapon.kind == ShooterWeapon.Kind.SWORD
	var dealt := 0.0
	for node in get_tree().get_nodes_in_group(&"shooter_enemies"):
		var enemy := node as ShooterFighter
		var hit := enemy.melee_hit_position(global_position, facing, reach)
		if _in_swing(hit, reach, half_angle):
			dealt += enemy.receive_attack(damage, hue, Vector2.ZERO, hit)
			if melee_weapon != null and (melee_weapon.knockback > 0.0 or melee_weapon.hit_stun > 0.0):
				var direction := global_position.direction_to(enemy.global_position)
				enemy.colored_knockback(direction * melee_weapon.knockback, melee_weapon.hit_stun, hue)
			if melee_weapon != null and melee_weapon.hit_slow > 0.0 and enemy.has_method("apply_slow"):
				enemy.call("apply_slow", melee_weapon.hit_slow, melee_weapon.slow_time)
	if melee_weapon != null and melee_weapon.kind == ShooterWeapon.Kind.KNIFE:
		for node in get_tree().get_nodes_in_group(&"shooter_projectiles"):
			var projectile := node as ShooterProjectile
			if not projectile.from_player and _in_swing(projectile.global_position, reach, half_angle):
				projectile.set_physics_process(false)
				projectile.queue_free()
	if melee_weapon != null:
		charge_pigment(hue, dealt)


func _in_swing(at: Vector2, reach: float, half_angle: float) -> bool:
	var offset := at - global_position
	return (offset.length_squared() <= reach * reach and absf(facing.angle_to(offset)) <= half_angle
		and has_clear_shot(at))


func pigment_amount(hue: ShooterColor.Hue) -> float:
	if hue not in ShooterColor.PIGMENTS:
		return 0.0
	return player_state.pigments[hue - ShooterColor.Hue.RED]


func pigment_limit(hue: ShooterColor.Hue) -> float:
	return player_state.pigment_limit(hue)


func apply_experiment_settings(settings: ShooterExperimentSettings, opening: bool) -> void:
	experiment_settings = settings
	move_speed = settings.player_speed
	health *= float(settings.player_health) / max_health
	max_health = settings.player_health
	health_changed.emit(health, max_health)
	for hue: ShooterColor.Hue in ShooterColor.PIGMENTS:
		var amount := settings.initial_pigments[hue - ShooterColor.Hue.RED] if opening else pigment_amount(hue)
		_set_pigment(hue, amount)
	queue_redraw()


func restore_pigment(hue: ShooterColor.Hue, amount: float) -> bool:
	if not pigment_experiment or hue not in ShooterColor.PIGMENTS or health <= 0.0:
		return false
	var current := pigment_amount(hue)
	if current >= pigment_limit(hue) or amount <= 0.0:
		return false
	_set_pigment(hue, current + amount)
	return true


func refill_pigments() -> void:
	for hue: ShooterColor.Hue in ShooterColor.PIGMENTS:
		restore_pigment(hue, pigment_limit(hue))


func resolve_attack_damage(base_damage: float, attack_color: ShooterColor.Hue, impact_direction: Vector2) -> float:
	var damage := super.resolve_attack_damage(base_damage, attack_color, impact_direction)
	var was_weak := player_state.weakness_left > 0.0
	if pigment_experiment and attack_color == combat_color and attack_color in ShooterColor.PIGMENTS:
		var current := pigment_amount(attack_color)
		var absorbed := minf(current, maxf(0.0, base_damage - damage))
		_set_pigment(attack_color, current - absorbed)
		damage = maxf(base_damage, damage) - absorbed
		if absorbed > 0.0 and absorbed >= current:
			_break_guard(attack_color, impact_direction)
	return damage * experiment_settings.weakness_taken if was_weak else damage


func _break_guard(hue: ShooterColor.Hue, impact_direction: Vector2) -> void:
	player_state.weakness_left = experiment_settings.weakness_duration
	player_state.stagger_left = experiment_settings.stagger_duration
	var direction := -facing if impact_direction.is_zero_approx() else impact_direction.normalized()
	_break_origin = global_position
	var knockback := direction * experiment_settings.guard_break_distance
	if player_state.stagger_left > 0.0:
		_knockback_velocity = knockback / player_state.stagger_left
	else:
		_knockback_velocity = Vector2.ZERO
		move_and_collide(knockback)
	_weapon_windup = 0.0
	_automatic_fire_time = 0.0
	_break_color = hue
	_break_ring_left = GUARD_BREAK_RING_TIME


func _update_stagger(delta: float) -> void:
	var step := minf(delta, player_state.stagger_left)
	player_state.stagger_left = maxf(0.0, player_state.stagger_left - delta)
	if is_zero_approx(player_state.stagger_left):
		player_state.stagger_left = 0.0
	velocity = Vector2.ZERO
	if not _knockback_velocity.is_zero_approx() and move_and_collide(_knockback_velocity * step):
		_knockback_velocity = Vector2.ZERO


## 被敌人冲刺或带击退的攻击打中：在 knockback_time 内被推开，期间不能移动和攻击。
## 破韧硬直里已经有破韧击退，不再叠加。
func apply_knockback(offset: Vector2, _stun := 0.0, _volley := 0, _stack := 1) -> void:
	if health <= 0.0 or player_state.stagger_left > 0.0 or offset.length() <= 0.5:
		return
	if offset.length() < _push_velocity.length() * player_state.push_left:
		return
	var duration := knockback_time()
	if duration <= 0.0:
		move_and_collide(offset)
		return
	_push_velocity = offset / duration
	player_state.push_left = duration


func _update_push(delta: float) -> void:
	velocity = Vector2.ZERO
	var step := minf(delta, player_state.push_left)
	player_state.push_left = maxf(0.0, player_state.push_left - delta)
	if move_and_collide(_push_velocity * step) != null:
		player_state.push_left = 0.0


## 吸收掉落物时在身上闪一圈该颜色的光环。
func absorb_flash(hue: ShooterColor.Hue) -> void:
	_absorb_left = ABSORB_FLASH_TIME
	_absorb_hue = hue
	queue_redraw()


func _set_pigment(hue: ShooterColor.Hue, amount: float) -> void:
	var remaining := clampf(amount, 0.0, pigment_limit(hue))
	player_state.pigments[hue - ShooterColor.Hue.RED] = remaining
	pigment_changed.emit(hue, remaining)
	if remaining == 0.0 and combat_color == hue:
		combat_color = ShooterColor.Hue.WHITE


## 溅色：被溅色精英砍中后变成它的颜色，期间不能换色。
func apply_splash(hue: ShooterColor.Hue, duration: float) -> void:
	if not pigment_experiment or hue not in ShooterColor.PIGMENTS or health <= 0.0:
		return
	player_state.splash_left = duration
	combat_color = hue


func splash_time_left() -> float:
	return player_state.splash_left


func receive_splash_attack(damage: float, hue: ShooterColor.Hue, direction: Vector2, duration: float,
		splash_override := ShooterColor.Hue.WHITE) -> void:
	receive_attack(damage, hue, direction)
	if duration > 0.0:
		apply_splash(hue if splash_override == ShooterColor.Hue.WHITE else splash_override, duration)


func _draw() -> void:
	_draw_trail()
	if _break_ring_left > 0.0:
		var remaining := _break_ring_left / GUARD_BREAK_RING_TIME
		var radius := lerpf(92.0, BODY_RADIUS + 5.0, remaining)
		var origin := to_local(_break_origin)
		var shade := ShooterColor.PALETTE[_break_color]
		draw_circle(origin, radius, Color(shade, remaining * 0.72), false, 1.7, true)
		ShooterVfx.ring(self, origin, radius, Color(shade.lightened(0.15), remaining))
		ShooterVfx.ring(self, origin, radius * 0.82, Color(shade.lightened(0.35), remaining * 0.48))
	if _color_flash_left > 0.0:
		var fade := _color_flash_left / COLOR_FLASH_TIME
		ShooterVfx.ring(self, Vector2.ZERO, lerpf(58.0, BODY_RADIUS + 12.0, fade),
			Color(ShooterColor.PALETTE[_color_flash_hue], fade * 0.82))
	if pigment_experiment and not is_zero_approx(player_state.switch_cooldown):
		var radius := BODY_RADIUS + 17.0
		var start_angle := -PI / 2.0
		var remaining := player_state.switch_cooldown / _last_switch_interval
		draw_arc(Vector2.ZERO, radius, start_angle, start_angle + TAU, 32,
			Color("#456270"), 3.0, true)
		draw_arc(Vector2.ZERO, radius, start_angle, start_angle + TAU * remaining, 32,
			Color("#ffe299"), 3.0, true)
	if _swing_left > 0.0:
		var swing_tint := ShooterColor.PALETTE[_swing_color]
		var angle := _swing_direction.angle()
		var origin := to_local(_swing_origin) if pigment_experiment else Vector2.ZERO
		var arc := PackedVector2Array([origin])
		for step in range(25):
			var arc_angle := angle + lerpf(-_swing_half_angle, _swing_half_angle, step / 24.0)
			arc.append(origin + Vector2.from_angle(arc_angle) * _swing_reach)
		var fade := _swing_left / SWING_TIME
		draw_colored_polygon(arc, Color(swing_tint, 0.09 * fade))
		draw_arc(origin, _swing_reach, angle - _swing_half_angle, angle + _swing_half_angle,
			24, Color(swing_tint, 0.37 * fade), 1.2, true)
		ShooterVfx.slash(self, origin, angle, _swing_reach, _swing_half_angle, _swing_heavy,
			Color(swing_tint, fade))
	var tint := ShooterColor.PALETTE[combat_color]
	if _weapon_windup > 0.0:
		var half_angle := deg_to_rad(_winding_weapon.sweep_degrees) * 0.5
		if half_angle > 0.0:
			draw_arc(Vector2.ZERO, _winding_weapon.reach, facing.angle() - half_angle,
				facing.angle() + half_angle, 24, Color(tint, 0.45), 2.0, true)
	var color := Color("#ffcc8e") if hit_flash > 0.0 else tint
	var glow_frame := BODY_GLOW_FRAMES[mini(floori(_body_glow_time / BODY_GLOW_FRAME_TIME), BODY_GLOW_FRAMES.size() - 1)]
	ShooterVfx.sheet_frame(self, ShooterVfx.PLAYER_GLOW, Vector2i(4, 1), glow_frame,
		Vector2.ZERO, Vector2(48.0, 48.0), color)
	draw_circle(Vector2.ZERO, BODY_RADIUS, tint.lightened(0.4), false, 2.0, true)
	draw_line(facing * 8.0, facing * 23.0, tint, 4.0, true)
	if pigment_experiment:
		_draw_pigment_ring()
	if _absorb_left > 0.0:
		var progress := 1.0 - _absorb_left / ABSORB_FLASH_TIME
		draw_circle(Vector2.ZERO, BODY_RADIUS + 4.0 + 18.0 * progress,
			Color(ShooterColor.PALETTE[_absorb_hue], 0.8 * (1.0 - progress)), false, 3.0, true)
	draw_immunity_feedback()
	draw_brace_feedback()
	if player_state.splash_left > 0.0:
		var splash_tint := ShooterColor.PALETTE[combat_color]
		var splash_text := "溅色 · 不能换色 %.1fs" % (ceilf(player_state.splash_left * 10.0) / 10.0)
		draw_circle(Vector2.ZERO, BODY_RADIUS + 7.0, splash_tint, false, 3.0, true)
		draw_string_outline(ThemeDB.fallback_font, Vector2(-90, -46), splash_text,
			HORIZONTAL_ALIGNMENT_CENTER, 180, 15, 4, Color("#121820"))
		draw_string(ThemeDB.fallback_font, Vector2(-90, -46), splash_text,
			HORIZONTAL_ALIGNMENT_CENTER, 180, 15, splash_tint)
	if player_state.weakness_left > 0.0:
		var marker := "硬直 · 虚弱 %.1fs" if player_state.stagger_left > 0.0 else "虚弱 %.1fs"
		var seconds := ceilf(player_state.weakness_left * 10.0) / 10.0
		draw_circle(Vector2.ZERO, BODY_RADIUS + 4.0, WEAKNESS_TINT, false, 2.0, true)
		draw_string_outline(ThemeDB.fallback_font, Vector2(-72, -28), marker % seconds,
			HORIZONTAL_ALIGNMENT_CENTER, 144, 15, 4, Color("#121820"))
		draw_string(ThemeDB.fallback_font, Vector2(-72, -28), marker % seconds,
			HORIZONTAL_ALIGNMENT_CENTER, 144, 15, WEAKNESS_TINT)


func _draw_pigment_ring() -> void:
	var sector := TAU / 3.0
	var radius := BODY_RADIUS + 11.0
	for hue: ShooterColor.Hue in ShooterColor.PIGMENTS:
		var start := -PI / 2.0 + (hue - ShooterColor.Hue.RED) * sector
		var tint := ShooterColor.PALETTE[hue]
		draw_arc(Vector2.ZERO, radius, start, start + sector, 24, Color(tint, 0.34), 2.0, true)
		var fraction := clampf(pigment_amount(hue) / pigment_limit(hue), 0.0, 1.0)
		if fraction > 0.0:
			var active := combat_color == hue
			draw_arc(Vector2.ZERO, radius, start, start + sector * fraction, 24,
				tint.lightened(0.28) if active else tint, 4.0 if active else 2.7, true)
