class_name ShooterFighter
extends CharacterBody2D

signal health_changed(current: int, maximum: int)
signal died
signal projectile_requested(origin: Vector2, direction: Vector2, from_player: bool, damage: int)

const BODY_RADIUS := ShooterArena.BODY_RADIUS
const HIT_FLASH_TIME := 0.12

@export_range(1, 1000, 1) var max_health := 100
@export_range(1.0, 1000.0) var move_speed := 200.0

var health: int
var hit_flash := 0.0
var facing := Vector2.RIGHT


func _ready() -> void:
	health = max_health
	z_index = 2
	var collider := CollisionShape2D.new()
	var shape := CircleShape2D.new()
	shape.radius = BODY_RADIUS
	collider.shape = shape
	add_child(collider)


func take_damage(amount: int) -> void:
	if health == 0 or amount <= 0:
		return
	health = maxi(0, health - amount)
	hit_flash = HIT_FLASH_TIME
	queue_redraw()
	health_changed.emit(health, max_health)
	if health == 0:
		set_physics_process(false)
		collision_layer = 0
		died.emit()


func tick_feedback(delta: float) -> void:
	hit_flash = maxf(0.0, hit_flash - delta)
	queue_redraw()


func heal(amount: int) -> bool:
	if health == 0 or health >= max_health or amount <= 0:
		return false
	health = mini(max_health, health + amount)
	health_changed.emit(health, max_health)
	queue_redraw()
	return true


func has_clear_shot(target: Vector2) -> bool:
	var ray := PhysicsRayQueryParameters2D.create(global_position, target, ShooterArena.WORLD)
	return get_world_2d().direct_space_state.intersect_ray(ray).is_empty()


func draw_health_bar() -> void:
	var bounds := Rect2(-19, -25, 38, 5)
	draw_rect(bounds, Color("#091318"))
	bounds.size.x *= float(health) / max_health
	draw_rect(bounds, Color("#f8e6c5"))
