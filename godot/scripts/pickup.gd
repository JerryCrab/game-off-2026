class_name ShooterPickup
extends Node2D

signal coins_collected(amount: int)

enum Kind { HEALTH, COIN, PIGMENT, PIGMENT_BARREL }

const PICKUP_RADIUS := 24.0
const BACKGROUND := Color("#17252c")
const HEALTH_COLOR := Color("#7bf0be")
const COIN_COLOR := Color("#ffd269")
## 吸收动画：原地鼓起一下，然后加速飞向玩家，带一小段拖尾。
const ATTRACT_LIFT_TIME := 0.25
const ATTRACT_START_SPEED := 160.0
const ATTRACT_ACCELERATION := 2600.0
const ATTRACT_TRAIL_POINTS := 7

var kind: Kind
var amount: int
var heal_amount := 0
var player: ShooterPlayer
var pigment_color := ShooterColor.Hue.RED
## 吸附半径：掉落物离玩家这么近且用得上时自动飞过去。肉鸽测试设置，0 为关闭。
static var magnet_radius := 0.0
var _attract_lift := true
var _attract_delay := -1.0
var _attract_time := 0.0
var _attract_speed := 0.0
var _attract_trail := PackedVector2Array()


func _ready() -> void:
	z_index = 1
	process_physics_priority = 30


## 开始吸向玩家：等 delay 秒后起飞。飞到玩家身上时无论槽满没满都会被吸收。
func attract(delay: float, lift := true) -> void:
	_attract_lift = lift
	_attract_delay = maxf(0.0, delay)
	_attract_time = 0.0
	_attract_speed = ATTRACT_START_SPEED
	z_index = 3
	set_physics_process(true)


func is_attracting() -> bool:
	return _attract_delay >= 0.0


func _physics_process(delta: float) -> void:
	if not is_instance_valid(player) or player.health <= 0:
		return
	if is_attracting():
		_tick_attract(delta)
		return
	if magnet_radius > 0.0 and _is_useful() \
			and global_position.distance_squared_to(player.global_position) <= magnet_radius * magnet_radius:
		attract(0.0, false)
		return
	if global_position.distance_squared_to(player.global_position) > PICKUP_RADIUS * PICKUP_RADIUS:
		return
	match kind:
		Kind.HEALTH:
			if not player.heal(amount):
				return
		Kind.COIN:
			coins_collected.emit(amount)
		Kind.PIGMENT:
			var restored := player.restore_pigment(pigment_color, amount)
			var healed := player.heal(heal_amount)
			if not restored and not healed:
				return
		Kind.PIGMENT_BARREL:
			if not player.restore_pigment(pigment_color, amount):
				return
	set_physics_process(false)
	queue_free()


func _tick_attract(delta: float) -> void:
	if _attract_delay > 0.0:
		_attract_delay = maxf(0.0, _attract_delay - delta)
		return
	_attract_time += delta
	if _attract_lift and _attract_time < ATTRACT_LIFT_TIME:
		scale = Vector2.ONE * (1.0 + 0.4 * sin(_attract_time / ATTRACT_LIFT_TIME * PI))
		queue_redraw()
		return
	scale = Vector2.ONE
	_attract_speed += ATTRACT_ACCELERATION * delta
	var offset := player.global_position - global_position
	var step := _attract_speed * delta
	_attract_trail.insert(0, global_position)
	if _attract_trail.size() > ATTRACT_TRAIL_POINTS:
		_attract_trail.resize(ATTRACT_TRAIL_POINTS)
	if offset.length() <= maxf(step, 8.0):
		_absorb()
		return
	global_position += offset.normalized() * step
	queue_redraw()


func _is_useful() -> bool:
	match kind:
		Kind.HEALTH:
			return player.health < player.max_health
		Kind.PIGMENT:
			return player.pigment_amount(pigment_color) < player.pigment_limit(pigment_color) \
				or (heal_amount > 0 and player.health < player.max_health)
		Kind.PIGMENT_BARREL:
			return player.pigment_amount(pigment_color) < player.pigment_limit(pigment_color)
	return true


func _absorb() -> void:
	match kind:
		Kind.HEALTH:
			player.heal(amount)
		Kind.COIN:
			coins_collected.emit(amount)
		Kind.PIGMENT:
			player.restore_pigment(pigment_color, amount)
			player.heal(heal_amount)
		Kind.PIGMENT_BARREL:
			player.restore_pigment(pigment_color, amount)
	player.absorb_flash(pigment_color if kind in [Kind.PIGMENT, Kind.PIGMENT_BARREL] else ShooterColor.Hue.WHITE)
	set_physics_process(false)
	queue_free()


func _draw() -> void:
	var tint := ShooterColor.PALETTE[pigment_color]
	if is_attracting():
		for index in range(_attract_trail.size() - 1):
			var fade := 1.0 - float(index) / ATTRACT_TRAIL_POINTS
			draw_line(to_local(_attract_trail[index]), to_local(_attract_trail[index + 1]),
				Color(tint, 0.55 * fade), 5.0 * fade + 1.0, true)
		if _attract_lift and _attract_delay == 0.0 and _attract_time < ATTRACT_LIFT_TIME:
			var glow := sin(_attract_time / ATTRACT_LIFT_TIME * PI)
			draw_circle(Vector2.ZERO, 17.0, Color(tint, 0.5 * glow), false, 2.0, true)
	match kind:
		Kind.HEALTH:
			draw_rect(Rect2(-11, -11, 22, 22), BACKGROUND)
			draw_rect(Rect2(-11, -11, 22, 22), HEALTH_COLOR, false, 2.0)
			draw_rect(Rect2(-6, -2, 12, 4), HEALTH_COLOR)
			draw_rect(Rect2(-2, -6, 4, 12), HEALTH_COLOR)
		Kind.COIN:
			draw_circle(Vector2.ZERO, 10.0, BACKGROUND, true, -1.0, true)
			draw_circle(Vector2.ZERO, 9.0, COIN_COLOR, false, 2.0, true)
			draw_line(Vector2(0, -4), Vector2(0, 4), COIN_COLOR, 3.0, true)
		Kind.PIGMENT:
			draw_colored_polygon(PackedVector2Array([
				Vector2(0, -9), Vector2(7, 2), Vector2(0, 8), Vector2(-7, 2),
			]), tint)
		Kind.PIGMENT_BARREL:
			var bounds := Rect2(-12, -14, 24, 28)
			draw_rect(bounds, tint.darkened(0.6))
			draw_rect(bounds, tint, false, 2.0)
			draw_rect(Rect2(-12, -4, 24, 8), tint)
