class_name RogueArena
extends ShooterArena
## 肉鸽测试用的房间场地。房间统一 24×16 格，1 格 39 px，正好放进 1024×720 视口。

const FLOOR_PATTERN := preload("res://resources/textures/bat/texture221.png")
const COVER_PATTERN := preload("res://resources/textures/bat/texture25.png")
const INNER_EDGE := preload("res://resources/vfx/light-textures-tileset/inner_edge.png")
const INNER_CORNER := preload("res://resources/vfx/light-textures-tileset/inner_corner.png")
const RECEIVE_LOCAL_LIGHT := 2
const EDGE_DEPTH := 24.0
const EDGE_GLOW := Color(0.53, 0.82, 0.91, 0.2)
const EDGE_LINE := Color(0.62, 0.92, 1.0, 0.45)
const FLOOR_COLOR := Color("#142229")
const COVER_COLOR := Color("#3c515b")
const TILE := 39.0
const COLUMNS := 24
const ROWS := 16
const ORIGIN := Vector2(44, 72)
const ROOM := Rect2(ORIGIN, Vector2(COLUMNS * TILE, ROWS * TILE))
const DOOR_LOCKED := Color("#ff7279")
const DOOR_OPEN := Color("#6de5a3")
const DOOR_BRANCH := Color("#f2c14e")
const ENTRY_DOOR := Rect2(ORIGIN + Vector2(-0.35, 7.0) * TILE, Vector2(0.7, 2.0) * TILE)
const EXIT_DOOR := Rect2(ORIGIN + Vector2(23.65, 7.0) * TILE, Vector2(0.7, 2.0) * TILE)
const BRANCH_DOOR := Rect2(ORIGIN + Vector2(11.0, -0.35) * TILE, Vector2(2.0, 0.7) * TILE)

static var _floor_tile: ImageTexture
static var _cover_tile: ImageTexture

var room_boxes: Array[Rect2] = []
var room_labels: Array = []
var has_branch := false
## 隐藏岔路：没显出来时只画墙上的裂缝，不能进；branch_revealed 后画成金色暗门。
var branch_hidden := false
var branch_revealed := false:
	set(value):
		branch_revealed = value
		_queue_room_details()
var exit_open := false:
	set(value):
		exit_open = value
		_queue_room_details()
var spawn_marks: Array[Vector2] = []
var spawn_mark_colors: Array[Color] = []
var _spawn_glow_phase := 0.0
var _lighting_enabled := false
var _edge_light: Node2D
var _room_details: Node2D


static func tile_to_px(x: float, y: float) -> Vector2:
	return ORIGIN + Vector2(x, y) * TILE


static func ray_to_room_edge(origin: Vector2, direction: Vector2) -> Vector2:
	var distance := INF
	for axis in range(2):
		if absf(direction[axis]) > 0.0001:
			var edge := ROOM.end[axis] if direction[axis] > 0.0 else ROOM.position[axis]
			distance = minf(distance, (edge - origin[axis]) / direction[axis])
	return (origin + direction * distance).clamp(ROOM.position, ROOM.end)


func _ready() -> void:
	_route_probe.radius = BODY_RADIUS - 0.1
	show_color_zones = false
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	light_mask = RECEIVE_LOCAL_LIGHT
	_edge_light = _create_unshaded_layer("RoomEdgeLight", _draw_edge_light, CanvasItemMaterial.BLEND_MODE_ADD)
	_room_details = _create_unshaded_layer("RoomDetails", _draw_room_details, CanvasItemMaterial.BLEND_MODE_MIX)
	_edge_light.visible = _lighting_enabled
	if _floor_tile == null:
		_floor_tile = _tinted_tile(FLOOR_PATTERN, FLOOR_COLOR, 1.25)
		_cover_tile = _tinted_tile(COVER_PATTERN, COVER_COLOR, 1.10)
	set_process(false)


func set_lighting_enabled(enabled: bool) -> void:
	_lighting_enabled = enabled
	if is_instance_valid(_edge_light):
		_edge_light.visible = enabled
	_queue_room_details()


func _create_unshaded_layer(layer_name: String, render: Callable, blend: CanvasItemMaterial.BlendMode) -> Node2D:
	var layer := Node2D.new()
	layer.name = layer_name
	layer.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
	layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var canvas_material := CanvasItemMaterial.new()
	canvas_material.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	canvas_material.blend_mode = blend
	layer.material = canvas_material
	layer.draw.connect(render)
	add_child(layer)
	return layer


func _queue_room_details() -> void:
	if is_instance_valid(_edge_light):
		_edge_light.queue_redraw()
	if is_instance_valid(_room_details):
		_room_details.queue_redraw()


## 只将源图亮度相对均值的偏差应用到房间原有底色，保留地板和掩体的色调。
static func _tinted_tile(pattern: Texture2D, base: Color, contrast: float) -> ImageTexture:
	var source := pattern.get_image()
	source.convert(Image.FORMAT_RGB8)
	var byte_data := source.get_data()
	var luminance := PackedFloat32Array()
	var pixel_count := source.get_width() * source.get_height()
	luminance.resize(pixel_count)
	var mean := 0.0
	for index in pixel_count:
		var offset := index * 3
		var color := Color8(byte_data[offset], byte_data[offset + 1], byte_data[offset + 2])
		luminance[index] = color.get_luminance()
		mean += luminance[index]
	mean /= pixel_count
	for y in source.get_height():
		for x in source.get_width():
			var shade := 1.0 + (luminance[y * source.get_width() + x] - mean) * contrast
			source.set_pixel(x, y, Color(base.r * shade, base.g * shade, base.b * shade))
	source.resize(int(TILE), int(TILE), Image.INTERPOLATE_NEAREST)
	return ImageTexture.create_from_image(source)


func build_room(cover: Array, labels: Array, branch: bool, hidden := false) -> void:
	room_boxes.clear()
	for entry in cover:
		var box := Rect2(tile_to_px(float(entry[0]), float(entry[1])),
			Vector2(float(entry[2]), float(entry[3])) * TILE)
		room_boxes.append(box)
		_obstacle_walls.append(_add_wall(box))
	_add_wall(Rect2(ROOM.position - Vector2(12, 12), Vector2(ROOM.size.x + 24, 12)))
	_add_wall(Rect2(ROOM.position - Vector2(12, 0), Vector2(12, ROOM.size.y)))
	_add_wall(Rect2(ROOM.end.x, ROOM.position.y, 12, ROOM.size.y))
	_add_wall(Rect2(ROOM.position.x - 12, ROOM.end.y, ROOM.size.x + 24, 12))
	room_labels = labels
	has_branch = branch
	branch_hidden = branch and hidden
	branch_revealed = false
	_build_routes()
	queue_redraw()
	_queue_room_details()


func cover_boxes() -> Array[Rect2]:
	return room_boxes


func play_area() -> Rect2:
	return ROOM


func set_spawn_marks(points: Array[Vector2], colors: Array[Color]) -> void:
	spawn_marks = points
	spawn_mark_colors = colors
	_spawn_glow_phase = 0.0
	set_process(not points.is_empty())
	if is_instance_valid(_room_details):
		_room_details.queue_redraw()


func _process(delta: float) -> void:
	_spawn_glow_phase = fposmod(_spawn_glow_phase + delta * TAU * 2.0, TAU)
	_room_details.queue_redraw()


func _build_routes() -> void:
	_routes.region = Rect2i(0, 0, 43, 30)
	_routes.cell_size = Vector2(CELL_SIZE, CELL_SIZE)
	_routes.offset = _routes.cell_size * 0.5
	_routes.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_routes.update()
	var open_area := ROOM.grow(-CLEARANCE)
	for x in range(_routes.region.size.x):
		for y in range(_routes.region.size.y):
			var cell := Vector2i(x, y)
			var center := _routes.get_point_position(cell)
			var solid := not open_area.has_point(center)
			if not solid:
				for box in room_boxes:
					if box.grow(CLEARANCE).has_point(center):
						solid = true
						break
			if solid:
				_routes.set_point_solid(cell)


func _draw() -> void:
	draw_texture_rect(_floor_tile, ROOM, true)
	for box in room_boxes:
		draw_texture_rect(_cover_tile, box, true)
		draw_rect(box, Color("#788e98"), false, 2.0)


func _draw_edge_light() -> void:
	var corners := [ROOM.position, Vector2(ROOM.end.x, ROOM.position.y), ROOM.end, Vector2(ROOM.position.x, ROOM.end.y)]
	var doors := [BRANCH_DOOR if has_branch and (not branch_hidden or branch_revealed) else Rect2(),
		EXIT_DOOR, Rect2(), ENTRY_DOOR]
	for side in corners.size():
		var start := corners[side] as Vector2
		var direction := (corners[(side + 1) % corners.size()] as Vector2) - start
		var length := direction.length()
		_edge_light.draw_set_transform(start, direction.angle())
		_edge_light.draw_texture_rect(INNER_CORNER, Rect2(Vector2.ZERO, Vector2.ONE * EDGE_DEPTH), false, EDGE_GLOW)
		var door := doors[side] as Rect2
		if door.has_area():
			var center_at := (door.get_center() - start).dot(direction / length)
			var half_width := door.size[side % 2] * 0.5
			_draw_edge_segment(EDGE_DEPTH, center_at - half_width)
			_draw_edge_segment(center_at + half_width, length - EDGE_DEPTH)
		else:
			_draw_edge_segment(EDGE_DEPTH, length - EDGE_DEPTH)
		_edge_light.draw_rect(Rect2(0, 0, EDGE_DEPTH, 1.0), EDGE_LINE)
		_edge_light.draw_rect(Rect2(length - EDGE_DEPTH, 0, EDGE_DEPTH, 1.0), EDGE_LINE)


func _draw_edge_segment(start: float, end: float) -> void:
	_edge_light.draw_texture_rect(INNER_EDGE, Rect2(start, 0, end - start, EDGE_DEPTH), false, EDGE_GLOW)
	_edge_light.draw_rect(Rect2(start, 0, end - start, 1.0), EDGE_LINE)


func _draw_room_details() -> void:
	for entry in room_labels:
		_room_details.draw_string(ThemeDB.fallback_font, tile_to_px(float(entry[0]), float(entry[1])), str(entry[2]),
			HORIZONTAL_ALIGNMENT_LEFT, -1.0, 18, Color("#9fb4bd"))
	for index in range(spawn_marks.size()):
		var tint := spawn_mark_colors[index]
		if tint == ShooterColor.PALETTE[ShooterColor.Hue.BLACK]:
			tint = tint.lightened(0.28)
		var pulse := 0.78 + 0.22 * cos(_spawn_glow_phase)
		ShooterVfx.centered(_room_details, ShooterVfx.SPAWN_GLOW, spawn_marks[index], Vector2(46, 46), Color(tint, pulse))
	if not _lighting_enabled:
		_room_details.draw_rect(ROOM, Color("#6b8691"), false, 2.0)
	_draw_door(ENTRY_DOOR, Color("#6b8691"), GameText.t("入口"))
	_draw_door(EXIT_DOOR, DOOR_OPEN if exit_open else DOOR_LOCKED, GameText.t("出口"))
	if branch_hidden and not branch_revealed:
		_draw_crack(BRANCH_DOOR)
	elif branch_hidden:
		_draw_door(BRANCH_DOOR, DOOR_BRANCH, GameText.t("暗门"))
	elif has_branch:
		_draw_door(BRANCH_DOOR, DOOR_BRANCH if exit_open else DOOR_LOCKED, GameText.t("岔路"))


## 岔路能不能走进去：普通岔路清房后开，隐藏岔路显出暗门后开。
func branch_open() -> bool:
	if not has_branch:
		return false
	return branch_revealed if branch_hidden else exit_open


func _draw_crack(bounds: Rect2) -> void:
	var tint := Color("#8fa6b0")
	var top := bounds.get_center() + Vector2(0.0, -2.0)
	var points := PackedVector2Array([
		top + Vector2(-30.0, -4.0), top + Vector2(-14.0, 3.0), top + Vector2(-4.0, -3.0),
		top + Vector2(8.0, 5.0), top + Vector2(18.0, -2.0), top + Vector2(31.0, 4.0),
	])
	_room_details.draw_polyline(points, tint, 2.0, true)
	_room_details.draw_line(top + Vector2(-4.0, -3.0), top + Vector2(-1.0, 9.0), tint, 1.5, true)
	_room_details.draw_line(top + Vector2(18.0, -2.0), top + Vector2(22.0, 8.0), tint, 1.5, true)


func _draw_door(bounds: Rect2, tint: Color, title: String) -> void:
	_room_details.draw_rect(bounds, Color(tint, 0.35))
	_room_details.draw_rect(bounds, tint, false, 2.0)
	var label_at := bounds.get_center() + Vector2(-30.0, 5.0)
	if bounds.size.x < bounds.size.y:
		label_at = Vector2(bounds.position.x - 30.0 + bounds.size.x * 0.5, bounds.position.y - 6.0)
	_room_details.draw_string(ThemeDB.fallback_font, label_at, title, HORIZONTAL_ALIGNMENT_CENTER, 60.0, 13, tint)
