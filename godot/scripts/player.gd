class_name ShooterPlayer
extends ShooterFighter

const SWING_TIME := 0.15
const MELEE_HALF_ANGLE := PI * 0.30

@export_range(1, 1000, 1) var shot_damage := 22
@export_range(0.05, 5.0, 0.01) var shot_interval := 0.22
@export_range(1, 1000, 1) var melee_damage := 40
@export_range(0.05, 5.0, 0.01) var melee_interval := 0.48
@export_range(32.0, 160.0) var melee_range := 76.0

var tuning := ShooterTuning.new()
var arena: ShooterArena
var _shot_cooldown := 0.0
var _melee_cooldown := 0.0
var _swing_left := 0.0
var _swing_direction := Vector2.RIGHT
var _swing_color := ShooterColor.Hue.WHITE
var _aim_position: Vector2
var _wait_for_shoot_release := false
var _wait_for_melee_release := false


func _ready() -> void:
	super._ready()
	_aim_position = get_global_mouse_position()


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_aim_position = get_canvas_transform().affine_inverse() * event.position


func resume_input() -> void:
	_aim_position = get_global_mouse_position()
	_wait_for_shoot_release = Input.is_action_pressed("shoot")
	_wait_for_melee_release = Input.is_action_pressed("melee")


func _physics_process(delta: float) -> void:
	_shot_cooldown = maxf(0.0, _shot_cooldown - delta)
	_melee_cooldown = maxf(0.0, _melee_cooldown - delta)
	_swing_left = maxf(0.0, _swing_left - delta)
	velocity = Input.get_vector("move_left", "move_right", "move_up", "move_down") * move_speed
	move_and_slide()
	if arena != null:
		combat_color = arena.color_at(global_position, combat_color)
	var aim := global_position.direction_to(_aim_position)
	if not aim.is_zero_approx():
		facing = aim
	var shooting := Input.is_action_pressed("shoot")
	_wait_for_shoot_release = _wait_for_shoot_release and shooting
	_wait_for_melee_release = _wait_for_melee_release and Input.is_action_pressed("melee")
	if not _wait_for_melee_release and Input.is_action_just_pressed("melee") and _melee_cooldown == 0.0:
		_swing()
	elif shooting and not _wait_for_shoot_release and _shot_cooldown == 0.0:
		_shot_cooldown = shot_interval
		var damage := ShooterTuning.scaled_stat(shot_damage, tuning.player_shot_damage)
		projectile_requested.emit(global_position, facing, true, damage, combat_color)
	tick_feedback(delta)


func _swing() -> void:
	_melee_cooldown = melee_interval
	_swing_left = SWING_TIME
	_swing_direction = facing
	_swing_color = combat_color
	var damage := ShooterTuning.scaled_stat(melee_damage, tuning.player_melee_damage)
	for node in get_tree().get_nodes_in_group(&"shooter_enemies"):
		var enemy := node as ShooterFighter
		var offset := enemy.global_position - global_position
		if offset.length_squared() > melee_range * melee_range:
			continue
		if absf(facing.angle_to(offset)) > MELEE_HALF_ANGLE:
			continue
		if has_clear_shot(enemy.global_position):
			enemy.receive_attack(damage, _swing_color)


func _draw() -> void:
	if _swing_left > 0.0:
		var swing_tint := ShooterColor.PALETTE[_swing_color]
		var angle := _swing_direction.angle()
		var arc := PackedVector2Array([Vector2.ZERO])
		for step in range(25):
			var arc_angle := angle + lerpf(-MELEE_HALF_ANGLE, MELEE_HALF_ANGLE, step / 24.0)
			arc.append(Vector2.from_angle(arc_angle) * melee_range)
		draw_colored_polygon(arc, Color(swing_tint, 0.20 * _swing_left / SWING_TIME))
		draw_arc(Vector2.ZERO, melee_range, angle - MELEE_HALF_ANGLE,
			angle + MELEE_HALF_ANGLE, 24, swing_tint, 2.0, true)
	var tint := ShooterColor.PALETTE[combat_color]
	var color := Color("#ffcc8e") if hit_flash > 0.0 else tint
	draw_circle(Vector2.ZERO, BODY_RADIUS, color, true, -1.0, true)
	draw_circle(Vector2.ZERO, BODY_RADIUS, tint.lightened(0.4), false, 2.0, true)
	draw_line(facing * 8.0, facing * 23.0, tint, 4.0, true)
	draw_immunity_feedback()
