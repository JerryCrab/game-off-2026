class_name ShooterFighter
extends CharacterBody2D

signal health_changed(current: float, maximum: int)
signal died
signal damaged
signal attack_received(amount: float, attack_color: ShooterColor.Hue)
signal color_changed(hue: ShooterColor.Hue)
signal projectile_requested(
	origin: Vector2, direction: Vector2, from_player: bool, damage: float, attack_color: ShooterColor.Hue
)

const BODY_RADIUS := ShooterArena.BODY_RADIUS
const HIT_FLASH_TIME := 0.12
const IMMUNE_FLASH_TIME := 0.32
const BRACE_FLASH_TIME := 0.45

var _fighter_state := ShooterFighterState.new()

@export_range(1, 1000, 1) var max_health: int:
	get: return _fighter_state.max_health
	set(value): _fighter_state.max_health = value
@export_range(1.0, 1000.0) var move_speed: float:
	get: return _fighter_state.move_speed
	set(value): _fighter_state.move_speed = value

var health: float:
	get: return _fighter_state.health
	set(value): _fighter_state.health = value
var pigment_experiment := false
var experiment_settings: ShooterExperimentSettings:
	get: return _fighter_state.experiment_settings
	set(value): _fighter_state.experiment_settings = value
var body_animation_fps := ShooterEnemyBodyFrames.SMALL_FPS
var _body_frame_time := 0.0
var _body_frame_tick := 0
var hit_flash := 0.0
var immune_flash := 0.0
var brace_flash := 0.0
## 最后一次打中自己的颜色，用来判断是不是克制击杀。
var last_attack_color := ShooterColor.Hue.WHITE
## 被克制色打掉的生命，按攻击颜色累计（颜色 → 伤害）。肉鸽测试在敌人死亡时按它返还颜料。
var counter_dealt: Dictionary = {}
## 玩家「克制伤害」能力的加成，加在玩家打敌人时的克制倍率上（敌人打玩家不加）。由玩家在能力变化时设置。
static var player_counter_bonus := 0.0
## Boss 召唤的小怪和泡泡：任何武器、任何颜色打中一下就死（v0.6.45 策划定的）。
var one_hit := false
var facing := Vector2.RIGHT
var combat_color: ShooterColor.Hue:
	get: return _fighter_state.combat_color
	set(value):
		if combat_color == value:
			return
		_fighter_state.combat_color = value
		color_changed.emit(value)
		queue_redraw()


func _ready() -> void:
	health = max_health
	z_index = 2
	var collider := CollisionShape2D.new()
	var shape := CircleShape2D.new()
	shape.radius = BODY_RADIUS
	collider.shape = shape
	add_child(collider)


func advance_body_animation(delta: float) -> void:
	_body_frame_time += delta * body_animation_fps
	var elapsed_frames := floori(_body_frame_time)
	if elapsed_frames > 0:
		_body_frame_time -= elapsed_frames
		_body_frame_tick += elapsed_frames
		queue_redraw()


func step_body_animation() -> void:
	_body_frame_time = 0.0
	_body_frame_tick += 1
	queue_redraw()


func body_frame(count: int, phase_offset := 0) -> int:
	return posmod(_body_frame_tick + get_instance_id() + phase_offset, count)


func take_damage(amount: float) -> void:
	if health == 0 or amount <= 0:
		return
	health = maxf(0.0, health - amount)
	damaged.emit()
	hit_flash = HIT_FLASH_TIME
	queue_redraw()
	health_changed.emit(health, max_health)
	if health == 0:
		set_physics_process(false)
		collision_layer = 0
		died.emit()


## 返回实际造成的伤害（不超过剩余生命），玩家按它扣颜料。
func receive_attack(
	base_damage: float, attack_color: ShooterColor.Hue, impact_direction := Vector2.ZERO,
	_impact_position := Vector2.INF
) -> float:
	if health == 0 or base_damage < 0 or (base_damage == 0 and not pigment_experiment):
		return 0.0
	last_attack_color = attack_color
	var amount := resolve_attack_damage(base_damage, attack_color, impact_direction)
	if one_hit:
		return _receive_one_hit(amount, attack_color)
	attack_received.emit(amount, attack_color)
	if amount == 0:
		immune_flash = IMMUNE_FLASH_TIME
		queue_redraw()
		return 0.0
	var dealt := minf(float(amount), health)
	if ShooterColor.relation(attack_color, combat_color) == ShooterColor.Relation.ADVANTAGE:
		counter_dealt[attack_color] = float(counter_dealt.get(attack_color, 0.0)) + dealt
	take_damage(amount)
	return dealt


## 一击必死：伤害数字显示剩余生命，玩家扣颜料、吸血、克制返还仍按这一下本来的伤害算。
func _receive_one_hit(amount: float, attack_color: ShooterColor.Hue) -> float:
	var dealt := minf(amount, health)
	attack_received.emit(health, attack_color)
	if dealt > 0.0 and ShooterColor.relation(attack_color, combat_color) == ShooterColor.Relation.ADVANTAGE:
		counter_dealt[attack_color] = float(counter_dealt.get(attack_color, 0.0)) + dealt
	take_damage(health)
	return dealt


func melee_hit_position(_origin: Vector2, _aim := Vector2.ZERO, _reach := 0.0) -> Vector2:
	return global_position


func damage_feedback_hue() -> ShooterColor.Hue:
	return combat_color


func defense_hue_at(_point: Vector2) -> ShooterColor.Hue:
	return combat_color


## 被推开 offset（px），并停顿 stun 秒。volley 为同一次射击的编号，stack 为击退叠加的满额颗数。
## 玩家和敌人各自实现。
func apply_knockback(_offset: Vector2, _stun := 0.0, _volley := 0, _stack := 1) -> void:
	pass


## 按颜色关系推开：攻击颜色对自己当前颜色的击退倍率同时乘在距离和停顿上。
## 倍率为 0 时推不动，头上显示「顶住」。
func colored_knockback(offset: Vector2, stun: float, attack_color: ShooterColor.Hue, volley := 0, stack := 1) -> void:
	if health <= 0.0 or (offset.length() <= 0.5 and stun <= 0.0):
		return
	var factor := knockback_factor(attack_color)
	if factor <= 0.0:
		brace_flash = BRACE_FLASH_TIME
		queue_redraw()
		return
	apply_knockback(offset * factor, stun * factor, volley, stack)


func knockback_factor(attack_color: ShooterColor.Hue) -> float:
	if experiment_settings == null:
		return 1.0
	return float(experiment_settings.knockback_multipliers[attack_color][combat_color])


func knockback_time() -> float:
	return experiment_settings.knockback_time if experiment_settings != null else 0.12


func resolve_attack_damage(base_damage: float, attack_color: ShooterColor.Hue, _impact_direction: Vector2) -> float:
	if pigment_experiment:
		if experiment_settings != null:
			return base_damage * (float(experiment_settings.damage_multipliers[attack_color][combat_color])
				+ counter_bonus_against(attack_color, combat_color))
		return ShooterColor.pigment_damage(base_damage, attack_color, combat_color)
	return ShooterColor.damage(base_damage, attack_color, combat_color)


## 敌人被玩家的克制色打中时，加上玩家「克制伤害」能力的加成。玩家自己受击不加。
func counter_bonus_against(attack_color: ShooterColor.Hue, defense: ShooterColor.Hue) -> float:
	if not self is ShooterEnemy or player_counter_bonus == 0.0:
		return 0.0
	return player_counter_bonus if ShooterColor.relation(attack_color, defense) == ShooterColor.Relation.ADVANTAGE else 0.0


func tick_feedback(delta: float) -> void:
	hit_flash = maxf(0.0, hit_flash - delta)
	immune_flash = maxf(0.0, immune_flash - delta)
	brace_flash = maxf(0.0, brace_flash - delta)
	queue_redraw()


func heal(amount: int) -> bool:
	if health == 0 or health >= max_health or amount <= 0:
		return false
	health = minf(max_health, health + amount)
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


func draw_brace_feedback() -> void:
	if brace_flash <= 0.0:
		return
	var alpha := minf(1.0, brace_flash / 0.15)
	var tint := Color(0.86, 0.9, 0.95, alpha)
	draw_string_outline(ThemeDB.fallback_font, Vector2(-32.0, -40.0), GameText.t("顶住"),
		HORIZONTAL_ALIGNMENT_CENTER, 64.0, 14, 4, Color(0.05, 0.07, 0.09, alpha))
	draw_string(ThemeDB.fallback_font, Vector2(-32.0, -40.0), GameText.t("顶住"),
		HORIZONTAL_ALIGNMENT_CENTER, 64.0, 14, tint)


func draw_immunity_feedback() -> void:
	if immune_flash <= 0.0:
		return
	var alpha := minf(1.0, immune_flash / 0.12)
	var tint := Color(ShooterColor.PALETTE[combat_color], alpha)
	draw_circle(Vector2.ZERO, BODY_RADIUS + 7.0, tint, false, 2.0, true)
	draw_string(ThemeDB.fallback_font, Vector2(-32.0, 36.0), GameText.t("免疫"),
		HORIZONTAL_ALIGNMENT_CENTER, 64.0, 14, tint)
