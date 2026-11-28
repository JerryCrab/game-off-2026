class_name ShooterRogueBossBubble
extends ShooterFighter

const HUE := ShooterColor.Hue.BLUE
const RADIUS := ShooterEnemyBodyFrames.BUBBLE_RADIUS
const BURST_RADIUS := 26.0
const BURST_DURATION := 0.17
var target: ShooterPlayer
var duration: float
var damage: float
var hue := HUE
var splash_duration := 0.0
var _burst_left := 0.0


func _ready() -> void:
	collision_layer = ShooterArena.ENEMY
	collision_mask = ShooterArena.WORLD | ShooterArena.PLAYER
	combat_color = hue
	pigment_experiment = true
	add_to_group(&"shooter_enemies")
	died.connect(queue_free)
	super._ready()
	var shape := (get_child(0) as CollisionShape2D).shape as CircleShape2D
	shape.radius = RADIUS


func _process(delta: float) -> void:
	if health > 0.0 and _burst_left == 0.0:
		advance_body_animation(delta)


func _physics_process(delta: float) -> void:
	if target.health <= 0.0:
		return
	if _burst_left > 0.0:
		_burst_left -= delta
		queue_redraw()
		if _burst_left <= 0.0:
			queue_free()
		return
	duration -= delta
	var direction := global_position.direction_to(target.global_position)
	var impact := move_and_collide(direction * move_speed * delta)
	if duration <= 0.0 or (impact != null and impact.get_collider() == target):
		_burst_left = BURST_DURATION
		collision_layer = 0
		remove_from_group(&"shooter_enemies")
		if global_position.distance_to(target.global_position) <= BURST_RADIUS + BODY_RADIUS:
			target.receive_splash_attack(damage, hue, direction, splash_duration)
	tick_feedback(delta)


func _draw() -> void:
	var tint := ShooterColor.PALETTE[hue]
	if _burst_left > 0.0:
		var progress := 1.0 - _burst_left / BURST_DURATION
		draw_circle(Vector2.ZERO, lerpf(RADIUS, BURST_RADIUS, progress), Color(tint, 1.0 - progress), false, 2, true)
		return
	var frame := ShooterEnemyBodyFrames.get_frame(ShooterEnemyBodyFrames.Shape.BUBBLE, body_frame(ShooterEnemyBodyFrames.SMALL_FRAMES))
	draw_mesh(frame.fill, null, Transform2D.IDENTITY, Color(tint, 0.28))
	draw_polyline(frame.outline, Color.WHITE if hit_flash > 0.0 else tint, 2.5, true)
	draw_circle(Vector2(-4, -4), 2.5, Color(tint.lightened(0.55)), true, -1.0, true)
