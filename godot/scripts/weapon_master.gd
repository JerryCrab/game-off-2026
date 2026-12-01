class_name ShooterRogueWeaponMaster
extends ShooterEnemy
## 第 4.5 关的黑色精英「武器大师」：会用玩家的五种常规武器，按距离换武器打连招。
## 连招（每一步都有预警，头上写着正在用的武器）：
##   近身：小刀划一刀（命中流血）→ 回跳拉开 → 自动枪扫射
##   中距离：散弹枪轰退玩家 → 冲刺贴近 → 剑横扫（命中虚弱）
##   远距离：手枪连点，或冲刺贴近接剑
## 同一套招用完后「同招冷却」秒内不再用，按距离换备选招。玩家转剑转晕时，它倾向退开打远程。
## 招架：它的剑和玩家的剑（普通一剑或旋转）互相打中时，双方硬直 parry_stun 秒，然后朝相反方向弹开 parry_push。
## 数值在「肉鸽房间」设置的 Boss 页「武器大师」分组。

signal master_shot(origin: Vector2, direction: Vector2, damage: float, speed: float, reach: float,
	push: float, stun: float)
signal move_changed

enum Move { NONE, KNIFE, SWORD, PISTOL, SHOTGUN, AUTO, DASH, BACKFLIP, PARRY }
enum Step { REST, WINDUP, ACTIVE }

static var LABELS := {
	Move.NONE: "", Move.KNIFE: GameText.t("小刀"), Move.SWORD: GameText.t("剑"), Move.PISTOL: GameText.t("手枪"), Move.SHOTGUN: GameText.t("散弹枪"),
	Move.AUTO: GameText.t("自动枪"), Move.DASH: GameText.t("冲刺"), Move.BACKFLIP: GameText.t("回跳"), Move.PARRY: GameText.t("招架！"),
}
## 连招表：ID → 招式顺序。
const COMBOS := {
	"knife": [Move.KNIFE, Move.BACKFLIP, Move.AUTO],
	"shotgun": [Move.SHOTGUN, Move.DASH, Move.SWORD],
	"pistol": [Move.PISTOL],
	"rush": [Move.DASH, Move.SWORD],
	"spray": [Move.AUTO],
	"retreat": [Move.BACKFLIP, Move.AUTO],
	"slash": [Move.SWORD],
}
## 招架后弹开用时（秒）。
const PARRY_RECOIL := 0.15
const CLASH_TIME := 0.35
const CLASH_TINT := Color("#ffe299")
const BLACK := ShooterColor.Hue.BLACK
const KNIFE_ARC := PI / 3.0
const ENGAGE_RANGE := 420.0
const SLASH_TIME := 0.16
## 冲刺停在离玩家「剑距离 × 这个比例」处。
const DASH_STOP := 0.35
## 剑预警时离玩家超过「剑距离 × 这个比例」就往前踏步跟上。
const SWORD_LUNGE := 0.6
const OUTLINE := Color("#c9d1d9")
const WARN := Color("#f2f5ff")
const DASH_TINT := Color("#ff9d49")

var settings: Dictionary
var move := Move.NONE
var step := Step.REST
var time_left := 0.8
var _step_duration := 0.0
var _combo: Array[Move] = []
var _aim := Vector2.LEFT
var _engaged := false
var _shots_left := 0
var _shot_timer := 0.0
var _slash_left := 0.0
var _slash_reach := 0.0
var _slash_half := 0.0
var _slash_heavy := false
## 每套连招的剩余冷却（秒）。
var _cooldowns: Dictionary = {}
var _parry_push := Vector2.ZERO
var _clash_left := 0.0
var _clash_point := Vector2.ZERO
var _trail := PackedVector2Array()
## 每次玩家眩晕只出一套针对它的招。
var _punished := false


func _ready() -> void:
	pigment_experiment = true
	combat_color = BLACK
	elite = true
	kind = Kind.MELEE
	collision_layer = ShooterArena.ENEMY
	collision_mask = ShooterArena.WORLD | ShooterArena.PLAYER | ShooterArena.ENEMY
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	add_to_group(&"shooter_enemies")
	max_health = maxi(1, roundi(_value("health")))
	move_speed = _value("move_speed")
	super._ready()
	attack_received.connect(func(_amount: float, _hue: ShooterColor.Hue) -> void: _engaged = true)


## 武器大师算 Boss：任何武器都推不动、停不住、减不了速，连招照常进行。
func apply_knockback(_offset: Vector2, _stun := 0.0, _volley := 0, _stack := 1) -> void:
	pass


func apply_slow(_amount: float, _seconds: float) -> void:
	pass


func _value(field: String) -> float:
	return float(settings[field])


func current_label() -> String:
	if not _engaged:
		return GameText.t("守着宝库")
	var names: Array[String] = []
	if move != Move.NONE:
		names.append(LABELS[move])
	for next in _combo:
		names.append(LABELS[next])
	if names.is_empty():
		return GameText.t("观察")
	return " → ".join(names)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(target) or target.health <= 0.0 or health <= 0.0:
		return
	_slash_left = maxf(0.0, _slash_left - delta)
	_clash_left = maxf(0.0, _clash_left - delta)
	for id in _cooldowns:
		_cooldowns[id] = maxf(0.0, float(_cooldowns[id]) - delta)
	if _knock_left > 0.0 or _stun_left > 0.0:
		_tick_knockback(delta)
		tick_feedback(delta)
		return
	if _slow_left > 0.0:
		_slow_left = maxf(0.0, _slow_left - delta)
	_route_left = maxf(0.0, _route_left - delta)
	var offset := target.global_position - global_position
	if not _engaged:
		if offset.length() <= ENGAGE_RANGE:
			_engaged = true
			move_changed.emit()
		tick_feedback(delta)
		return
	match step:
		Step.REST:
			_tick_rest(delta, offset)
		Step.WINDUP:
			_tick_windup(delta)
		Step.ACTIVE:
			_tick_active(delta)
	tick_feedback(delta)


## 休息：走到合适距离，时间到了按距离挑一套连招。
func _tick_rest(delta: float, offset: Vector2) -> void:
	time_left = maxf(0.0, time_left - delta)
	var distance := offset.length()
	var sight := has_clear_shot(target.global_position)
	## 玩家转完剑眩晕：倾向退开打远程（每次眩晕一套）。转剑本身不影响它出招，子弹照样会被弹开。
	if target.player_state.dizzy_left <= 0.0:
		_punished = false
	elif not _punished and sight:
		_punished = true
		_pick_combo(["retreat", "spray", "pistol"] if distance < 220.0 else ["spray", "pistol", "retreat"])
		return
	if distance > _value("shotgun_range") * 0.8 or not sight:
		_move_toward(target.global_position)
	else:
		velocity = Vector2.ZERO
		facing = offset.normalized()
	if time_left > 0.0:
		return
	if not sight:
		return
	if distance <= _value("knife_range") + 24.0:
		_pick_combo(["knife", "slash", "retreat"])
	elif distance <= _value("shotgun_range"):
		_pick_combo(["shotgun", "spray", "rush"])
	else:
		_pick_combo(["pistol", "rush", "spray"])


## 按优先顺序挑第一套不在冷却的连招；全在冷却时挑剩余冷却最短的。挑中的进入冷却。
func _pick_combo(candidates: Array) -> void:
	var chosen: String = candidates[0]
	var shortest := INF
	for id: String in candidates:
		var left := float(_cooldowns.get(id, 0.0))
		if left <= 0.0:
			chosen = id
			break
		if left < shortest:
			shortest = left
			chosen = id
	_cooldowns[chosen] = _value("combo_cooldown")
	_combo.clear()
	for next in COMBOS[chosen]:
		_combo.append(next)
	_next_move()


func _in_sword_reach() -> bool:
	return global_position.distance_to(target.global_position) <= _value("sword_range") + BODY_RADIUS * 2.0


## 玩家的剑打中它时问一下：它正在出剑（剑的预警中）就算招架，这一下不结算伤害。
func try_parry() -> bool:
	if health <= 0.0 or move != Move.SWORD or step != Step.WINDUP:
		return false
	_start_parry()
	return true


## 招架：双方硬直 parry_stun 秒，然后朝相反方向弹开 parry_push。
func _start_parry() -> void:
	var to_player := global_position.direction_to(target.global_position)
	if to_player.is_zero_approx():
		to_player = facing
	_clash_point = (global_position + target.global_position) * 0.5
	_clash_left = CLASH_TIME
	_parry_push = -to_player * _value("parry_push")
	target.apply_parry(to_player * _value("parry_push"), _value("parry_stun"))
	_combo.clear()
	move = Move.PARRY
	_begin_active(_value("parry_stun") + PARRY_RECOIL)
	move_changed.emit()


func _next_move() -> void:
	if _combo.is_empty():
		move = Move.NONE
		step = Step.REST
		time_left = _value("rest_time")
		move_changed.emit()
		return
	move = _combo.pop_front() as Move
	_aim = global_position.direction_to(target.global_position)
	if _aim.is_zero_approx():
		_aim = facing
	facing = _aim
	match move:
		Move.KNIFE:
			_begin_windup(_value("knife_windup"))
		Move.SWORD:
			_begin_windup(_value("sword_windup"))
		Move.SHOTGUN:
			_begin_windup(_value("shotgun_windup"))
		Move.PISTOL:
			_shots_left = roundi(_value("pistol_shots"))
			_begin_windup(_value("pistol_windup"))
		Move.AUTO:
			_begin_windup(_value("auto_windup"))
		Move.DASH:
			_begin_windup(_value("dash_windup"))
		Move.BACKFLIP:
			_begin_active(_value("backflip_time"))
	move_changed.emit()


func _begin_windup(duration: float) -> void:
	step = Step.WINDUP
	time_left = duration
	_step_duration = duration
	velocity = Vector2.ZERO


func _begin_active(duration: float) -> void:
	step = Step.ACTIVE
	time_left = duration
	_step_duration = duration
	_trail.clear()


## 预警：前半段跟着玩家转，后半段锁定方向，给玩家躲的窗口。
func _tick_windup(delta: float) -> void:
	time_left = maxf(0.0, time_left - delta)
	if move == Move.SWORD:
		var gap := global_position.distance_to(target.global_position)
		if gap > _value("sword_range") * SWORD_LUNGE:
			var step_size := minf(gap - _value("sword_range") * SWORD_LUNGE, _value("move_speed") * 1.6 * delta)
			move_and_collide(global_position.direction_to(target.global_position) * step_size)
	if time_left > _step_duration * 0.4:
		var wanted := global_position.direction_to(target.global_position)
		if not wanted.is_zero_approx():
			_aim = wanted
			facing = wanted
	if time_left > 0.0:
		return
	match move:
		Move.KNIFE:
			var hit := _strike(_value("knife_range"), KNIFE_ARC, _value("knife_damage"), 0.0, false)
			if hit:
				target.apply_bleed(_value("bleed_time"), _value("bleed_damage"))
			else:
				_combo.clear()
			_next_move()
		Move.SWORD:
			if target.sword_attacking() and _in_sword_reach():
				_start_parry()
				return
			if _strike(_value("sword_range"), deg_to_rad(_value("sword_arc")) * 0.5, _value("sword_damage"),
					_value("sword_push"), true):
				target.apply_weakness(_value("weak_time"))
			_next_move()
		Move.SHOTGUN:
			var pellets := maxi(1, roundi(_value("shotgun_pellets")))
			var half := deg_to_rad(_value("shotgun_spread")) * 0.5
			for index in range(pellets):
				var angle := 0.0 if pellets == 1 else lerpf(-half, half, float(index) / (pellets - 1))
				_shoot(_aim.rotated(angle), _value("shotgun_damage"), _value("shotgun_speed"),
					_value("shotgun_reach"), _value("shotgun_push"), 0.0)
			_next_move()
		Move.PISTOL:
			_shoot(_aim, _value("pistol_damage"), _value("pistol_speed"), 900.0, 0.0, 0.0)
			_shots_left -= 1
			if _shots_left > 0:
				_begin_windup(_value("pistol_interval"))
			else:
				_next_move()
		Move.AUTO:
			_shot_timer = 0.0
			_begin_active(_value("auto_time"))
		Move.DASH:
			var length := global_position.distance_to(target.global_position)
			_begin_active(length / maxf(1.0, _value("dash_speed")) + 0.35)


func _tick_active(delta: float) -> void:
	time_left = maxf(0.0, time_left - delta)
	match move:
		Move.AUTO:
			var wanted := global_position.direction_to(target.global_position)
			if not wanted.is_zero_approx():
				_aim = Vector2.from_angle(rotate_toward(_aim.angle(), wanted.angle(),
					deg_to_rad(_value("auto_turn")) * delta))
				facing = _aim
			velocity = Vector2.ZERO
			_shot_timer -= delta
			while _shot_timer <= 0.0 and time_left > 0.0:
				_shot_timer += maxf(0.02, _value("auto_interval"))
				var spread := deg_to_rad(_value("auto_spread")) * 0.5
				_shoot(_aim.rotated(randf_range(-spread, spread)), _value("auto_damage"), _value("auto_speed"),
					_value("auto_reach"), 0.0, 0.0)
		Move.DASH:
			## 冲刺追着玩家当前位置走（玩家后退也追得上），贴到剑距离的 35% 以内才停。
			_trail.append(global_position)
			var to_player := target.global_position - global_position
			var stop := maxf(BODY_RADIUS * 2.0, _value("sword_range") * DASH_STOP)
			var stride := _value("dash_speed") * delta
			if not to_player.is_zero_approx():
				facing = to_player.normalized()
				_aim = facing
			if to_player.length() - stop <= stride:
				move_and_collide(to_player.normalized() * maxf(0.0, to_player.length() - stop))
				time_left = 0.0
			elif move_and_collide(to_player.normalized() * stride) != null:
				time_left = 0.0
		Move.PARRY:
			if time_left <= PARRY_RECOIL:
				move_and_collide(_parry_push / PARRY_RECOIL * delta)
		Move.BACKFLIP:
			_trail.append(global_position)
			var away := target.global_position.direction_to(global_position)
			if away.is_zero_approx():
				away = -facing
			facing = -away
			var stride := _value("backflip_distance") / maxf(0.05, _value("backflip_time")) * delta
			if move_and_collide(away * stride) != null:
				time_left = 0.0
	if time_left <= 0.0:
		_trail.clear()
		_next_move()


## 近战：在扇形里打中玩家就结算伤害和（剑的）击退，返回是否打中。
func _strike(reach: float, half_angle: float, damage: float, push: float, heavy: bool) -> bool:
	_slash_left = SLASH_TIME
	_slash_reach = reach
	_slash_half = half_angle
	_slash_heavy = heavy
	var offset := target.global_position - global_position
	if offset.length() > reach + BODY_RADIUS or absf(_aim.angle_to(offset)) > half_angle:
		return false
	if not has_clear_shot(target.global_position):
		return false
	target.receive_attack(damage, BLACK, offset.normalized())
	if push > 0.0:
		target.colored_knockback(offset.normalized() * push, 0.0, BLACK)
	return target.health > 0.0


func _shoot(direction: Vector2, damage: float, speed: float, reach: float, push: float, stun: float) -> void:
	master_shot.emit(global_position + direction * 18.0, direction, damage, speed, reach, push, stun)


func _draw() -> void:
	_draw_combat_backlight()
	var tint := ShooterColor.PALETTE[BLACK].lightened(0.27)
	for index in range(_trail.size()):
		var fade := float(index + 1) / maxf(1.0, _trail.size())
		draw_circle(to_local(_trail[index]), BODY_RADIUS * 0.8, Color(OUTLINE, 0.12 * fade), true, -1.0, true)
	if step == Step.WINDUP:
		_draw_warning()
	if _slash_left > 0.0:
		var fade := _slash_left / SLASH_TIME
		ShooterVfx.slash(self, Vector2.ZERO, _aim.angle(), _slash_reach, _slash_half, _slash_heavy,
			Color(OUTLINE, fade))
	var body := Color.WHITE if hit_flash > 0.0 else ShooterColor.PALETTE[BLACK]
	var frame := ShooterEnemyBodyFrames.get_frame(ShooterEnemyBodyFrames.Shape.TRIANGLE,
		body_frame(ShooterEnemyBodyFrames.SMALL_FRAMES))
	draw_set_transform(Vector2.ZERO, facing.angle(), Vector2.ONE * 1.25)
	draw_mesh(frame.fill, null, Transform2D.IDENTITY, body)
	draw_polyline(frame.outline, OUTLINE, 2.0, true)
	draw_set_transform(Vector2.ZERO)
	_draw_weapon(tint)
	for segment in range(12):
		var start := TAU * segment / 12.0
		draw_arc(Vector2.ZERO, 30.0, start, start + TAU / 24.0, 6, OUTLINE, 2.5, true)
	if _slow_left > 0.0:
		draw_arc(Vector2.ZERO, 26.0, 0.0, TAU, 24, Color(0.75, 0.85, 1.0, 0.6), 2.0, true)
	if _stun_left > 0.0:
		draw_arc(Vector2.ZERO, 24.0, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, minf(0.8, _stun_left * 4.0)), 2.0, true)
	var label: String = LABELS[move]
	if not label.is_empty():
		draw_string_outline(ThemeDB.fallback_font, Vector2(-60.0, -46.0), label,
			HORIZONTAL_ALIGNMENT_CENTER, 120.0, 15, 4, Color("#121820"))
		draw_string(ThemeDB.fallback_font, Vector2(-60.0, -46.0), label,
			HORIZONTAL_ALIGNMENT_CENTER, 120.0, 15, DASH_TINT if move in [Move.DASH, Move.BACKFLIP] else WARN)
	if step == Step.WINDUP and _step_duration > 0.0:
		var track := Rect2(-20.0, -38.0, 40.0, 5.0)
		draw_rect(track.grow(2.0), Color("#0b1116"))
		draw_rect(track, ATTACK_PROGRESS_TINT.darkened(0.72))
		track.size.x *= clampf(time_left / _step_duration, 0.0, 1.0)
		draw_rect(track, DASH_TINT if move == Move.DASH else ATTACK_PROGRESS_TINT)
	if _clash_left > 0.0:
		var fade := _clash_left / CLASH_TIME
		var at := to_local(_clash_point)
		for index in range(8):
			var ray := Vector2.from_angle(TAU * index / 8.0 + 0.3)
			draw_line(at + ray * 6.0, at + ray * (10.0 + 26.0 * (1.0 - fade)), Color(CLASH_TINT, fade), 3.0, true)
		draw_circle(at, 7.0 * fade + 2.0, Color(Color.WHITE, fade), true, -1.0, true)
	draw_immunity_feedback()
	draw_brace_feedback()


## 手上的武器：小刀短、剑长、三种枪是不同长短粗细的枪管。
func _draw_weapon(tint: Color) -> void:
	var holding := move
	if holding == Move.PARRY:
		holding = Move.SWORD
	elif holding in [Move.NONE, Move.DASH, Move.BACKFLIP]:
		holding = _combo[0] if not _combo.is_empty() else Move.NONE
	var side := facing.orthogonal() * 10.0
	match holding:
		Move.KNIFE:
			draw_line(side, side + facing * 20.0, OUTLINE, 3.0, true)
		Move.SWORD:
			draw_line(side - facing * 4.0, side + facing * 40.0, OUTLINE, 4.0, true)
		Move.PISTOL:
			draw_line(side, side + facing * 18.0, tint, 5.0, true)
		Move.SHOTGUN:
			draw_line(side, side + facing * 24.0, tint, 8.0, true)
		Move.AUTO:
			draw_line(side - facing * 4.0, side + facing * 30.0, tint, 6.0, true)


## 预警：近战画扇形，枪画瞄准线 / 散弹的锥形，冲刺画橙色路线。
func _draw_warning() -> void:
	var urgency := 1.0 - clampf(time_left / maxf(0.01, _step_duration), 0.0, 1.0)
	var alpha := 0.35 + 0.5 * urgency
	match move:
		Move.KNIFE:
			_draw_fan(_value("knife_range"), KNIFE_ARC, alpha)
		Move.SWORD:
			_draw_fan(_value("sword_range"), deg_to_rad(_value("sword_arc")) * 0.5, alpha)
		Move.SHOTGUN:
			_draw_fan(_value("shotgun_range"), deg_to_rad(_value("shotgun_spread")) * 0.5, alpha * 0.6)
		Move.PISTOL, Move.AUTO:
			draw_line(_aim * 22.0, _aim * minf(700.0, global_position.distance_to(target.global_position) + 80.0),
				Color(WARN, alpha), 1.5, true)
		Move.DASH:
			draw_circle(Vector2.ZERO, 26.0, Color(DASH_TINT, alpha), false, 2.5, true)
			draw_line(Vector2.ZERO, to_local(target.global_position), Color(DASH_TINT, alpha * 0.7), 2.0, true)


func _draw_fan(reach: float, half_angle: float, alpha: float) -> void:
	var angle := _aim.angle()
	var points := PackedVector2Array([Vector2.ZERO])
	for index in range(17):
		points.append(Vector2.from_angle(angle + lerpf(-half_angle, half_angle, index / 16.0)) * reach)
	draw_colored_polygon(points, Color(WARN, 0.10 * alpha))
	draw_arc(Vector2.ZERO, reach, angle - half_angle, angle + half_angle, 24, Color(WARN, alpha), 2.0, true)
