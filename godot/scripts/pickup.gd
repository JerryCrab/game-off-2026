class_name ShooterPickup
extends Node2D

signal coins_collected(amount: int)

enum Kind { HEALTH, COIN, PIGMENT, PIGMENT_BARREL }

const PICKUP_RADIUS := 24.0
const BACKGROUND := Color("#17252c")
const HEALTH_COLOR := Color("#7bf0be")
const COIN_COLOR := Color("#ffd269")

var kind: Kind
var amount: int
var heal_amount := 0
var player: ShooterPlayer
var pigment_color := ShooterColor.Hue.RED


func _ready() -> void:
	z_index = 1
	process_physics_priority = 30


func _physics_process(_delta: float) -> void:
	if not is_instance_valid(player) or player.health <= 0:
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


func _draw() -> void:
	var tint := ShooterColor.PALETTE[pigment_color]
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
