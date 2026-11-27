class_name ShooterEnemyBehavior
extends RefCounted

enum State { IDLE, WANDER, CHASE, ATTACK, DASH_CHARGE, DASH, STUN, RECOLOR_CHARGE, RUSH, COVER }
enum Preset { RANGED_STATIONARY, RANGED_INTERMITTENT, MELEE_CHASE, MELEE_ALERT, WANDER_DISCOVERY }

class Skill:
	var enabled := false
	var chance := 25.0
	var cooldown := 5.0
	var minimum_distance := 0.0
	var maximum_distance := 400.0
	var requires_sight := true
	var charge: float

	func _init(seconds: float) -> void:
		charge = seconds

	func has_same_trigger(other: Skill) -> bool:
		return (enabled == other.enabled and chance == other.chance
			and minimum_distance == other.minimum_distance and maximum_distance == other.maximum_distance
			and requires_sight == other.requires_sight)


class Parameters:
	var alert_distance := 180.0
	var discovery_distance := 300.0
	var lose_sight_time := 1.2
	var wander_radius := 150.0
	var wander_interval := 2.0
	var pursuit_chance := 40.0
	var pursuit_time := 0.55
	var dash := Skill.new(1.0)
	var dash_speed := 650.0
	var dash_distance := 240.0
	var dash_damage := 20
	var dash_stun := 0.5
	var dash_knockback := 110.0
	## 受击反应：被击退至少 react_min_knockback 后触发。近战反扑，远程找掩体。
	var react_min_knockback := 24.0
	var rush_chance := 70.0
	var rush_speed_scale := 2.2
	var rush_time := 0.8
	var cover_chance := 80.0
	var cover_time := 2.0
	var cover_distance := 320.0
	var recolor := Skill.new(2.0)

	func _init() -> void:
		dash.minimum_distance = 50.0
		dash.maximum_distance = 225.0


var preset: Preset
var parameters: Parameters
var state := State.CHASE
var time_left := 0.0
var charge_duration := 0.0
var _rng := RandomNumberGenerator.new()
var _pursuit_left := 0.0
var _dash_cooldown := 0.0
var _recolor_cooldown := 0.0
var _dash_was_ready := false
var _recolor_was_ready := false
var _dash_remaining := 0.0
var _dash_color: ShooterColor.Hue
var _wander_center := Vector2.ZERO
var _wander_goal := Vector2.ZERO
var _last_seen := Vector2.ZERO
var _lost_time := 0.0
var rush_left := 0.0
var cover_left := 0.0
var _cover_point := Vector2.ZERO
var _cover_check := 0.0


func _init(behavior_preset: Preset, settings: Parameters, position: Vector2) -> void:
	preset = behavior_preset
	parameters = settings
	_rng.randomize()
	match preset:
		Preset.MELEE_ALERT:
			state = State.IDLE
		Preset.WANDER_DISCOVERY:
			_enter_wander(position)


func apply_parameters(settings: Parameters) -> void:
	if not parameters.dash.has_same_trigger(settings.dash):
		_dash_was_ready = false
	if not parameters.recolor.has_same_trigger(settings.recolor):
		_recolor_was_ready = false
	parameters = settings


func tick(enemy: ShooterEnemy, delta: float) -> void:
	_dash_cooldown = maxf(0.0, _dash_cooldown - delta)
	_recolor_cooldown = maxf(0.0, _recolor_cooldown - delta)
	time_left = maxf(0.0, time_left - delta)
	if rush_left > 0.0 and _tick_rush(enemy, delta):
		return
	if cover_left > 0.0 and _tick_cover(enemy, delta):
		return
	var destination := enemy.target.global_position
	var offset := destination - enemy.global_position
	match state:
		State.DASH_CHARGE:
			if time_left == 0.0:
				charge_duration = 0.0
				if not offset.is_zero_approx():
					enemy.facing = offset.normalized()
				_dash_color = enemy.combat_color
				_dash_remaining = parameters.dash_distance
				state = State.DASH
			return
		State.DASH:
			_tick_dash(enemy, delta)
			return
		State.STUN:
			if time_left > 0.0:
				return
			_dash_cooldown = parameters.dash.cooldown
			state = State.CHASE
		State.RECOLOR_CHARGE:
			if time_left > 0.0:
				return
			charge_duration = 0.0
			var player_color := ShooterColor.PIGMENTS.find(enemy.target.combat_color)
			if player_color >= 0:
				var colors := ShooterColor.PIGMENTS
				enemy._finish_recolor(colors[posmod(player_color - 1, colors.size())])
			_recolor_cooldown = parameters.recolor.cooldown
			if _recolor_cooldown > 0.0:
				_recolor_was_ready = false
			state = State.CHASE

	var distance := offset.length()
	var sight := enemy.has_clear_shot(destination)
	if state == State.IDLE:
		if distance > parameters.alert_distance:
			return
		state = State.CHASE
	if preset == Preset.WANDER_DISCOVERY:
		if state == State.WANDER:
			if not sight or distance > parameters.discovery_distance:
				_tick_wander(enemy)
				return
			state = State.CHASE
		if sight:
			_last_seen = destination
			_lost_time = 0.0
		else:
			_lost_time += delta
			destination = _last_seen
			if _lost_time >= parameters.lose_sight_time:
				# Ordinary attack completes once its windup has started.
				if enemy._windup_left == 0.0:
					_enter_wander(enemy.global_position)
					return

	if enemy._windup_left > 0.0:
		enemy._windup_left = maxf(0.0, enemy._windup_left - delta)
		if enemy._windup_left == 0.0:
			_attack_finished(enemy, distance, sight)
		return
	if _try_skill(enemy, distance, sight):
		return
	_pursuit_left = maxf(0.0, _pursuit_left - delta)
	if _pursuit_left > 0.0 or distance > enemy.attack_range or not sight:
		state = State.CHASE
		enemy._move_toward(destination)
		return
	if enemy._cooldown > 0.0 and enemy.kind == ShooterEnemy.Kind.MELEE:
		state = State.CHASE
		enemy._move_toward(destination)
		return
	state = State.ATTACK
	enemy.velocity = Vector2.ZERO
	if not offset.is_zero_approx():
		enemy.facing = offset.normalized()
	if enemy._cooldown == 0.0:
		enemy._cooldown = enemy.attack_interval
		enemy._begin_attack_windup(minf(enemy.windup_time, enemy.attack_interval * 0.5))
		if enemy._windup_left == 0.0:
			_attack_finished(enemy, distance, sight)


func _attack_finished(enemy: ShooterEnemy, distance: float, sight: bool) -> void:
	enemy._attack()
	if enemy.target.health == 0.0 or _try_skill(enemy, distance, sight, true):
		return
	if preset == Preset.RANGED_INTERMITTENT and _roll(parameters.pursuit_chance):
		_pursuit_left = parameters.pursuit_time
		state = State.CHASE
	elif enemy.kind == ShooterEnemy.Kind.MELEE or distance > enemy.attack_range or not sight:
		state = State.CHASE


func _try_skill(enemy: ShooterEnemy, distance: float, sight: bool, after_attack := false) -> bool:
	var dash_ready := (enemy.kind == ShooterEnemy.Kind.MELEE and _dash_cooldown == 0.0
		and _eligible(parameters.dash, distance, sight))
	var try_dash := dash_ready and (after_attack or not _dash_was_ready)
	_dash_was_ready = dash_ready
	if try_dash and _roll(parameters.dash.chance):
		_begin_skill(enemy, State.DASH_CHARGE, parameters.dash.charge)
		return true
	var recolor_ready := _recolor_cooldown == 0.0 and _eligible(parameters.recolor, distance, sight)
	var try_recolor := recolor_ready and (after_attack or not _recolor_was_ready)
	_recolor_was_ready = recolor_ready
	if try_recolor and _roll(parameters.recolor.chance):
		_begin_skill(enemy, State.RECOLOR_CHARGE, parameters.recolor.charge)
		return true
	return false


func _eligible(skill: Skill, distance: float, sight: bool) -> bool:
	return (skill.enabled and distance >= skill.minimum_distance and distance <= skill.maximum_distance
		and (sight or not skill.requires_sight))


func _roll(chance: float) -> bool:
	return chance >= 100.0 or (chance > 0.0 and _rng.randf() * 100.0 < chance)


func _begin_skill(enemy: ShooterEnemy, next: State, charge: float) -> void:
	state = next
	time_left = charge
	charge_duration = charge
	enemy.velocity = Vector2.ZERO


func _tick_dash(enemy: ShooterEnemy, delta: float) -> void:
	var step := minf(_dash_remaining, parameters.dash_speed * delta)
	var origin := enemy.global_position
	var impact := enemy.move_and_collide(enemy.facing * step)
	if not origin.is_equal_approx(enemy.global_position):
		enemy.dash_traveled.emit(origin, enemy.global_position)
	_dash_remaining = maxf(0.0, _dash_remaining - step)
	if impact == null and _dash_remaining > 0.0:
		return
	state = State.STUN
	time_left = parameters.dash_stun
	if impact != null and impact.get_collider() == enemy.target:
		enemy.target.receive_attack(parameters.dash_damage, _dash_color, enemy.facing)
		enemy.target.colored_knockback(enemy.facing * parameters.dash_knockback, 0.0, _dash_color)


func reacting() -> bool:
	return rush_left > 0.0 or cover_left > 0.0


## 被击退、停顿结束后调用。打断蓄力和前摇：近战按概率反扑，远程按概率找掩体。
func on_knocked_back(enemy: ShooterEnemy, distance: float) -> void:
	if distance < parameters.react_min_knockback or not is_instance_valid(enemy.target):
		return
	if enemy.kind == ShooterEnemy.Kind.MELEE:
		if not _roll(parameters.rush_chance):
			return
		_interrupt(enemy)
		rush_left = parameters.rush_time
		cover_left = 0.0
		state = State.RUSH
		return
	if not _roll(parameters.cover_chance):
		return
	var point := enemy.arena.find_cover(enemy.global_position, enemy.target.global_position,
		parameters.cover_distance)
	if not point.is_finite():
		return
	_interrupt(enemy)
	_cover_point = point
	_cover_check = 0.5
	cover_left = parameters.cover_time
	rush_left = 0.0
	state = State.COVER


func _interrupt(enemy: ShooterEnemy) -> void:
	enemy._windup_left = 0.0
	if state in [State.DASH_CHARGE, State.DASH, State.STUN]:
		_dash_cooldown = parameters.dash.cooldown
	if state in [State.DASH_CHARGE, State.DASH, State.STUN, State.RECOLOR_CHARGE]:
		charge_duration = 0.0
		time_left = 0.0


## 反扑：按倍率移速冲向玩家，进入攻击距离或超时后交回原有逻辑。返回 true 表示这一帧已处理。
func _tick_rush(enemy: ShooterEnemy, delta: float) -> bool:
	rush_left = maxf(0.0, rush_left - delta)
	var goal := enemy.target.global_position
	if rush_left == 0.0 or enemy.global_position.distance_to(goal) <= enemy.attack_range * 0.8:
		rush_left = 0.0
		state = State.CHASE
		return false
	state = State.RUSH
	var origin := enemy.global_position
	enemy._move_toward(goal, parameters.rush_speed_scale)
	if not origin.is_equal_approx(enemy.global_position):
		enemy.dash_traveled.emit(origin, enemy.global_position)
	return true


## 找掩体：走到玩家看不到的位置并停在那里，期间不射击。被玩家看到时换一个掩体，找不到就结束躲藏。
func _tick_cover(enemy: ShooterEnemy, delta: float) -> bool:
	cover_left = maxf(0.0, cover_left - delta)
	_cover_check = maxf(0.0, _cover_check - delta)
	var threat := enemy.target.global_position
	if cover_left > 0.0 and _cover_check == 0.0:
		_cover_check = 0.5
		if not enemy.arena.is_hidden(_cover_point, threat):
			var point := enemy.arena.find_cover(enemy.global_position, threat, parameters.cover_distance)
			if point.is_finite():
				_cover_point = point
			else:
				cover_left = 0.0
	if cover_left == 0.0:
		state = State.CHASE
		return false
	state = State.COVER
	if enemy.global_position.distance_to(_cover_point) > 6.0:
		enemy._move_toward(_cover_point)
	else:
		enemy.velocity = Vector2.ZERO
		var look := threat - enemy.global_position
		if not look.is_zero_approx():
			enemy.facing = look.normalized()
	return true


func _enter_wander(position: Vector2) -> void:
	state = State.WANDER
	_wander_center = position
	_wander_goal = position
	time_left = 0.0
	_lost_time = 0.0
	_dash_was_ready = false
	_recolor_was_ready = false


func _tick_wander(enemy: ShooterEnemy) -> void:
	var origin := enemy.global_position
	if time_left == 0.0 or origin.distance_squared_to(_wander_goal) <= 25.0:
		_wander_goal = origin
		for attempt in range(10):
			var point := _wander_center + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf() * parameters.wander_radius
			if not ShooterArena.FIELD.grow(-ShooterArena.CLEARANCE).has_point(point):
				continue
			if enemy.arena.has_open_route(origin, point):
				_wander_goal = point
				break
			var path := enemy.arena.route_to(origin, point)
			if path.is_empty() or path[-1].distance_squared_to(_wander_center) > parameters.wander_radius ** 2:
				continue
			_wander_goal = path[-1]
			break
		time_left = parameters.wander_interval
	if not origin.is_equal_approx(_wander_goal):
		enemy._move_toward(_wander_goal)
