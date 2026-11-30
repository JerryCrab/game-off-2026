class_name ShooterPlayerClone
extends ShooterFighter
## 稀有能力「分身」：跟在玩家身后的半透明分身。和玩家同色，同步玩家的挥砍、转剑和开枪（开枪由房间脚本同步），
## 伤害 50%，不耗颜料。生命是玩家上限的 50%，会被敌人的子弹打中，打没了就消失（能力也随之失去）。

const FOLLOW_DISTANCE := 46.0
const FOLLOW_SPEED := 9.0
const DAMAGE_SCALE := 0.5
const SLASH_TIME := 0.15

var player: ShooterPlayer
var _spin_hits: Dictionary = {}
var _spin_clock := 0.0
var _spin_angle := 0.0
var _spinning_left := 0.0
var _slash_left := 0.0
var _slash_aim := Vector2.RIGHT
var _slash_reach := 0.0
var _slash_half := 0.0
var _slash_heavy := false


func _ready() -> void:
	pigment_experiment = true
	experiment_settings = player.experiment_settings
	max_health = maxi(1, roundi(player.max_health * 0.5))
	collision_layer = ShooterArena.PLAYER
	collision_mask = ShooterArena.WORLD
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	super._ready()
	global_position = player.global_position - player.facing * FOLLOW_DISTANCE
	add_collision_exception_with(player)
	player.add_collision_exception_with(self)
	player.melee_swung.connect(_mirror_swing)
	player.spin_swept.connect(_mirror_spin)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(player) or health <= 0.0:
		return
	combat_color = player.combat_color
	facing = player.facing
	var side := player.facing.orthogonal() * 22.0
	var spot := player.global_position - player.facing * FOLLOW_DISTANCE + side
	global_position = global_position.lerp(spot, clampf(FOLLOW_SPEED * delta, 0.0, 1.0))
	_slash_left = maxf(0.0, _slash_left - delta)
	_spinning_left = maxf(0.0, _spinning_left - delta)
	_spin_clock += delta
	tick_feedback(delta)


func _mirror_swing(aim: Vector2, damage: float, hue: ShooterColor.Hue, reach: float, half_angle: float,
		melee_weapon: ShooterWeapon) -> void:
	if health <= 0.0:
		return
	player.strike_from(global_position, aim, damage * DAMAGE_SCALE, hue, reach, half_angle, melee_weapon, false)
	_slash_left = SLASH_TIME
	_slash_aim = aim
	_slash_reach = reach
	_slash_half = half_angle
	_slash_heavy = melee_weapon != null and melee_weapon.kind == ShooterWeapon.Kind.SWORD


func _mirror_spin(from: float, sweep: float) -> void:
	if health <= 0.0:
		return
	player.spin_strike_from(global_position, from, sweep, DAMAGE_SCALE, _spin_hits, _spin_clock)
	_spin_angle = from + sweep
	_spinning_left = 0.1


func _draw() -> void:
	var tint := ShooterColor.PALETTE[combat_color]
	var alpha := 0.55
	if _spinning_left > 0.0 and is_instance_valid(player):
		var reach := player.configured_weapon().reach
		var blade := Vector2.from_angle(_spin_angle)
		draw_arc(Vector2.ZERO, reach, 0.0, TAU, 40, Color(tint, 0.25), 1.5, true)
		draw_line(blade * (BODY_RADIUS + 2.0), blade * reach, Color(tint.lightened(0.35), 0.6), 4.0, true)
	if _slash_left > 0.0:
		ShooterVfx.slash(self, Vector2.ZERO, _slash_aim.angle(), _slash_reach, _slash_half, _slash_heavy,
			Color(tint, 0.6 * _slash_left / SLASH_TIME))
	var body := Color.WHITE if hit_flash > 0.0 else tint
	draw_circle(Vector2.ZERO, BODY_RADIUS, Color(body, alpha * 0.45), true, -1.0, true)
	draw_circle(Vector2.ZERO, BODY_RADIUS, Color(tint.lightened(0.4), alpha), false, 2.0, true)
	draw_line(facing * 8.0, facing * 23.0, Color(tint, alpha), 4.0, true)
	var bar := Rect2(-16, -28, 32, 4)
	draw_rect(bar, Color("#091318", 0.8))
	bar.size.x *= health / max_health
	draw_rect(bar, Color("#b9e6ff", 0.8))
	draw_immunity_feedback()
