class_name ShooterEnemy
extends ShooterFighter

enum Kind { MELEE, RANGED }

const ROUTE_INTERVAL := 0.28

@export var kind: Kind = Kind.MELEE
@export_range(1, 1000, 1) var attack_damage := 15
@export_range(0.1, 5.0, 0.01) var attack_interval := 0.95
@export_range(0.1, 2.0, 0.01) var windup_time := 0.30
@export_range(30.0, 1000.0) var attack_range := 48.0

var target: ShooterPlayer
var arena: ShooterArena
var tuning := ShooterTuning.new()
var _base_health: int
var _cooldown := 0.0
var _windup_left := 0.0
var _route_left := 0.0
var _route := PackedVector2Array()
var _waypoint := 0


func configure_pigment_stats() -> void:
	if kind == Kind.RANGED:
		max_health = 30
		attack_damage = 8
		attack_interval = 1.5
	else:
		max_health = 40
		attack_damage = 10
		attack_interval = 1.2
		match combat_color:
			ShooterColor.Hue.WHITE:
				attack_damage = 8
			ShooterColor.Hue.BLACK:
				max_health = 60
				attack_damage = 12


func _ready() -> void:
	_base_health = max_health
	max_health = ShooterTuning.scaled_stat(_base_health, tuning.enemy_health)
	super._ready()


func update_max_health() -> void:
	var new_max := ShooterTuning.scaled_stat(_base_health, tuning.enemy_health)
	if new_max == max_health or health == 0:
		return
	var health_ratio := float(new_max) / max_health
	if pigment_experiment:
		health *= health_ratio
	else:
		health = ShooterTuning.scaled_stat(roundi(health), health_ratio)
	max_health = new_max
	health_changed.emit(health, max_health)
	queue_redraw()


func _physics_process(delta: float) -> void:
	if not is_instance_valid(target) or target.health == 0:
		return
	var attack_delta := delta * tuning.enemy_attack_speed
	_cooldown = maxf(0.0, _cooldown - attack_delta)
	_route_left = maxf(0.0, _route_left - delta)
	var offset := target.global_position - global_position
	if _windup_left > 0.0:
		_windup_left = maxf(0.0, _windup_left - attack_delta)
		if _windup_left == 0.0:
			_attack()
	elif offset.length_squared() <= attack_range * attack_range and has_clear_shot(target.global_position):
		velocity = Vector2.ZERO
		facing = offset.normalized()
		if _cooldown == 0.0:
			_windup_left = windup_time
	else:
		_chase()
	tick_feedback(delta)


func _attack() -> void:
	_cooldown = attack_interval
	if pigment_experiment:
		_cooldown = maxf(0.0, attack_interval - windup_time)
	var damage := ShooterTuning.scaled_stat(attack_damage, tuning.enemy_damage)
	if kind == Kind.RANGED:
		projectile_requested.emit(global_position, facing, false, damage, combat_color)
		return
	var offset := target.global_position - global_position
	var in_reach := offset.length_squared() <= attack_range * attack_range
	var in_arc := absf(facing.angle_to(offset)) <= PI / 3.0
	if in_reach and in_arc and has_clear_shot(target.global_position):
		target.receive_attack(damage, combat_color)


func _chase() -> void:
	var destination := target.global_position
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
	velocity = direction * move_speed * tuning.enemy_move_speed
	move_and_slide()


func _draw() -> void:
	var color := ShooterColor.PALETTE[combat_color]
	if _windup_left > 0.0:
		if kind == Kind.RANGED:
			draw_line(facing * 18.0, facing * attack_range, Color(color, 0.40), 1.5, true)
		else:
			var angle := facing.angle()
			draw_arc(Vector2.ZERO, attack_range, angle - PI / 3.0, angle + PI / 3.0,
				24, color, 2.5, true)
	var body_color := Color.WHITE if hit_flash > 0.0 else color
	if kind == Kind.MELEE:
		var diamond := PackedVector2Array([
			Vector2(16, 0), Vector2(0, 16), Vector2(-16, 0), Vector2(0, -16),
		])
		draw_colored_polygon(diamond, body_color)
		if combat_color == ShooterColor.Hue.BLACK:
			diamond.append(diamond[0])
			draw_polyline(diamond, Color("#a7adbd"), 2.0, true)
	else:
		draw_rect(Rect2(-12, -12, 24, 24), body_color)
	draw_line(facing * 5.0, facing * 20.0, color.darkened(0.68), 3.0, true)
	if health < max_health:
		draw_health_bar()
	draw_immunity_feedback()
