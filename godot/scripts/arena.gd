class_name ShooterArena
extends Node2D

const WORLD := 1
const PLAYER := 2
const ENEMY := 4
const PLAYER_BARRIER := 8
const BODY_RADIUS := 14.0
const FIELD := Rect2(24, 72, 976, 624)
const OBSTACLES: Array[Rect2] = [
	Rect2(242, 205, 152, 48),
	Rect2(650, 186, 78, 152),
	Rect2(442, 452, 140, 72),
	Rect2(188, 460, 54, 98),
	Rect2(740, 490, 120, 48),
]
const COLOR_ZONES := {
	ShooterColor.Hue.RED: Rect2(96, 244, 96, 78),
	ShooterColor.Hue.GREEN: Rect2(782, 258, 96, 78),
	ShooterColor.Hue.BLUE: Rect2(465, 555, 96, 72),
}
const SPAWN_POINTS: Array[Vector2] = [
	Vector2(90, 135), Vector2(298, 135), Vector2(513, 125),
	Vector2(760, 128), Vector2(930, 135), Vector2(939, 368),
	Vector2(932, 633), Vector2(715, 630), Vector2(500, 638),
	Vector2(293, 629), Vector2(90, 632), Vector2(85, 380),
]
const EXPERIMENT_SPAWN_POINTS: Array[Vector2] = [
	Vector2(100, 128), Vector2(924, 128), Vector2(90, 360), Vector2(934, 362),
	Vector2(92, 636), Vector2(936, 636), Vector2(315, 128), Vector2(705, 128),
	Vector2(130, 267), Vector2(912, 260), Vector2(94, 503), Vector2(934, 503),
]
const FIXED_SPAWN_REGION := Rect2(890, 88, 100, 564)
const FIXED_SPAWN_POINTS: Array[Vector2] = [
	Vector2(914, 124), Vector2(966, 124), Vector2(914, 180), Vector2(966, 180),
	Vector2(914, 236), Vector2(966, 236), Vector2(914, 292), Vector2(966, 292),
	Vector2(914, 348), Vector2(966, 348), Vector2(914, 404), Vector2(966, 404),
	Vector2(914, 460), Vector2(966, 460), Vector2(914, 516), Vector2(966, 516),
	Vector2(914, 572), Vector2(966, 572), Vector2(914, 628), Vector2(966, 628),
]
const EXPERIMENT_ZONES := [
	Rect2(412, 92, 200, 116),
	Rect2(332, 552, 360, 86),
]

const CELL_SIZE := 24
const CLEARANCE := 16.0
var show_color_zones := true
var show_experiment_zones := false
var obstacles_enabled := true
var _obstacle_walls: Array[StaticBody2D]
var _routes := AStarGrid2D.new()
var _route_probe := CircleShape2D.new()


func _ready() -> void:
	for box in OBSTACLES:
		_obstacle_walls.append(_add_wall(box))
	_add_wall(Rect2(FIELD.position - Vector2(12, 12), Vector2(FIELD.size.x + 24, 12)))
	_add_wall(Rect2(FIELD.position - Vector2(12, 0), Vector2(12, FIELD.size.y)))
	_add_wall(Rect2(FIELD.end.x, FIELD.position.y, 12, FIELD.size.y))
	_add_wall(Rect2(FIELD.position.x - 12, FIELD.end.y, FIELD.size.x + 24, 12))
	_build_routes()
	_route_probe.radius = BODY_RADIUS - 0.1


func _add_wall(box: Rect2) -> StaticBody2D:
	var wall := StaticBody2D.new()
	wall.position = box.get_center()
	wall.collision_layer = WORLD
	wall.collision_mask = 0
	var collider := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = box.size
	collider.shape = shape
	wall.add_child(collider)
	add_child(wall)
	return wall


func disable_obstacles() -> void:
	obstacles_enabled = false
	for wall in _obstacle_walls:
		remove_child(wall)
		wall.queue_free()
	_obstacle_walls.clear()
	_routes.clear()
	_build_routes()
	queue_redraw()


func _draw() -> void:
	draw_rect(FIELD, Color("#142229"))
	var grid_color := Color("#20323a")
	for x in range(48, 1000, 24):
		draw_line(Vector2(x, FIELD.position.y), Vector2(x, FIELD.end.y), grid_color)
	for y in range(96, 696, 24):
		draw_line(Vector2(FIELD.position.x, y), Vector2(FIELD.end.x, y), grid_color)
	if show_color_zones:
		for hue: ShooterColor.Hue in COLOR_ZONES:
			var region: Rect2 = COLOR_ZONES[hue]
			var tint := ShooterColor.PALETTE[hue]
			draw_rect(region, Color(tint, 0.22))
			draw_rect(region, Color(tint, 0.78), false, 2.0)
			draw_string(ThemeDB.fallback_font, region.position + Vector2(0.0, region.size.y * 0.5 + 6.0),
				ShooterColor.LABELS[hue] + GameText.t("区"), HORIZONTAL_ALIGNMENT_CENTER, region.size.x, 17, tint)
	if show_experiment_zones:
		_draw_experiment_zone(EXPERIMENT_ZONES[0], GameText.t("颜料补给区"))
		_draw_experiment_zone(EXPERIMENT_ZONES[1], GameText.t("武器区"))
		_draw_experiment_zone(FIXED_SPAWN_REGION, GameText.t("固定生成区"))
		for point in FIXED_SPAWN_POINTS:
			draw_circle(point, 4.0, Color("#49636b"), false, 1.0, true)
	draw_rect(FIELD, Color("#6b8691"), false, 2.0)
	if obstacles_enabled:
		for box in OBSTACLES:
			draw_rect(box, Color("#3c515b"))
			draw_rect(box, Color("#788e98"), false, 2.0)


func _draw_experiment_zone(bounds: Rect2, title: String) -> void:
	draw_rect(bounds, Color("#1b3038"))
	draw_rect(bounds, Color("#49636b"), false, 1.0)
	draw_string(ThemeDB.fallback_font, bounds.position + Vector2(0, 20), title,
		HORIZONTAL_ALIGNMENT_CENTER, bounds.size.x, 15, Color("#bbd0d6"))


func color_at(point: Vector2, current: ShooterColor.Hue) -> ShooterColor.Hue:
	var local_point := to_local(point)
	for hue: ShooterColor.Hue in COLOR_ZONES:
		var region: Rect2 = COLOR_ZONES[hue]
		if region.has_point(local_point):
			return hue
	return current


func _build_routes() -> void:
	_routes.region = Rect2i(0, 0, 43, 30)
	_routes.cell_size = Vector2(CELL_SIZE, CELL_SIZE)
	_routes.offset = _routes.cell_size * 0.5
	_routes.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_routes.update()
	for x in range(_routes.region.size.x):
		for y in range(_routes.region.size.y):
			var cell := Vector2i(x, y)
			var center := _routes.get_point_position(cell)
			if not FIELD.grow(-CLEARANCE).has_point(center):
				_routes.set_point_solid(cell)
				continue
			if obstacles_enabled:
				for box in OBSTACLES:
					if box.grow(CLEARANCE).has_point(center):
						_routes.set_point_solid(cell)
						break


func route_to(origin: Vector2, destination: Vector2) -> PackedVector2Array:
	var start := _nearest_open_cell(origin)
	var goal := _nearest_open_cell(destination)
	if start == Vector2i(-1, -1) or goal == Vector2i(-1, -1):
		return PackedVector2Array()
	return _routes.get_point_path(start, goal)


## 可以拿来躲的掩体矩形和可走动的范围。肉鸽房间覆盖这两个函数。
func cover_boxes() -> Array[Rect2]:
	var boxes: Array[Rect2] = []
	if obstacles_enabled:
		boxes.assign(OBSTACLES)
	return boxes


func play_area() -> Rect2:
	return FIELD


## threat 看不到 point：从 threat 到 point 中心和两侧各偏半个身位的射线都被墙挡住。
func is_hidden(point: Vector2, threat: Vector2) -> bool:
	var space := get_world_2d().direct_space_state
	var side := (point - threat).orthogonal().normalized() * (BODY_RADIUS * 0.7)
	for offset: Vector2 in [Vector2.ZERO, side, -side]:
		var ray := PhysicsRayQueryParameters2D.create(threat, point + offset, WORLD)
		if space.intersect_ray(ray).is_empty():
			return false
	return true


## 在 from 附近找一个 threat 看不到的掩体位置：沿每个掩体外圈取点，要求可站立、
## 走过去的路程不超过 max_distance，取路程最短的。找不到返回 Vector2.INF。
func find_cover(from: Vector2, threat: Vector2, max_distance: float) -> Vector2:
	var boxes := cover_boxes()
	var area := play_area().grow(-CLEARANCE)
	var best := Vector2.INF
	var best_cost := INF
	for box in boxes:
		var ring := box.grow(BODY_RADIUS + 8.0)
		for index in range(16):
			var point := _ring_point(ring, index / 16.0)
			if not area.has_point(point) or from.distance_to(point) > max_distance:
				continue
			var blocked := false
			for other in boxes:
				if other.grow(CLEARANCE).has_point(point):
					blocked = true
					break
			if blocked or not is_hidden(point, threat):
				continue
			var cost := from.distance_to(point)
			if not has_open_route(from, point):
				var path := route_to(from, point)
				if path.is_empty():
					continue
				cost = 0.0
				var last := from
				for step: Vector2 in path:
					cost += last.distance_to(step)
					last = step
			if cost <= max_distance and cost < best_cost:
				best = point
				best_cost = cost
	return best


func _ring_point(ring: Rect2, t: float) -> Vector2:
	var perimeter := 2.0 * (ring.size.x + ring.size.y)
	var d := t * perimeter
	if d < ring.size.x:
		return ring.position + Vector2(d, 0.0)
	d -= ring.size.x
	if d < ring.size.y:
		return Vector2(ring.end.x, ring.position.y + d)
	d -= ring.size.y
	if d < ring.size.x:
		return Vector2(ring.end.x - d, ring.end.y)
	d -= ring.size.x
	return Vector2(ring.position.x, ring.end.y - d)


func has_open_route(origin: Vector2, destination: Vector2) -> bool:
	var probe := PhysicsShapeQueryParameters2D.new()
	probe.shape = _route_probe
	probe.transform = Transform2D(0.0, origin)
	probe.motion = destination - origin
	probe.collision_mask = WORLD
	return get_world_2d().direct_space_state.cast_motion(probe)[0] >= 1.0


func _nearest_open_cell(point: Vector2) -> Vector2i:
	var cell := Vector2i((point / CELL_SIZE).floor())
	var nearest := Vector2i(-1, -1)
	var best_distance := INF
	for x in range(cell.x - 1, cell.x + 2):
		for y in range(cell.y - 1, cell.y + 2):
			var candidate := Vector2i(x, y)
			if not _routes.region.has_point(candidate) or _routes.is_point_solid(candidate):
				continue
			var distance := point.distance_squared_to(_routes.get_point_position(candidate))
			if distance < best_distance:
				best_distance = distance
				nearest = candidate
	return nearest
