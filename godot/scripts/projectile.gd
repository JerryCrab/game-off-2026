class_name ShooterProjectile
extends Node2D

const PLAYER_SPEED := 780.0
const ENEMY_SPEED := 340.0
const LIFETIME := 2.5

var direction: Vector2
var from_player: bool
var damage: float
var combat_color := ShooterColor.Hue.WHITE
var launch_speed := 0.0
var distance_left := INF
var lifetime := LIFETIME
## 命中时的击退距离（px）和停顿秒数。玩家子弹来自武器设置，敌人子弹来自敌人类型。
var knockback := 0.0
var hit_stun := 0.0
var splash_duration := 0.0
## 同一次射击的子弹共用一个编号，击退按命中颗数叠加，最多 knockback_stack 颗。
var volley := 0
var knockback_stack := 1
var _time_left: float


func _ready() -> void:
	_time_left = lifetime
	z_index = 1
	process_physics_priority = 20
	add_to_group(&"shooter_projectiles")


func _physics_process(delta: float) -> void:
	var step_time := minf(delta, _time_left)
	var speed := launch_speed
	if speed <= 0.0:
		speed = PLAYER_SPEED if from_player else ENEMY_SPEED
	var distance := minf(distance_left, speed * step_time)
	var destination := global_position + direction * distance
	var targets := ShooterArena.ENEMY if from_player else ShooterArena.PLAYER
	var ray := PhysicsRayQueryParameters2D.create(
		global_position, destination, ShooterArena.WORLD | targets)
	ray.hit_from_inside = true
	var hit := get_world_2d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():
		var fighter := hit.collider as ShooterFighter
		if fighter != null:
			if splash_duration > 0.0 and fighter is ShooterPlayer:
				(fighter as ShooterPlayer).receive_splash_attack(damage, combat_color, direction, splash_duration)
			else:
				fighter.receive_attack(damage, combat_color, direction, hit.position)
			if knockback > 0.0 or hit_stun > 0.0:
				var share := knockback / maxi(1, knockback_stack)
				fighter.colored_knockback(direction * share, hit_stun, combat_color, volley, knockback_stack)
		queue_free()
		return
	global_position = destination
	distance_left -= distance
	_time_left -= step_time
	if _time_left <= 0.0 or distance_left <= 0.0:
		queue_free()


func _draw() -> void:
	var color := ShooterColor.PALETTE[combat_color]
	if from_player:
		draw_line(-direction * 11.0, Vector2.ZERO, color, 3.0, true)
	else:
		draw_circle(Vector2.ZERO, 5.0, color, true, -1.0, true)
		draw_circle(Vector2.ZERO, 2.0, Color("#fff0dd"), true, -1.0, true)
