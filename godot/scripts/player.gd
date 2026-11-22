class_name ShooterPlayer
extends ShooterFighter

const SHOT_COLOR := Color("#87f7ea")
const SWING_TIME := 0.15
const MELEE_HALF_ANGLE := PI * 0.30

@export_range(1, 1000, 1) var shot_damage := 22
@export_range(0.05, 5.0, 0.01) var shot_interval := 0.22
@export_range(1, 1000, 1) var melee_damage := 40
@export_range(0.05, 5.0, 0.01) var melee_interval := 0.48
@export_range(32.0, 160.0) var melee_range := 76.0

var _shot_cooldown := 0.0
var _melee_cooldown := 0.0
var _swing_left := 0.0
var _swing_direction := Vector2.RIGHT
var _aim_position: Vector2


func _ready() -> void:
	super._ready()
	_aim_position = get_global_mouse_position()


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_aim_position = get_canvas_transform().affine_inverse() * event.position


func _physics_process(delta: float) -> void:
	_shot_cooldown = maxf(0.0, _shot_cooldown - delta)
	_melee_cooldown = maxf(0.0, _melee_cooldown - delta)
	_swing_left = maxf(0.0, _swing_left - delta)
	velocity = Input.get_vector("move_left", "move_right", "move_up", "move_down") * move_speed
	move_and_slide()
	var aim := global_position.direction_to(_aim_position)
	if not aim.is_zero_approx():
		facing = aim
	if Input.is_action_just_pressed("melee") and _melee_cooldown == 0.0:
		_swing()
	elif Input.is_action_pressed("shoot") and _shot_cooldown == 0.0:
		_shot_cooldown = shot_interval
		projectile_requested.emit(global_position, facing, true, shot_damage)
	tick_feedback(delta)


func _swing() -> void:
	_melee_cooldown = melee_interval
	_swing_left = SWING_TIME
	_swing_direction = facing
	for node in get_tree().get_nodes_in_group(&"shooter_enemies"):
		var enemy := node as ShooterFighter
		var offset := enemy.global_position - global_position
		if offset.length_squared() > melee_range * melee_range:
			continue
		if absf(facing.angle_to(offset)) > MELEE_HALF_ANGLE:
			continue
		if has_clear_shot(enemy.global_position):
			enemy.take_damage(melee_damage)


func _draw() -> void:
	if _swing_left > 0.0:
		var angle := _swing_direction.angle()
		var arc := PackedVector2Array([Vector2.ZERO])
		for step in range(25):
			var arc_angle := angle + lerpf(-MELEE_HALF_ANGLE, MELEE_HALF_ANGLE, step / 24.0)
			arc.append(Vector2.from_angle(arc_angle) * melee_range)
		draw_colored_polygon(arc, Color(0.45, 1.0, 0.88, 0.20 * _swing_left / SWING_TIME))
		draw_arc(Vector2.ZERO, melee_range, angle - MELEE_HALF_ANGLE,
			angle + MELEE_HALF_ANGLE, 24, SHOT_COLOR, 2.0, true)
	var color := Color.WHITE if hit_flash > 0.0 else Color("#43d9bf")
	draw_circle(Vector2.ZERO, BODY_RADIUS, color, true, -1.0, true)
	draw_circle(Vector2.ZERO, BODY_RADIUS, Color("#c4fff3"), false, 2.0, true)
	draw_line(facing * 8.0, facing * 23.0, SHOT_COLOR, 4.0, true)
