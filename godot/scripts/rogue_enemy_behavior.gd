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
## 这一组敌人带的技能（dash 冲刺、recolor 变色），由房间数据决定。
var skills: Array[String] = []
## 活动范围（px，0 为不限）：以出生点为圆心；巡逻的以巡逻路线为中线。玩家在范围外不会主动追，
## 追着玩家出了范围、玩家也在范围外时，回到范围里继续警戒 / 游荡 / 巡逻。回去的路上不理玩家。
var leash := 0.0
var home := Vector2.ZERO
var returning := false
var _return_point := Vector2.ZERO
var _calm_health := -1.0
var _route_index := 0
var _route_step := 1


func _init(
	behavior_mode: Mode, base_preset: ShooterEnemyBehavior.Preset,
	settings: ShooterEnemyBehavior.Parameters, position: Vector2
) -> void:
	super(base_preset, settings, position)
	mode = behavior_mode
	engaged = mode == Mode.CHASE or mode == Mode.WANDER or mode == Mode.KITE or mode == Mode.HOLD


## 设活动范围。只对会走动、会离开原位的模式生效：追击、游荡、警戒、巡逻。
func set_leash(radius: float, at: Vector2) -> void:
	if radius <= 0.0 or mode not in [Mode.CHASE, Mode.WANDER, Mode.ALERT, Mode.PATROL]:
		return
	leash = radius
	home = at
	engaged = false


func tick(enemy: ShooterEnemy, delta: float) -> void:
	if mode == Mode.STATIC:
		enemy.velocity = Vector2.ZERO
		return
	if leash > 0.0:
		if _calm_health < 0.0:
			_calm_health = enemy.max_health
		if returning:
			_tick_return(enemy)
			return
		if engaged and _out_of_area(enemy.target.global_position, 40.0) and _out_of_area(enemy.global_position, 0.0):
			_start_return(enemy)
			return
		if engaged and mode == Mode.WANDER and state == ShooterEnemyBehavior.State.WANDER:
			## 游荡怪丢了玩家：回到自己的游荡，不按原来的发现距离重新追。
			engaged = false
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
		if _should_engage(enemy, distance, goal):
			engaged = true
			if state == ShooterEnemyBehavior.State.WANDER or state == ShooterEnemyBehavior.State.IDLE:
				state = ShooterEnemyBehavior.State.CHASE
		elif mode == Mode.ALERT or (leash > 0.0 and mode == Mode.CHASE):
			enemy.velocity = Vector2.ZERO
			return
		elif _follow_route(enemy):
			return
		elif leash > 0.0 and mode == Mode.WANDER:
			state = ShooterEnemyBehavior.State.WANDER
			_tick_wander(enemy)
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


func _should_engage(enemy: ShooterEnemy, distance: float, goal: Vector2) -> bool:
	if leash <= 0.0:
		return enemy.health < enemy.max_health or (distance <= detect_distance and enemy.has_clear_shot(goal))
	if enemy.health < _calm_health:
		return true
	return not _out_of_area(goal, 0.0) and distance <= detect_distance and enemy.has_clear_shot(goal)


## 点到活动范围的距离超出 margin 时返回 true。巡逻按到路线的距离算，其余按到出生点的距离算。
func _out_of_area(point: Vector2, margin: float) -> bool:
	return _area_center(point).distance_to(point) > leash + margin


func _area_center(point: Vector2) -> Vector2:
	if mode != Mode.PATROL or route.is_empty():
		return home
	if route.size() == 1:
		return route[0]
	var best := route[0]
	var best_distance := INF
	var count := route.size() if loop_route else route.size() - 1
	for index in range(count):
		var closest := Geometry2D.get_closest_point_to_segment(point, route[index], route[(index + 1) % route.size()])
		var distance := closest.distance_squared_to(point)
		if distance < best_distance:
			best_distance = distance
			best = closest
	return best


func _start_return(enemy: ShooterEnemy) -> void:
	returning = true
	engaged = false
	rush_left = 0.0
	cover_left = 0.0
	_pursuit_left = 0.0
	state = ShooterEnemyBehavior.State.WANDER
	_return_point = _area_center(enemy.global_position)
	_tick_return(enemy)


func _tick_return(enemy: ShooterEnemy) -> void:
	rush_left = 0.0
	cover_left = 0.0
	if enemy.global_position.distance_to(_return_point) > 12.0:
		enemy._move_toward(_return_point)
		return
	returning = false
	_calm_health = enemy.health
	enemy.velocity = Vector2.ZERO
	match mode:
		Mode.WANDER:
			_enter_wander(home)
		Mode.PATROL:
			start_near(enemy.global_position)
		_:
			state = ShooterEnemyBehavior.State.IDLE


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
