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


func apply_experiment_stats(settings: ShooterExperimentSettings) -> void:
	experiment_settings = settings
	var stats := settings.enemy_stats[ShooterExperimentSettings.enemy_profile(kind == Kind.RANGED, combat_color)]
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
	var attack_delta := delta if pigment_experiment else delta * tuning.enemy_attack_speed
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
		if is_zero_approx(_cooldown):
			_windup_left = windup_time
			if pigment_experiment:
				_cooldown = attack_interval
				_windup_left = minf(windup_time, attack_interval * 0.5)
			if _windup_left == 0.0:
				_attack()
	else:
		_chase()
	tick_feedback(delta)


func _attack() -> void:
	if not pigment_experiment:
		_cooldown = attack_interval
	var damage := attack_damage if pigment_experiment else ShooterTuning.scaled_stat(attack_damage, tuning.enemy_damage)
	if kind == Kind.RANGED:
		projectile_requested.emit(global_position, facing, false, damage, combat_color)
		return
	var offset := target.global_position - global_position
	var in_reach := offset.length_squared() <= attack_range * attack_range
	var in_arc := absf(facing.angle_to(offset)) <= PI / 3.0
	if in_reach and in_arc and has_clear_shot(target.global_position):
		target.receive_attack(damage, combat_color, offset.normalized())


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
	velocity = direction * move_speed
	if not pigment_experiment:
		velocity *= tuning.enemy_move_speed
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
	if health < max_health:
		draw_health_bar()
	draw_immunity_feedback()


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
