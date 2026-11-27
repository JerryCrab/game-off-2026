class_name RogueEnemyBehavior
extends ShooterEnemyBehavior
## 肉鸽房间里的默认行为。没发现玩家前按各自模式行动，交战后沿用原有的追击与攻击逻辑。

enum Mode { CHASE, WANDER, ALERT, PATROL, KITE, FLANK, HOLD, STATIC }

const CLOSE_DISTANCE := 78.0
const KITE_MARGIN := 40.0

var mode := Mode.CHASE
var route := PackedVector2Array()
var loop_route := false
var keep_distance := 220.0
var detect_distance := 312.0
var wander_radius := 117.0
var engaged := false
var _route_index := 0
var _route_step := 1


func _init(
	behavior_mode: Mode, base_preset: ShooterEnemyBehavior.Preset,
	settings: ShooterEnemyBehavior.Parameters, position: Vector2
) -> void:
	super(base_preset, settings, position)
	mode = behavior_mode
	engaged = mode == Mode.CHASE or mode == Mode.WANDER or mode == Mode.KITE or mode == Mode.HOLD


func tick(enemy: ShooterEnemy, delta: float) -> void:
	if mode == Mode.STATIC:
		enemy.velocity = Vector2.ZERO
		return
	if reacting():
		engaged = true
		super.tick(enemy, delta)
		return
	var busy := enemy._windup_left > 0.0 or state in [
		ShooterEnemyBehavior.State.DASH_CHARGE, ShooterEnemyBehavior.State.DASH,
		ShooterEnemyBehavior.State.STUN, ShooterEnemyBehavior.State.RECOLOR_CHARGE,
	]
	if busy:
		super.tick(enemy, delta)
		return
	var goal := enemy.target.global_position
	var offset := goal - enemy.global_position
	var distance := offset.length()
	if not engaged:
		if enemy.health < enemy.max_health or (distance <= detect_distance and enemy.has_clear_shot(goal)):
			engaged = true
		elif mode == Mode.ALERT:
			enemy.velocity = Vector2.ZERO
			return
		elif _follow_route(enemy):
			return
		else:
			engaged = true
	match mode:
		Mode.HOLD:
			if distance < CLOSE_DISTANCE:
				_step_away(enemy, offset)
				return
			if distance > enemy.attack_range or not enemy.has_clear_shot(goal):
				enemy.velocity = Vector2.ZERO
				if not offset.is_zero_approx():
					enemy.facing = offset.normalized()
				return
		Mode.KITE:
			if distance < keep_distance - KITE_MARGIN:
				_step_away(enemy, offset)
				return
			if distance > keep_distance + KITE_MARGIN * 1.5 or not enemy.has_clear_shot(goal):
				enemy._move_toward(goal)
				return
	super.tick(enemy, delta)


## 巡逻从离出生点最近的路径点开始，避免同组成员都先挤向第一个点。
func start_near(position: Vector2) -> void:
	var best := INF
	for index in range(route.size()):
		var distance := position.distance_squared_to(route[index])
		if distance < best:
			best = distance
			_route_index = index


## 沿路线走一步。路线走完（包抄）或没有路线时返回 false。
func _follow_route(enemy: ShooterEnemy) -> bool:
	if route.is_empty():
		return false
	var point := route[_route_index]
	if enemy.global_position.distance_to(point) <= 10.0:
		if mode == Mode.FLANK:
			_route_index += 1
			if _route_index >= route.size():
				return false
		elif loop_route:
			_route_index = (_route_index + 1) % route.size()
		elif route.size() > 1:
			if _route_index + _route_step < 0 or _route_index + _route_step >= route.size():
				_route_step = -_route_step
			_route_index += _route_step
		point = route[_route_index]
	state = ShooterEnemyBehavior.State.WANDER
	enemy._move_toward(point)
	return true


func _step_away(enemy: ShooterEnemy, offset: Vector2) -> void:
	var away := -offset.normalized() if not offset.is_zero_approx() else Vector2.LEFT
	var destination := enemy.global_position + away * 80.0
	var bounds := RogueArena.ROOM.grow(-24.0)
	destination = destination.clamp(bounds.position, bounds.end)
	enemy._move_toward(destination)
	if not offset.is_zero_approx():
		enemy.facing = offset.normalized()
