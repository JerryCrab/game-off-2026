class_name ShooterEnemy
extends ShooterFighter

enum Kind { MELEE, RANGED }

signal dash_traveled(origin: Vector2, destination: Vector2)
signal recolor_completed(origin: Vector2, hue: ShooterColor.Hue)

const ROUTE_INTERVAL := 0.28
const MAX_BODY_PUSH_CHAIN := 8
const ATTACK_PROGRESS_TINT := Color("#f8e6c5")
const DASH_PROGRESS_TINT := Color("#ffb369")
const RECOLOR_PROGRESS_TINT := Color("#dbc4fb")

@export var kind: Kind = Kind.MELEE
@export_range(1, 1000, 1) var attack_damage := 15
@export_range(0.1, 5.0, 0.01) var attack_interval := 0.95
@export_range(0.1, 2.0, 0.01) var windup_time := 0.30
@export_range(30.0, 1000.0) var attack_range := 48.0

## 每次远程攻击射出的子弹数，大于 1 时在 spread_degrees 内均匀散开。
var spread_shots := 1
var spread_degrees := 0.0
## 近战命中后把玩家染成自己的颜色并锁定换色的秒数，0 为不溅色。
var splash_duration := 0.0
## 精英在身体外画一圈虚线。
var elite := false
## 普通攻击命中玩家时把玩家推开的距离（px），远程攻击由子弹带上。
var attack_knockback := 0.0
## 受玩家击退和停顿的倍率，精英更小，0 为不受影响。
var knockback_scale := 1.0
var target: ShooterPlayer
var arena: ShooterArena
var tuning := ShooterTuning.new()
var behavior: ShooterEnemyBehavior
var _stats_profile: ShooterExperimentSettings.Profile
var _base_health: int
var _cooldown := 0.0
var _windup_left := 0.0
var _windup_duration := 0.0
var _route_left := 0.0
var _route := PackedVector2Array()
var _waypoint := 0
var _body_push_frame := -1
var _body_push_direction := Vector2.ZERO
var _knock_velocity := Vector2.ZERO
var _knock_left := 0.0
var _stun_left := 0.0
var _knock_total := 0.0
var _volley := 0
var _volley_hits := 0


func apply_experiment_stats(settings: ShooterExperimentSettings) -> void:
	var ranged := kind == Kind.RANGED
	if experiment_settings == null:
		_stats_profile = ShooterExperimentSettings.enemy_profile(ranged, combat_color)
		behavior = ShooterEnemyBehavior.new(settings.behavior_preset(ranged, combat_color),
			settings.behavior_parameters, position)
	else:
		behavior.apply_parameters(settings.behavior_parameters)
	experiment_settings = settings
	var stats := settings.enemy_stats[_stats_profile]
	if stats.health != max_health:
		health *= float(stats.health) / max_health
		max_health = stats.health
		if is_node_ready():
			health_changed.emit(health, max_health)
			queue_redraw()
	move_speed = stats.speed
	attack_damage = stats.damage
	attack_interval = stats.interval
	windup_time = settings.enemy_windups[kind]
	attack_range = settings.enemy_ranges[kind]


func _ready() -> void:
	_base_health = max_health
	if not pigment_experiment:
		max_health = ShooterTuning.scaled_stat(_base_health, tuning.enemy_health)
	super._ready()


func update_max_health() -> void:
	var new_max := ShooterTuning.scaled_stat(_base_health, tuning.enemy_health)
	if new_max == max_health or health == 0:
		return
	health = ShooterTuning.scaled_stat(roundi(health), float(new_max) / max_health)
	max_health = new_max
	health_changed.emit(health, max_health)
	queue_redraw()


func _physics_process(delta: float) -> void:
	if not is_instance_valid(target) or target.health == 0:
		return
	if _knock_left > 0.0 or _stun_left > 0.0:
		_tick_knockback(delta)
		tick_feedback(delta)
		if _knock_left == 0.0 and _stun_left == 0.0:
			if behavior != null:
				behavior.on_knocked_back(self, _knock_total)
			_knock_total = 0.0
		return
	_route_left = maxf(0.0, _route_left - delta)
	if _slow_left > 0.0:
		_slow_left = maxf(0.0, _slow_left - delta)
		queue_redraw()
	if behavior != null:
		_cooldown = maxf(0.0, _cooldown - delta)
		behavior.tick(self, delta)
	else:
		_tick_legacy_attack(delta * tuning.enemy_attack_speed)
	tick_feedback(delta)


## 拥挤时从队尾开始让位。沿用物理碰撞，体积推挤不会触发受击、硬直或反扑。
func yield_to_player(motion: Vector2, chain_left := MAX_BODY_PUSH_CHAIN) -> void:
	if health <= 0.0 or motion.is_zero_approx():
		return
	if chain_left > 1:
		var hit := move_and_collide(motion, true)
		if hit != null and motion.dot(hit.get_normal()) < 0.0:
			var next := hit.get_collider() as ShooterEnemy
			if next != null:
				next.yield_to_player(hit.get_remainder(), chain_left - 1)
	_body_push_frame = Engine.get_physics_frames()
	_body_push_direction = motion.normalized()
	move_and_collide(motion)


## 被击退时在 knockback_time 内走完位移；停顿期间不移动，攻击前摇、技能和冷却都暂停。
## 同一次射击（volley 相同）的子弹按命中颗数叠加，最多 stack 颗；其余情况取最大的一次。
func apply_knockback(offset: Vector2, stun := 0.0, volley := 0, stack := 1) -> void:
	if health <= 0.0 or knockback_scale <= 0.0:
		return
	offset *= knockback_scale
	var remaining := _knock_velocity * _knock_left
	if volley != 0 and volley == _volley:
		if _volley_hits < stack:
			_volley_hits += 1
			_push(remaining + offset)
			_knock_total += offset.length()
	else:
		_volley = volley
		_volley_hits = 1
		if offset.length() > 0.5 and offset.length() >= remaining.length():
			_push(offset)
			_knock_total = maxf(_knock_total, offset.length())
	_stun_left = maxf(_stun_left, stun * knockback_scale)
	queue_redraw()


func _push(offset: Vector2) -> void:
	var duration := knockback_time()
	if duration <= 0.0:
		move_and_collide(offset)
		_knock_velocity = Vector2.ZERO
		_knock_left = 0.0
	else:
		_knock_velocity = offset / duration
		_knock_left = duration


func _tick_knockback(delta: float) -> void:
	velocity = Vector2.ZERO
	if _knock_left > 0.0:
		var step := minf(delta, _knock_left)
		_knock_left = maxf(0.0, _knock_left - delta)
		if move_and_collide(_knock_velocity * step) != null:
			_knock_left = 0.0
	_stun_left = maxf(0.0, _stun_left - delta)


func _tick_legacy_attack(attack_delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - attack_delta)
	var offset := target.global_position - global_position
	if _windup_left > 0.0:
		_windup_left = maxf(0.0, _windup_left - attack_delta)
		if _windup_left == 0.0:
			_attack()
	elif offset.length_squared() <= attack_range * attack_range and has_clear_shot(target.global_position):
		velocity = Vector2.ZERO
		facing = offset.normalized()
		if is_zero_approx(_cooldown):
			_begin_attack_windup(windup_time)
			if _windup_left == 0.0:
				_attack()
	else:
		_move_toward(target.global_position)


func _begin_attack_windup(duration: float) -> void:
	_windup_duration = duration
	_windup_left = duration


func _finish_recolor(hue: ShooterColor.Hue) -> void:
	if combat_color == hue:
		return
	combat_color = hue
	recolor_completed.emit(global_position, hue)


func _attack() -> void:
	if not pigment_experiment:
		_cooldown = attack_interval
	var damage := attack_damage if pigment_experiment else ShooterTuning.scaled_stat(attack_damage, tuning.enemy_damage)
	if kind == Kind.RANGED:
		if spread_shots <= 1:
			projectile_requested.emit(global_position, facing, false, damage, combat_color)
			return
		var half_spread := deg_to_rad(spread_degrees) * 0.5
		for index in range(spread_shots):
			var angle := lerpf(-half_spread, half_spread, float(index) / (spread_shots - 1))
			projectile_requested.emit(global_position, facing.rotated(angle), false, damage, combat_color)
		return
	var offset := target.global_position - global_position
	var in_reach := offset.length_squared() <= attack_range * attack_range
	var in_arc := absf(facing.angle_to(offset)) <= PI / 3.0
	if in_reach and in_arc and has_clear_shot(target.global_position):
		target.receive_attack(damage, combat_color, offset.normalized())
		if attack_knockback > 0.0:
			target.colored_knockback(offset.normalized() * attack_knockback, 0.0, combat_color)
		if splash_duration > 0.0 and target.health > 0.0:
			target.apply_splash(combat_color, splash_duration)


## 减速：剩余秒数和移速降低比例。被武器命中时刷新为较强的一次。
var _slow_left := 0.0
var _slow_amount := 0.0


func apply_slow(amount: float, seconds: float) -> void:
	if amount <= 0.0 or seconds <= 0.0 or health <= 0.0:
		return
	_slow_amount = maxf(_slow_amount, amount) if _slow_left > 0.0 else amount
	_slow_left = maxf(_slow_left, seconds)
	queue_redraw()


func _move_toward(destination: Vector2, speed_scale := 1.0) -> void:
	if _slow_left > 0.0:
		speed_scale *= 1.0 - _slow_amount
	if not arena.has_open_route(global_position, destination):
		if _route_left == 0.0 or _waypoint == _route.size():
			_route = arena.route_to(global_position, destination)
			_waypoint = 0
			_route_left = ROUTE_INTERVAL
		while _waypoint < _route.size() and global_position.distance_to(_route[_waypoint]) <= 5.0:
			_waypoint += 1
		if _waypoint < _route.size():
			destination = _route[_waypoint]
	else:
		_route_left = 0.0
	var direction := global_position.direction_to(destination)
	if not direction.is_zero_approx():
		facing = direction
	velocity = direction * move_speed * speed_scale
	if not pigment_experiment:
		velocity *= tuning.enemy_move_speed
	# 让位当帧保留侧向移动，去掉顶回玩家的速度分量。
	if _body_push_frame == Engine.get_physics_frames() and velocity.dot(_body_push_direction) < 0.0:
		velocity = velocity.slide(_body_push_direction)
	move_and_slide()


func _draw() -> void:
	var color := ShooterColor.PALETTE[combat_color]
	if behavior != null:
		_draw_skill()
	if _windup_left > 0.0:
		if kind == Kind.RANGED:
			draw_line(facing * 18.0, facing * attack_range, Color(color, 0.40), 1.5, true)
		else:
			var angle := facing.angle()
			draw_arc(Vector2.ZERO, attack_range, angle - PI / 3.0, angle + PI / 3.0,
				24, color, 2.5, true)
	var body_color := Color.WHITE if hit_flash > 0.0 else color
	if kind == Kind.MELEE and pigment_experiment:
		var side := Vector2(-facing.y, facing.x)
		var triangle := PackedVector2Array([
			facing * 17.0, -facing * 12.0 + side * 13.0, -facing * 12.0 - side * 13.0,
		])
		draw_colored_polygon(triangle, body_color)
		triangle.append(triangle[0])
		_draw_combat_outline(triangle, Color("#a7adbd"))
	elif kind == Kind.MELEE:
		var diamond := PackedVector2Array([
			Vector2(16, 0), Vector2(0, 16), Vector2(-16, 0), Vector2(0, -16),
		])
		draw_colored_polygon(diamond, body_color)
		if combat_color == ShooterColor.Hue.BLACK:
			diamond.append(diamond[0])
			draw_polyline(diamond, Color("#a7adbd"), 2.0, true)
	else:
		draw_rect(Rect2(-12, -12, 24, 24), body_color)
		if pigment_experiment:
			_draw_combat_outline(PackedVector2Array([
				Vector2(-12, -12), Vector2(12, -12), Vector2(12, 12),
				Vector2(-12, 12), Vector2(-12, -12),
			]), Color.TRANSPARENT if combat_color != ShooterColor.Hue.BLACK else Color("#a7adbd"))
		elif combat_color == ShooterColor.Hue.BLACK:
			draw_rect(Rect2(-12, -12, 24, 24), Color("#a7adbd"), false, 2.0)
	draw_line(facing * 5.0, facing * 20.0, color.darkened(0.68), 3.0, true)
	if elite:
		var ring := color if combat_color != ShooterColor.Hue.BLACK else Color("#c9d1d9")
		for segment in range(12):
			var start := TAU * segment / 12.0
			draw_arc(Vector2.ZERO, 26.0, start, start + TAU / 24.0, 6, ring, 2.5, true)
	_draw_skill_marks()
	if _slow_left > 0.0:
		## 减速：身体外一圈浅蓝灰的虚线环，剩余时间越少越淡。
		var fade := clampf(_slow_left, 0.2, 1.0)
		for segment in range(10):
			var start := TAU * segment / 10.0
			draw_arc(Vector2.ZERO, 23.0, start, start + TAU / 20.0, 4, Color(0.75, 0.85, 1.0, 0.8 * fade), 3.0, true)
	if _stun_left > 0.0:
		draw_arc(Vector2.ZERO, 21.0, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, minf(0.8, _stun_left * 4.0)), 2.0, true)
	if health < max_health:
		draw_health_bar()
	_draw_charge_progress()
	draw_immunity_feedback()
	draw_brace_feedback()


func charge_remaining_ratio() -> float:
	if _windup_left > 0.0 and _windup_duration > 0.0:
		return clampf(_windup_left / _windup_duration, 0.0, 1.0)
	if behavior != null and behavior.charge_duration > 0.0:
		return clampf(behavior.time_left / behavior.charge_duration, 0.0, 1.0)
	return 0.0


func _draw_charge_progress() -> void:
	var remaining := charge_remaining_ratio()
	if remaining <= 0.0:
		return
	var tint := ATTACK_PROGRESS_TINT
	if behavior != null:
		match behavior.state:
			ShooterEnemyBehavior.State.DASH_CHARGE:
				tint = DASH_PROGRESS_TINT
			ShooterEnemyBehavior.State.RECOLOR_CHARGE:
				tint = RECOLOR_PROGRESS_TINT
	var track := Rect2(-20.0, -36.0, 40.0, 6.0)
	draw_rect(track.grow(2.0), Color("#0b1116"))
	draw_rect(track, tint.darkened(0.72))
	track.size.x *= remaining
	draw_rect(track, tint)


func _draw_skill() -> void:
	match behavior.state:
		ShooterEnemyBehavior.State.DASH_CHARGE:
			draw_circle(Vector2.ZERO, 22.0, Color("#ff9d49"), false, 2.0, true)
			if behavior.time_left > 0.0 and behavior.charge_duration > 0.0:
				draw_arc(Vector2.ZERO, 22.0, -PI * 0.5,
					-PI * 0.5 + TAU * charge_remaining_ratio(), 32, Color("#ffe3ac"), 3.0, true)
		ShooterEnemyBehavior.State.RECOLOR_CHARGE:
			var frame := clampi(floori((1.0 - charge_remaining_ratio()) * 10.0), 0, 9)
			ShooterVfx.sheet_frame(self, ShooterVfx.CHARGE, Vector2i(7, 6), frame,
				Vector2.ZERO, Vector2(63, 72), Color(0.9, 0.96, 1.0, 0.75))
			for index in range(3):
				var start := TAU * index / 3.0
				draw_arc(Vector2.ZERO, 24.0, start, start + TAU / 3.0 - 0.15, 16,
					ShooterColor.PALETTE[ShooterColor.PIGMENTS[index]], 3.0, true)
		ShooterEnemyBehavior.State.STUN:
			draw_circle(Vector2(-5.0, -21.0), 2.5, Color("#ffd578"))
			draw_circle(Vector2(5.0, -21.0), 2.5, Color("#ffd578"))


## 带技能的敌人在身体左上方常驻标记，出场就能看出它会什么：橙色双箭头为冲刺，三色点为变色。
func _draw_skill_marks() -> void:
	if behavior == null or behavior.parameters == null:
		return
	var at := Vector2(-27.0, -24.0)
	if behavior.parameters.dash.enabled and kind == Kind.MELEE:
		for offset in [0.0, 6.0]:
			draw_polyline(PackedVector2Array([
				at + Vector2(offset - 3.0, -5.0), at + Vector2(offset + 2.0, 0.0), at + Vector2(offset - 3.0, 5.0),
			]), Color("#ff9d49"), 2.5, true)
		at.x -= 14.0
	if behavior.parameters.recolor.enabled:
		for index in range(3):
			var dot := at + Vector2.from_angle(TAU * index / 3.0 - PI / 2.0) * 4.5
			draw_circle(dot, 2.6, ShooterColor.PALETTE[ShooterColor.PIGMENTS[index]], true, -1.0, true)


func _draw_combat_outline(points: PackedVector2Array, default_tint: Color) -> void:
	var relation := ShooterColor.Relation.NEUTRAL
	if is_instance_valid(target):
		relation = ShooterColor.relation(target.combat_color, combat_color)
	match relation:
		ShooterColor.Relation.ADVANTAGE:
			draw_polyline(points, Color.WHITE, 4.0, true)
		ShooterColor.Relation.DISADVANTAGE:
			draw_polyline(points, Color("#a7adbd"), 6.0, true)
			draw_polyline(points, Color.BLACK, 3.5, true)
		_:
			if default_tint.a > 0.0:
				draw_polyline(points, default_tint, 2.0, true)
