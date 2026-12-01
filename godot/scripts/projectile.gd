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
## 玩家子弹的发射者，命中时按实际伤害扣它的颜料。
var shooter: ShooterPlayer
## 彩虹枪的子弹：命中时才决定颜色，见 rainbow_hue。
var rainbow := false
## 命中减速（来自武器设置）。
var hit_slow := 0.0
var slow_time := 0.0
## 「爆裂弹」：命中敌人后请求分裂出三色小弹（分裂出来的不再分裂）。
signal burst_requested(at: Vector2, direction: Vector2, damage: float)
var burst := false
## 「剑气」：画成一道月牙。
var wave := false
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
	var collision_layers := ShooterArena.WORLD | targets
	if from_player:
		collision_layers |= ShooterArena.PLAYER_BARRIER
	var ray := PhysicsRayQueryParameters2D.create(global_position, destination, collision_layers)
	ray.hit_from_inside = true
	var hit := get_world_2d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():
		var fighter := hit.collider as ShooterFighter
		if fighter != null:
			if rainbow:
				combat_color = rainbow_hue(fighter.defense_hue_at(hit.position), shooter)
			var dealt := fighter.receive_attack(damage, combat_color, direction, hit.position)
			if splash_duration > 0.0 and fighter is ShooterPlayer:
				(fighter as ShooterPlayer).apply_splash(combat_color, splash_duration)
			if from_player and is_instance_valid(shooter):
				shooter.charge_pigment(combat_color, dealt)
			if knockback > 0.0 or hit_stun > 0.0:
				var share := knockback / maxi(1, knockback_stack)
				fighter.colored_knockback(direction * share, hit_stun, combat_color, volley, knockback_stack)
			if hit_slow > 0.0 and fighter.has_method("apply_slow"):
				fighter.call("apply_slow", hit_slow, slow_time)
			if burst and from_player and not fighter is ShooterPlayer:
				burst_requested.emit(hit.position, direction, damage)
		elif from_player and hit.collider is StaticBody2D:
			var vine := (hit.collider as StaticBody2D).get_parent() as ShooterRogueVineField
			if vine != null:
				vine.take_player_damage(damage, hit.position)
		queue_free()
		return
	global_position = destination
	distance_left -= distance
	_time_left -= step_time
	if _time_left <= 0.0 or distance_left <= 0.0:
		queue_free()


## 被剑旋转弹开：变成玩家方的子弹，往 new_direction 飞，能打到敌人，不扣玩家颜料。
func deflect(new_direction: Vector2) -> void:
	from_player = true
	shooter = null
	splash_duration = 0.0
	direction = new_direction.normalized()
	launch_speed = maxf(launch_speed, ENEMY_SPEED) * 1.4
	distance_left = 600.0
	_time_left = lifetime
	queue_redraw()


## 彩虹枪命中时的颜色：目标是彩色且玩家还有克制它的颜料时用克制色，否则用白色。
static func rainbow_hue(target: ShooterColor.Hue, player: ShooterPlayer) -> ShooterColor.Hue:
	if target not in ShooterColor.PIGMENTS:
		return ShooterColor.Hue.WHITE
	for hue: ShooterColor.Hue in ShooterColor.PIGMENTS:
		if ShooterColor.relation(hue, target) == ShooterColor.Relation.ADVANTAGE:
			if not is_instance_valid(player) or player.pigment_amount(hue) > 0.0:
				return hue
	return ShooterColor.Hue.WHITE


func _draw() -> void:
	var color := ShooterColor.PALETTE[combat_color]
	if wave:
		var angle := direction.angle()
		draw_arc(Vector2.ZERO, 22.0, angle - 1.1, angle + 1.1, 18, Color(color.lightened(0.3), 0.95), 5.0, true)
		draw_arc(Vector2.ZERO, 16.0, angle - 0.9, angle + 0.9, 14, Color(color, 0.5), 3.0, true)
		return
	if rainbow:
		for index in range(3):
			var tint := ShooterColor.PALETTE[ShooterColor.PIGMENTS[index]]
			ShooterVfx.shot_trace(self, -direction * (5.0 + index * 7.0), Vector2(8, 11),
				direction.angle(), Color(tint, 0.88))
			draw_line(-direction * (4.0 * index + 4.0), -direction * 4.0 * index,
				ShooterColor.PALETTE[ShooterColor.PIGMENTS[index]], 3.0, true)
		return
	var length := 26.0 if from_player else 17.0
	var tint := color.lightened(0.27) if combat_color == ShooterColor.Hue.BLACK else color
	ShooterVfx.shot_trace(self, -direction * length * 0.58, Vector2(8.0 if from_player else 17.0, length),
		direction.angle(), Color(tint, 0.93 if from_player else 0.70))
	if from_player:
		draw_line(-direction * 7.0, Vector2.ZERO, color, 2.4, true)
	else:
		draw_circle(Vector2.ZERO, 5.0, color, true, -1.0, true)
		draw_circle(Vector2.ZERO, 2.0, Color("#fff0dd"), true, -1.0, true)
