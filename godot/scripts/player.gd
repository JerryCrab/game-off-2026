class_name ShooterPlayer
extends ShooterFighter

signal pigment_changed(hue: ShooterColor.Hue, amount: float)
signal weapon_context_changed
signal weapon_fired(kind: ShooterWeapon.Kind)
signal battle_cue_requested(cue: ShooterBattleAudio.Cue)
## 肉鸽武器栏里拿到一把武器（新解锁或换上的特殊武器）。
signal weapon_taken(taken: ShooterWeapon)
## 肉鸽能力用：挥了一刀（分身同步）、转剑扫过一段（分身同步）、剑气、倒下后「不屈」站起。
signal melee_swung(aim: Vector2, damage: float, hue: ShooterColor.Hue, reach: float, half_angle: float,
	melee_weapon: ShooterWeapon)
signal spin_swept(from: float, sweep: float)
signal sword_wave_requested(origin: Vector2, direction: Vector2, damage: float, hue: ShooterColor.Hue)
signal revived
signal weapon_projectile_requested(
	origin: Vector2, direction: Vector2, damage: float, hue: ShooterColor.Hue, speed: float, reach: float
)

const DEFAULT_WEAPON: ShooterWeapon = preload("res://resources/weapons/knife.tres")
const SWING_TIME := 0.15
const MELEE_HALF_ANGLE := PI * 0.30
const GUARD_BREAK_RING_TIME := 0.55
const COLOR_FLASH_TIME := 0.30
const BODY_GLOW_FRAMES: Array[int] = [0, 1, 2, 3, 2, 1]
const BODY_GLOW_FRAME_TIME := 0.20
const BODY_GLOW_CYCLE := BODY_GLOW_FRAME_TIME * 6.0
const WEAKNESS_TINT := Color("#d9befa")
const TRAIL_SPACING := 7.0
const BODY_PUSH_SCALE := 2.5
const ABSORB_FLASH_TIME := 0.3
## 剑按住多久算长按（开始旋转），短于这个时间松开是普通的一剑。
const SPIN_HOLD_TIME := 0.25
## 旋转时同一个敌人两次被剑刃扫中的最短间隔（秒）。
const SPIN_REHIT := 0.12
const BLEED_TICK := 0.5
const SHOCKWAVE_RADIUS := 150.0
const SHOCKWAVE_DAMAGE := 12.0
const SHOCKWAVE_PUSH := 140.0
const SHOCKWAVE_COOLDOWN := 2.0
const REVIVE_GUARD := 1.0
const BLEED_TINT := Color("#ff6b6b")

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
## 肉鸽测试的武器栏：常驻武器解锁后一直持有，特殊武器单独占一格。数字键 1–9 直接切到对应格；
## Tab 单击切下一把、双击切回第 1 格（小刀）、长按呼出武器轮盘（子弹时间），逻辑和 Shift 换色一样。
## 关闭时（颜料实验）沿用旧的拾取方式：按 E 和地上的武器互换。
var weapon_inventory := false
var _tab_down_at := -1.0
var _last_tab_at := -100.0
var _tab_held := false
var _weapon_wheel: ShooterWeaponWheel
## 剑旋转：_spin_time 为已转秒数，-1 为没在转。_spin_hue 是正在花的颜色，它的颜料耗完就停下。
var _spin_time := -1.0
var _spin_angle := 0.0
var _spin_turns := 0.0
var _spin_ramp := 0.0
var _spin_hue := ShooterColor.Hue.WHITE
var _spin_hits: Dictionary = {}
var _sword_hold := 0.0
var _bleed_tick := 0.0
var _parry_push := Vector2.ZERO
var _lifesteal_carry := 0.0
var _shockwave_cooldown := 0.0
var _revive_guard := 0.0
var _wave_turn := 0.0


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
		if weapon_inventory:
			_update_weapon_switch_input()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_PAUSED, NOTIFICATION_DISABLED, NOTIFICATION_EXIT_TREE]:
		_close_wheel(false)
		_close_weapon_wheel(false)
		if what != NOTIFICATION_PAUSED:
			_spin_time = -1.0
		_shift_down_at = -1.0
		_tab_down_at = -1.0
		_tab_held = false


## 单击 Shift：红 → 绿 → 蓝 循环（只在有颜料的颜色里切）；双击：切回白色；
## 长按：呼出轮盘并进入子弹时间，松开时切到指向的颜色。
func _update_shift_input() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var locked := (health <= 0.0 or player_state.splash_left > 0.0 or player_state.stagger_left > 0.0
		or player_state.push_left > 0.0 or player_state.dizzy_left > 0.0 or player_state.parry_left > 0.0)
	if Input.is_action_just_pressed("shift_color"):
		_shift_down_at = now
	if _shift_down_at < 0.0:
		return
	if Input.is_action_pressed("shift_color"):
		if not locked and not wheel_open() and not weapon_wheel_open() and now - _shift_down_at >= experiment_settings.shift_hold_time:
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


func weapon_wheel_open() -> bool:
	return _weapon_wheel != null and _weapon_wheel.visible


func weapon_slots() -> Array[ShooterWeapon]:
	return player_state.slots()


## 切到武器栏第 index 格（从 0 开始）。出招前摇中、已经是这把时不切。
func equip_slot(index: int) -> bool:
	var slots := weapon_slots()
	if (index < 0 or index >= slots.size() or slots[index] == weapon or _weapon_windup > 0.0 or health <= 0.0
			or spinning() or player_state.dizzy_left > 0.0 or player_state.parry_left > 0.0):
		return false
	weapon = slots[index]
	_automatic_fire_time = 0.0
	weapon_context_changed.emit()
	return true


## 按持有槽位循环切换，沿用装备入口的出招限制。
func cycle_weapon_slots(direction: int) -> bool:
	var slots := weapon_slots()
	if not weapon_inventory or slots.size() <= 1 or wheel_open() or weapon_wheel_open():
		return false
	var index := slots.find(weapon)
	if index < 0:
		return equip_slot(0 if direction > 0 else slots.size() - 1)
	return equip_slot(posmod(index + direction, slots.size()))


## 运行时注册武器切换按键（Tab、数字键 1–9），用输入动作判断，按下和松开落在同一帧时也不会漏掉一次单击。
static func _ensure_weapon_actions() -> void:
	if InputMap.has_action(&"weapon_cycle"):
		return
	InputMap.add_action(&"weapon_cycle")
	var tab := InputEventKey.new()
	tab.physical_keycode = KEY_TAB
	InputMap.action_add_event(&"weapon_cycle", tab)
	for index in range(9):
		var action := StringName("weapon_slot_%d" % (index + 1))
		InputMap.add_action(action)
		var digit := InputEventKey.new()
		digit.physical_keycode = KEY_1 + index
		InputMap.action_add_event(action, digit)


func _update_weapon_switch_input() -> void:
	_ensure_weapon_actions()
	if spinning() or player_state.dizzy_left > 0.0 or player_state.parry_left > 0.0:
		_tab_down_at = -1.0
		return
	for index in range(9):
		if Input.is_action_just_pressed(StringName("weapon_slot_%d" % (index + 1))):
			equip_slot(index)
	var now := Time.get_ticks_msec() / 1000.0
	if Input.is_action_just_pressed(&"weapon_cycle"):
		_tab_down_at = now
	_tab_held = Input.is_action_pressed(&"weapon_cycle")
	if _tab_down_at < 0.0:
		return
	if _tab_held:
		if (not weapon_wheel_open() and not wheel_open() and weapon_slots().size() > 1
				and now - _tab_down_at >= experiment_settings.shift_hold_time):
			_open_weapon_wheel()
		return
	_tab_down_at = -1.0
	if weapon_wheel_open():
		var picked := _close_weapon_wheel(true)
		if picked >= 0:
			equip_slot(picked)
		return
	if now - _last_tab_at <= experiment_settings.shift_double_time:
		_last_tab_at = -100.0
		equip_slot(0)
		return
	_last_tab_at = now
	var slots := weapon_slots()
	if slots.size() > 1:
		equip_slot((maxi(0, slots.find(weapon)) + 1) % slots.size())


func _open_weapon_wheel() -> void:
	if _weapon_wheel == null:
		_weapon_wheel = ShooterWeaponWheel.new()
		_weapon_wheel.player = self
		if is_instance_valid(color_wheel_parent):
			color_wheel_parent.add_child(_weapon_wheel)
			tree_exiting.connect(_weapon_wheel.queue_free, CONNECT_ONE_SHOT)
		else:
			add_child(_weapon_wheel)
	_weapon_wheel.open(weapon_slots())
	Engine.time_scale = experiment_settings.wheel_time_scale


func _close_weapon_wheel(keep_choice: bool) -> int:
	if not weapon_wheel_open():
		return -1
	Engine.time_scale = 1.0
	var picked := _weapon_wheel.close()
	return picked if keep_choice else -1


## 肉鸽武器栏拾取：常驻武器没有就加进武器栏，有了就直接切过去，地上的拾取物拿走；
## 特殊武器换上，手上原来的特殊武器留在地上。拿到后立刻切到这把。
func _take_weapon(pickup: ShooterWeaponPickup) -> void:
	var taken := pickup.weapon
	if taken.special:
		var old: ShooterWeapon = player_state.special_weapon
		var old_ammo := player_state.rainbow_ammo
		player_state.special_weapon = taken
		player_state.rainbow_ammo = pickup.rainbow_ammo if taken.kind == ShooterWeapon.Kind.RAINBOW else 0
		if old != null:
			pickup.weapon = old
			pickup.rainbow_ammo = old_ammo
			pickup.lost = false
		else:
			_remove_weapon_pickup(pickup)
	else:
		var owned: ShooterWeapon = player_state.owned_weapon(taken.kind)
		if owned == null:
			player_state.weapons.append(taken)
			owned = taken
		taken = owned
		_remove_weapon_pickup(pickup)
	weapon = taken
	_automatic_fire_time = 0.0
	battle_cue_requested.emit(ShooterBattleAudio.Cue.PICKUP)
	weapon_taken.emit(taken)


## 把一把常规武器直接放进武器栏，不换手上的武器。已经有了返回 false。
func grant_weapon(granted: ShooterWeapon) -> bool:
	if granted == null or granted.special or player_state.owned_weapon(granted.kind) != null:
		return false
	player_state.weapons.append(granted)
	battle_cue_requested.emit(ShooterBattleAudio.Cue.PICKUP)
	weapon_taken.emit(granted)
	weapon_context_changed.emit()
	return true


func _remove_weapon_pickup(pickup: ShooterWeaponPickup) -> void:
	pickup.remove_from_group(&"shooter_weapon_pickups")
	pickup.hide()
	pickup.queue_free()
	if nearby_weapon == pickup:
		nearby_weapon = null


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
	battle_cue_requested.emit(ShooterBattleAudio.Cue.COLOR_SHIFT)
	if player_state.has_rare(ShooterUpgrade.RARE_SHOCKWAVE) and _shockwave_cooldown <= 0.0:
		_shockwave(hue)


## 按造成的伤害扣颜料（pigment_per_damage 大于 0 时）。白色不扣。
func charge_pigment(hue: ShooterColor.Hue, dealt: float) -> void:
	_lifesteal(dealt)
	if not pigment_experiment or experiment_settings == null or hue not in ShooterColor.PIGMENTS:
		return
	var rate := experiment_settings.pigment_per_damage * player_state.pigment_cost_scale()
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
		_update_bleed(delta)
		_shockwave_cooldown = maxf(0.0, _shockwave_cooldown - delta)
		_revive_guard = maxf(0.0, _revive_guard - delta)
		_regen_pigments(delta)
		if player_state.stagger_left > 0.0:
			_update_stagger(delta)
			tick_feedback(delta)
			return
		if player_state.push_left > 0.0:
			_update_push(delta)
			tick_feedback(delta)
			return
		if player_state.parry_left > 0.0:
			player_state.parry_left = maxf(0.0, player_state.parry_left - delta)
			velocity = Vector2.ZERO
			if player_state.parry_left == 0.0:
				apply_knockback(_parry_push)
			tick_feedback(delta)
			return
		if player_state.dizzy_left > 0.0:
			player_state.dizzy_left = maxf(0.0, player_state.dizzy_left - delta)
			_sword_hold = 0.0
			velocity = _inertial_velocity(Vector2.ZERO, delta)
			move_and_slide()
			tick_feedback(delta)
			return
	var shoot_held := Input.is_action_pressed("shoot")
	var shooting := shoot_held and (not external_pointer or _board_shoot) and not wheel_open() and not weapon_wheel_open()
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
		weapon_fired.emit(ShooterWeapon.Kind.KNIFE)
		_swing(damage, combat_color, melee_range, MELEE_HALF_ANGLE)
	elif shooting and not _wait_for_shoot_release and _shot_cooldown == 0.0:
		_shot_cooldown = shot_interval
		var damage := ShooterTuning.scaled_stat(shot_damage, tuning.player_shot_damage)
		weapon_fired.emit(ShooterWeapon.Kind.PISTOL)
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
	if nearby_weapon != null and _weapon_windup == 0.0 and not spinning() and Input.is_action_just_pressed("swap_weapon") and weapon_inventory:
		_take_weapon(nearby_weapon)
		changed = true
	elif nearby_weapon != null and _weapon_windup == 0.0 and not spinning() and Input.is_action_just_pressed("swap_weapon"):
		var previous := weapon
		var previous_ammo := player_state.rainbow_ammo
		weapon = nearby_weapon.weapon
		player_state.rainbow_ammo = nearby_weapon.rainbow_ammo if weapon.kind == ShooterWeapon.Kind.RAINBOW else 0
		nearby_weapon.weapon = previous
		nearby_weapon.rainbow_ammo = previous_ammo
		_automatic_fire_time = 0.0
		battle_cue_requested.emit(ShooterBattleAudio.Cue.PICKUP)
		changed = true
	if changed:
		weapon_context_changed.emit()


func _update_weapon_attack(delta: float, shooting: bool) -> void:
	if spinning():
		_update_spin(delta, shooting)
		return
	var sword := configured_weapon()
	if weapon.kind == ShooterWeapon.Kind.SWORD and sword.spin_max_time > 0.0:
		_sword_hold = _sword_hold + delta if shooting else 0.0
		if _sword_hold >= SPIN_HOLD_TIME:
			_start_spin()
			return
	var automatic := weapon.kind in [ShooterWeapon.Kind.AUTOMATIC, ShooterWeapon.Kind.RAINBOW]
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
	var rainbow := attack_weapon.kind == ShooterWeapon.Kind.RAINBOW
	var shot_count := attack_weapon.projectile_count
	if rainbow:
		shot_count = mini(shot_count, player_state.rainbow_ammo)
		if shot_count <= 0:
			return
	weapon_fired.emit(attack_weapon.kind)
	var damage := weapon_output(attack_weapon)
	var attack_color := combat_color
	if (attack_color in ShooterColor.PIGMENTS and experiment_settings.pigment_per_damage <= 0.0
			and attack_weapon.kind != ShooterWeapon.Kind.RAINBOW):
		_set_pigment(attack_color, pigment_amount(attack_color) - attack_weapon.pigment_cost)
	if shot_count == 0:
		_swing(damage, attack_color, attack_weapon.reach,
			deg_to_rad(attack_weapon.sweep_degrees) * 0.5, attack_weapon)
	else:
		var half_spread := deg_to_rad(attack_weapon.spread_degrees) * 0.5
		var automatic := attack_weapon.kind in [ShooterWeapon.Kind.AUTOMATIC, ShooterWeapon.Kind.RAINBOW]
		if automatic:
			half_spread *= clampf(_automatic_fire_time / attack_weapon.spread_ramp_time, 0.0, 1.0)
		for index in range(shot_count):
			var angle := 0.0
			if automatic or shot_count == 1:
				angle = randf_range(-half_spread, half_spread) if half_spread > 0.0 else 0.0
			else:
				angle = lerpf(-half_spread, half_spread, float(index) / (shot_count - 1))
			weapon_projectile_requested.emit(global_position, facing.rotated(angle), damage, attack_color,
				attack_weapon.projectile_speed, attack_weapon.reach)
	if attack_weapon.player_displacement != 0.0:
		move_and_collide(facing * attack_weapon.player_displacement)
	if rainbow:
		player_state.rainbow_ammo -= shot_count
		if player_state.rainbow_ammo == 0:
			player_state.special_weapon = null
			weapon = player_state.weapons[0] if not player_state.weapons.is_empty() else DEFAULT_WEAPON
			_automatic_fire_time = 0.0
			weapon_context_changed.emit()


func configured_weapon() -> ShooterWeapon:
	return player_state.configured_weapon()


func spinning() -> bool:
	return _spin_time >= 0.0


## 剑旋转的进度（0–1，转到最快为 1），没在转时为 0。
func spin_ramp() -> float:
	return _spin_ramp if spinning() else 0.0


func _start_spin() -> void:
	battle_cue_requested.emit(ShooterBattleAudio.Cue.SPIN)
	_weapon_windup = 0.0
	_spin_time = 0.0
	_spin_angle = facing.angle()
	_spin_ramp = 0.0
	_spin_hits.clear()
	_spin_hue = combat_color


## 旋转：越转越快，剑刃扫过的敌人受伤并被往外推，范围内的敌人子弹被弹开。
## 松开、转满时长、或正在花的颜色颜料耗完时停下并眩晕（松开时按转过的时长折算）。
func _update_spin(delta: float, holding: bool) -> void:
	var sword := configured_weapon()
	if health <= 0.0:
		_spin_time = -1.0
		return
	if not holding:
		_end_spin(clampf(_spin_time / maxf(0.01, sword.spin_max_time), 0.0, 1.0))
		return
	var endless := player_state.has_rare(ShooterUpgrade.RARE_ENDLESS_SPIN)
	if combat_color in ShooterColor.PIGMENTS:
		_spin_hue = combat_color
	elif _spin_hue in ShooterColor.PIGMENTS and pigment_amount(_spin_hue) <= 0.0 and not endless:
		_end_spin(1.0)
		return
	else:
		_spin_hue = ShooterColor.Hue.WHITE
	_spin_time += delta
	_spin_ramp = clampf(_spin_time / maxf(0.01, sword.spin_ramp_time), 0.0, 1.0)
	_spin_turns = lerpf(sword.spin_start_turns, sword.spin_max_turns, _spin_ramp)
	var sweep := minf(TAU, TAU * _spin_turns * delta)
	var from := _spin_angle
	_spin_angle = fposmod(_spin_angle + sweep, TAU)
	_spin_strike(sword, from, sweep)
	spin_swept.emit(from, sweep)
	_spin_deflect(sword)
	if not spinning():
		return
	if _spin_ramp >= 1.0 and player_state.has_rare(ShooterUpgrade.RARE_SWORD_WAVE):
		_wave_turn += sweep
		if _wave_turn >= TAU:
			_wave_turn -= TAU
			## 朝鼠标方向甩出（按剑刃方向的话每圈都在同一个角度，等于总往一边飞）。
			sword_wave_requested.emit(global_position, facing,
				weapon_output(sword) * sword.spin_damage_scale, combat_color)
	else:
		_wave_turn = 0.0
	if combat_color in ShooterColor.PIGMENTS and sword.spin_pigment_rate > 0.0 and not endless:
		_set_pigment(combat_color, pigment_amount(combat_color)
			- sword.spin_pigment_rate * player_state.pigment_cost_scale() * delta)
	if _spin_time >= sword.spin_max_time and not endless:
		_end_spin(1.0)


func _end_spin(fatigue: float) -> void:
	var sword := configured_weapon()
	_spin_time = -1.0
	_sword_hold = 0.0
	_wait_for_shoot_release = true
	player_state.dizzy_left = sword.spin_dizzy_time * fatigue
	_swing_left = 0.0


func _spin_strike(sword: ShooterWeapon, from: float, sweep: float) -> void:
	charge_pigment(combat_color, spin_strike_from(global_position, from, sweep, 1.0, _spin_hits, _spin_time))


## 剑旋转扫过 [from, from + sweep] 这一段：origin 为圆心（玩家或分身），scale 乘在伤害上。
## hits 记每个敌人上次被扫中的时刻（now），返回造成的伤害。分身也用它。
func spin_strike_from(origin: Vector2, from: float, sweep: float, scale: float, hits: Dictionary, now: float) -> float:
	var sword := configured_weapon()
	var hue := combat_color
	var damage: float = weapon_output(sword) * sword.spin_damage_scale * scale
	var blade := Vector2.from_angle(from + sweep * 0.5)
	var dealt := 0.0
	for node in get_tree().get_nodes_in_group(&"shooter_enemies"):
		var enemy := node as ShooterFighter
		if enemy == null or enemy.health <= 0.0:
			continue
		var hit := enemy.melee_hit_position(origin, blade, sword.reach)
		var offset := hit - origin
		var distance := offset.length()
		if distance > sword.reach + BODY_RADIUS or distance < 0.01:
			continue
		var pad := asin(clampf(BODY_RADIUS / maxf(distance, BODY_RADIUS), 0.0, 1.0))
		var relative := fposmod(offset.angle() - from + pad, TAU)
		if relative > sweep + pad * 2.0:
			continue
		var id := enemy.get_instance_id()
		if now - float(hits.get(id, -10.0)) < SPIN_REHIT or not _clear_between(origin, hit):
			continue
		hits[id] = now
		if scale >= 1.0 and enemy is ShooterRogueWeaponMaster and (enemy as ShooterRogueWeaponMaster).try_parry():
			break
		var outward := origin.direction_to(enemy.global_position)
		dealt += enemy.receive_attack(damage, hue, outward, hit)
		_sword_knockback(enemy, outward * sword.knockback * lerpf(0.4, 1.0, _spin_ramp) * player_state.knockback_dealt_scale(),
			sword.hit_stun)
		if sword.hit_slow > 0.0 and enemy.has_method("apply_slow"):
			enemy.call("apply_slow", sword.hit_slow, sword.slow_time)
	_strike_vines(origin, blade, sword.reach, sweep * 0.5, damage, hits, now)
	return dealt


func _clear_between(from: Vector2, to: Vector2) -> bool:
	var ray := PhysicsRayQueryParameters2D.create(from, to, ShooterArena.WORLD)
	return get_world_2d().direct_space_state.intersect_ray(ray).is_empty()


## 「冲击波！」：换色时以自己为中心炸开一圈新颜色的冲击波，推开并伤害周围的怪。
func _shockwave(hue: ShooterColor.Hue) -> void:
	_shockwave_cooldown = SHOCKWAVE_COOLDOWN
	var damage := SHOCKWAVE_DAMAGE * maxf(0.0, 1.0 + player_state.upgrades.modifier(ShooterUpgrade.DAMAGE_SCALE))
	for node in get_tree().get_nodes_in_group(&"shooter_enemies"):
		var enemy := node as ShooterFighter
		if enemy == null or enemy.health <= 0.0:
			continue
		var offset := enemy.global_position - global_position
		if offset.length() > SHOCKWAVE_RADIUS or not _clear_between(global_position, enemy.global_position):
			continue
		var outward := offset.normalized() if not offset.is_zero_approx() else facing
		enemy.receive_attack(damage, hue, outward, enemy.global_position)
		enemy.colored_knockback(outward * SHOCKWAVE_PUSH * player_state.knockback_dealt_scale(), 0.2, hue)
	ShooterRingFx.spawn(get_parent(), global_position, SHOCKWAVE_RADIUS, ShooterColor.PALETTE[hue].lightened(0.2))


## 「吸血」：造成伤害的一部分回成生命，零头攒着。
func _lifesteal(dealt: float) -> void:
	var rate := player_state.upgrades.modifier(ShooterUpgrade.LIFESTEAL)
	if rate <= 0.0 or dealt <= 0.0 or health <= 0.0:
		return
	_lifesteal_carry += dealt * rate
	var whole := floori(_lifesteal_carry)
	if whole > 0:
		_lifesteal_carry -= whole
		heal(whole)


## 能力变化后刷新：生命上限（gain 为真时把多出的上限也回成生命）、克制伤害加成。
func refresh_upgrade_stats(gain: bool) -> void:
	if not pigment_experiment or experiment_settings == null:
		return
	ShooterFighter.player_counter_bonus = player_state.upgrades.modifier(ShooterUpgrade.COUNTER_BONUS)
	var wanted := maxi(1, experiment_settings.player_health + roundi(player_state.upgrades.modifier(ShooterUpgrade.MAX_HEALTH)))
	if wanted == max_health:
		return
	var before := max_health
	max_health = wanted
	if gain and wanted > before and health > 0.0:
		health = minf(float(wanted), health + (wanted - before))
	health = minf(health, float(max_health))
	health_changed.emit(health, max_health)
	queue_redraw()


## 「不屈」：致命伤时以一半生命站起一次（之后 1 秒无敌），用掉后能力消失。
func take_damage(amount: float) -> void:
	if _revive_guard > 0.0 or amount <= 0.0:
		return
	if (pigment_experiment and health > 0.0 and amount >= health
			and player_state.has_rare(ShooterUpgrade.RARE_REVIVE)):
		player_state.upgrades.remove(ShooterUpgrade.RARE_REVIVE)
		health = maxf(1.0, roundf(max_health * 0.5))
		hit_flash = HIT_FLASH_TIME
		_revive_guard = REVIVE_GUARD
		damaged.emit()
		health_changed.emit(health, max_health)
		queue_redraw()
		revived.emit()
		return
	super.take_damage(amount)


## 剑的击退不看颜色（策划定的，高于颜色击退表）：白色、同色、被克制、黑色都会被推开，
## 只有 Boss 推不动。敌人类型自己的击退倍率（精英、重刃更沉）照常生效。
func _sword_knockback(enemy: ShooterFighter, offset: Vector2, stun: float) -> void:
	if enemy is ShooterRogueBoss or enemy is ShooterRogueWeaponMaster:
		return
	enemy.apply_knockback(offset, stun)


func _spin_deflect(sword: ShooterWeapon) -> void:
	for node in get_tree().get_nodes_in_group(&"shooter_projectiles"):
		var projectile := node as ShooterProjectile
		if projectile == null or projectile.from_player or projectile.is_queued_for_deletion():
			continue
		var offset := projectile.global_position - global_position
		if offset.length_squared() > sword.reach * sword.reach:
			continue
		projectile.deflect(offset if not offset.is_zero_approx() else facing)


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
	var dealt := strike_from(global_position, facing, damage, hue, reach, half_angle, melee_weapon, true)
	if melee_weapon != null:
		charge_pigment(hue, dealt)
		melee_swung.emit(facing, damage, hue, reach, half_angle, melee_weapon)


## 一次挥砍的结算：从 origin 朝 aim 的扇形里打中的敌人受伤、被击退和减速，小刀还会打掉敌人子弹。
## own 为玩家本人挥的（会触发招架、「大人时代没变」），分身同步时为 false。返回造成的伤害。
func strike_from(origin: Vector2, aim: Vector2, damage: float, hue: ShooterColor.Hue, reach: float,
		half_angle: float, melee_weapon: ShooterWeapon, own: bool) -> float:
	var dealt := 0.0
	var heavy := melee_weapon != null and melee_weapon.kind == ShooterWeapon.Kind.SWORD
	var knife := melee_weapon != null and melee_weapon.kind == ShooterWeapon.Kind.KNIFE
	var push_scale := player_state.knockback_dealt_scale()
	for node in get_tree().get_nodes_in_group(&"shooter_enemies"):
		var enemy := node as ShooterFighter
		if enemy == null or enemy.health <= 0.0:
			continue
		var hit := enemy.melee_hit_position(origin, aim, reach)
		if not _in_arc(origin, aim, hit, reach, half_angle):
			continue
		if own and heavy and enemy is ShooterRogueWeaponMaster and (enemy as ShooterRogueWeaponMaster).try_parry():
			continue
		var hit_damage := damage
		if own and knife and _knife_kills(enemy):
			## 「大人时代没变」：小刀一刀砍死 Boss 以外的远程敌人（伤害按最低倍率放大，结算封顶到剩余生命）。
			hit_damage = enemy.health * 8.0 + 1.0
		dealt += enemy.receive_attack(hit_damage, hue, Vector2.ZERO, hit)
		if melee_weapon != null and (melee_weapon.knockback > 0.0 or melee_weapon.hit_stun > 0.0):
			var direction := origin.direction_to(enemy.global_position)
			if heavy:
				_sword_knockback(enemy, direction * melee_weapon.knockback * push_scale, melee_weapon.hit_stun)
			else:
				enemy.colored_knockback(direction * melee_weapon.knockback * push_scale, melee_weapon.hit_stun, hue)
		if melee_weapon != null and melee_weapon.hit_slow > 0.0 and enemy.has_method("apply_slow"):
			enemy.call("apply_slow", melee_weapon.hit_slow, melee_weapon.slow_time)
	_strike_vines(origin, aim, reach, half_angle, damage)
	if knife:
		for node in get_tree().get_nodes_in_group(&"shooter_projectiles"):
			var projectile := node as ShooterProjectile
			if not projectile.from_player and _in_arc(origin, aim, projectile.global_position, reach, half_angle):
				projectile.set_physics_process(false)
				projectile.queue_free()
	return dealt


func _strike_vines(origin: Vector2, aim: Vector2, reach: float, half_angle: float, damage: float,
		hits: Dictionary = {}, now := 0.0) -> void:
	for vine: ShooterRogueVineField in get_tree().get_nodes_in_group(ShooterRogueVineField.DAMAGEABLE_GROUP):
		var id := vine.get_instance_id()
		if not vine.can_take_damage() or now - float(hits.get(id, -INF)) < SPIN_REHIT:
			continue
		var impact := vine.melee_contact(origin, aim, reach, half_angle)
		if impact.is_finite() and _clear_between(origin, impact):
			hits[id] = now
			vine.take_player_damage(damage, impact)


func _knife_kills(enemy: ShooterFighter) -> bool:
	if not player_state.has_rare(ShooterUpgrade.RARE_KNIFE):
		return false
	var foe := enemy as ShooterEnemy
	return (foe != null and foe.kind == ShooterEnemy.Kind.RANGED and not foe is ShooterRogueBoss
		and not foe is ShooterRogueWeaponMaster)


func _in_arc(origin: Vector2, aim: Vector2, at: Vector2, reach: float, half_angle: float) -> bool:
	var offset := at - origin
	return (offset.length_squared() <= reach * reach and absf(aim.angle_to(offset)) <= half_angle
		and _clear_between(origin, at))


func _in_swing(at: Vector2, reach: float, half_angle: float) -> bool:
	return _in_arc(global_position, facing, at, reach, half_angle)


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
	if _revive_guard > 0.0:
		return 0.0
	var damage := super.resolve_attack_damage(base_damage, attack_color, impact_direction)
	var was_weak := player_state.weakness_left > 0.0
	if pigment_experiment and attack_color == combat_color and attack_color in ShooterColor.PIGMENTS:
		var current := pigment_amount(attack_color)
		var absorbed := minf(current, maxf(0.0, base_damage - damage))
		_set_pigment(attack_color, current - absorbed)
		damage = maxf(base_damage, damage) - absorbed
		if absorbed > 0.0 and absorbed >= current:
			_break_guard(attack_color, impact_direction)
	damage *= player_state.damage_taken_scale()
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
	_spin_time = -1.0
	_sword_hold = 0.0
	_break_color = hue
	_break_ring_left = GUARD_BREAK_RING_TIME
	battle_cue_requested.emit(ShooterBattleAudio.Cue.GUARD_BREAK)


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


## 正在用剑出招：按住旋转、剑的前摇中，或刚挥出的一剑。武器大师出剑时用它判断招架。
func sword_attacking() -> bool:
	if health <= 0.0 or weapon == null or weapon.kind != ShooterWeapon.Kind.SWORD:
		return false
	return spinning() or _weapon_windup > 0.0 or (_swing_left > 0.0 and _swing_heavy)


## 招架（和武器大师的剑互相打中）：打断旋转（不眩晕）和前摇，硬直 stun 秒，结束时被推开 push。
func apply_parry(push: Vector2, stun: float) -> void:
	if health <= 0.0:
		return
	_spin_time = -1.0
	_sword_hold = 0.0
	_weapon_windup = 0.0
	_wait_for_shoot_release = true
	_parry_push = push
	player_state.parry_left = maxf(0.01, stun)
	_color_flash_hue = ShooterColor.Hue.WHITE
	_color_flash_left = COLOR_FLASH_TIME


## 虚弱（武器大师的剑等）：受伤和输出按「虚弱受伤 / 输出倍率」算，不带硬直。
func apply_weakness(seconds: float) -> void:
	if not pigment_experiment or health <= 0.0 or seconds <= 0.0:
		return
	player_state.weakness_left = maxf(player_state.weakness_left, seconds)


## 流血（武器大师的小刀）：每 0.5 秒直接扣 damage 生命，不看颜色，持续 seconds 秒。
func apply_bleed(seconds: float, damage: float) -> void:
	if not pigment_experiment or health <= 0.0 or seconds <= 0.0 or damage <= 0.0:
		return
	if player_state.bleed_left <= 0.0:
		_bleed_tick = BLEED_TICK
	player_state.bleed_left = maxf(player_state.bleed_left, seconds)
	player_state.bleed_damage = maxf(player_state.bleed_damage if player_state.bleed_left > 0.0 else 0.0, damage)


## 「魔术技巧」：三色颜料每秒各自然恢复。
func _regen_pigments(delta: float) -> void:
	var rate := player_state.upgrades.modifier(ShooterUpgrade.PIGMENT_REGEN)
	if rate <= 0.0 or health <= 0.0:
		return
	for hue: ShooterColor.Hue in ShooterColor.PIGMENTS:
		var current := pigment_amount(hue)
		if current < pigment_limit(hue):
			_set_pigment(hue, current + rate * delta)


func _update_bleed(delta: float) -> void:
	if player_state.bleed_left <= 0.0:
		return
	player_state.bleed_left = maxf(0.0, player_state.bleed_left - delta)
	_bleed_tick -= delta
	if _bleed_tick <= 0.0:
		_bleed_tick += BLEED_TICK
		hit_flash = HIT_FLASH_TIME
		take_damage(player_state.bleed_damage)
	if player_state.bleed_left == 0.0:
		player_state.bleed_damage = 0.0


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
	if spinning():
		_draw_spin()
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
		var splash_text := GameText.f("溅色 · 不能换色 %.1fs", (ceilf(player_state.splash_left * 10.0) / 10.0))
		draw_circle(Vector2.ZERO, BODY_RADIUS + 7.0, splash_tint, false, 3.0, true)
		draw_string_outline(ThemeDB.fallback_font, Vector2(-90, -46), splash_text,
			HORIZONTAL_ALIGNMENT_CENTER, 180, 15, 4, Color("#121820"))
		draw_string(ThemeDB.fallback_font, Vector2(-90, -46), splash_text,
			HORIZONTAL_ALIGNMENT_CENTER, 180, 15, splash_tint)
	if player_state.dizzy_left > 0.0:
		_draw_dizzy()
	if _revive_guard > 0.0:
		draw_arc(Vector2.ZERO, BODY_RADIUS + 9.0, 0.0, TAU, 32, Color("#ffe299", _revive_guard / REVIVE_GUARD), 3.0, true)
	if player_state.parry_left > 0.0:
		var parry_text := GameText.f("招架！硬直 %.1fs", (ceilf(player_state.parry_left * 10.0) / 10.0))
		draw_string_outline(ThemeDB.fallback_font, Vector2(-80, -40), parry_text,
			HORIZONTAL_ALIGNMENT_CENTER, 160, 15, 4, Color("#121820"))
		draw_string(ThemeDB.fallback_font, Vector2(-80, -40), parry_text,
			HORIZONTAL_ALIGNMENT_CENTER, 160, 15, Color("#ffe299"))
	if player_state.bleed_left > 0.0:
		var bleed_text := GameText.f("流血 %.1fs", (ceilf(player_state.bleed_left * 10.0) / 10.0))
		for drop in range(3):
			var at := Vector2(-8.0 + drop * 8.0, BODY_RADIUS + 4.0 + fposmod(_body_glow_time * 30.0 + drop * 7.0, 14.0))
			draw_circle(at, 2.2, BLEED_TINT, true, -1.0, true)
		draw_string_outline(ThemeDB.fallback_font, Vector2(-60, 46), bleed_text,
			HORIZONTAL_ALIGNMENT_CENTER, 120, 14, 4, Color("#121820"))
		draw_string(ThemeDB.fallback_font, Vector2(-60, 46), bleed_text,
			HORIZONTAL_ALIGNMENT_CENTER, 120, 14, BLEED_TINT)
	if player_state.weakness_left > 0.0:
		var marker := GameText.t("硬直 · 虚弱 %.1fs") if player_state.stagger_left > 0.0 else GameText.t("虚弱 %.1fs")
		var seconds := ceilf(player_state.weakness_left * 10.0) / 10.0
		draw_circle(Vector2.ZERO, BODY_RADIUS + 4.0, WEAKNESS_TINT, false, 2.0, true)
		draw_string_outline(ThemeDB.fallback_font, Vector2(-72, -28), marker % seconds,
			HORIZONTAL_ALIGNMENT_CENTER, 144, 15, 4, Color("#121820"))
		draw_string(ThemeDB.fallback_font, Vector2(-72, -28), marker % seconds,
			HORIZONTAL_ALIGNMENT_CENTER, 144, 15, WEAKNESS_TINT)


## 旋转的剑：一道剑刃加身后的残影弧，越快残影越长；转到快时外圈亮起，表示子弹会被弹开。
func _draw_spin() -> void:
	var sword := configured_weapon()
	var tint := ShooterColor.PALETTE[combat_color]
	var reach := sword.reach
	var trail := lerpf(0.5, 2.4, _spin_ramp)
	draw_circle(Vector2.ZERO, reach, Color(tint, 0.05 + 0.08 * _spin_ramp), true, -1.0, true)
	draw_arc(Vector2.ZERO, reach, 0.0, TAU, 48, Color(tint, 0.18 + 0.4 * _spin_ramp), 1.5 + 1.5 * _spin_ramp, true)
	var layers := 6
	for layer in range(layers):
		var fade := 1.0 - float(layer) / layers
		var start := _spin_angle - trail * float(layer + 1) / layers
		var end := _spin_angle - trail * float(layer) / layers
		draw_arc(Vector2.ZERO, reach * 0.86, start, end, 8, Color(tint, 0.42 * fade), reach * 0.22, true)
	var blade := Vector2.from_angle(_spin_angle)
	draw_line(blade * (BODY_RADIUS + 2.0), blade * reach, Color(tint.lightened(0.35), 0.95), 5.0, true)
	draw_line(blade * (BODY_RADIUS + 2.0), blade * reach, Color("#fff6e6"), 1.6, true)
	var text := GameText.f("旋转 %.1f / %.0fs", [_spin_time, sword.spin_max_time])
	draw_string_outline(ThemeDB.fallback_font, Vector2(-70, -reach - 8.0), text,
		HORIZONTAL_ALIGNMENT_CENTER, 140, 14, 4, Color("#121820"))
	draw_string(ThemeDB.fallback_font, Vector2(-70, -reach - 8.0), text,
		HORIZONTAL_ALIGNMENT_CENTER, 140, 14, Color(tint.lightened(0.3), 0.95))


func _draw_dizzy() -> void:
	var turn := Time.get_ticks_msec() / 1000.0 * 4.0
	for index in range(3):
		var at := Vector2(0.0, -BODY_RADIUS - 12.0) + Vector2.from_angle(turn + TAU * index / 3.0) * Vector2(16.0, 6.0)
		draw_circle(at, 3.0, Color("#ffe299"), true, -1.0, true)
	var text := GameText.f("眩晕 %.1fs", (ceilf(player_state.dizzy_left * 10.0) / 10.0))
	draw_string_outline(ThemeDB.fallback_font, Vector2(-60, -40), text,
		HORIZONTAL_ALIGNMENT_CENTER, 120, 15, 4, Color("#121820"))
	draw_string(ThemeDB.fallback_font, Vector2(-60, -40), text,
		HORIZONTAL_ALIGNMENT_CENTER, 120, 15, Color("#ffe299"))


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
