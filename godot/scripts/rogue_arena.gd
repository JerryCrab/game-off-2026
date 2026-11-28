class_name RogueArena
extends ShooterArena
## 肉鸽测试用的房间场地。房间统一 24×16 格，1 格 39 px，正好放进 1024×720 视口。

const FLOOR_PATTERN := preload("res://resources/textures/bat/texture221.png")
const COVER_PATTERN := preload("res://resources/textures/bat/texture25.png")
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
const EXIT_DOOR := Rect2(ORIGIN + Vector2(23.65, 7.0) * TILE, Vector2(0.7, 2.0) * TILE)
const BRANCH_DOOR := Rect2(ORIGIN + Vector2(11.0, -0.35) * TILE, Vector2(2.0, 0.7) * TILE)

static var _floor_tile: ImageTexture
static var _cover_tile: ImageTexture

var room_boxes: Array[Rect2] = []
var room_labels: Array = []
var has_branch := false
## 隐藏岔路：没显出来时只画墙上的裂缝，不能进；branch_revealed 后画成金色暗门。
var branch_hidden := false
var branch_revealed := false
var exit_open := false
var spawn_marks: Array[Vector2] = []
var spawn_mark_colors: Array[Color] = []
var _spawn_glow_phase := 0.0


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
	if _floor_tile == null:
		_floor_tile = _tinted_tile(FLOOR_PATTERN, FLOOR_COLOR, 1.25)
		_cover_tile = _tinted_tile(COVER_PATTERN, COVER_COLOR, 1.10)
	set_process(false)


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


func cover_boxes() -> Array[Rect2]:
	return room_boxes


func play_area() -> Rect2:
	return ROOM


func set_spawn_marks(points: Array[Vector2], colors: Array[Color]) -> void:
	spawn_marks = points
	spawn_mark_colors = colors
	_spawn_glow_phase = 0.0
	set_process(not points.is_empty())
	queue_redraw()


func _process(delta: float) -> void:
	_spawn_glow_phase = fposmod(_spawn_glow_phase + delta * TAU * 2.0, TAU)
	queue_redraw()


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
	var grid_color := Color("#1c2e36")
	for column in range(1, COLUMNS):
		var x := ROOM.position.x + column * TILE
		draw_line(Vector2(x, ROOM.position.y), Vector2(x, ROOM.end.y), grid_color)
	for row in range(1, ROWS):
		var y := ROOM.position.y + row * TILE
		draw_line(Vector2(ROOM.position.x, y), Vector2(ROOM.end.x, y), grid_color)
	for entry in room_labels:
		draw_string(ThemeDB.fallback_font, tile_to_px(float(entry[0]), float(entry[1])), str(entry[2]),
			HORIZONTAL_ALIGNMENT_LEFT, -1.0, 18, Color("#9fb4bd"))
	for index in range(spawn_marks.size()):
		var tint := spawn_mark_colors[index]
		if tint == ShooterColor.PALETTE[ShooterColor.Hue.BLACK]:
			tint = tint.lightened(0.28)
		var pulse := 0.78 + 0.22 * cos(_spawn_glow_phase)
		ShooterVfx.centered(self, ShooterVfx.SPAWN_GLOW, spawn_marks[index], Vector2(46, 46), Color(tint, pulse))
	for box in room_boxes:
		draw_texture_rect(_cover_tile, box, true)
		draw_rect(box, Color("#788e98"), false, 2.0)
	draw_rect(ROOM, Color("#6b8691"), false, 2.0)
	_draw_door(Rect2(tile_to_px(-0.35, 7.0), Vector2(0.7, 2.0) * TILE), Color("#6b8691"), "入口")
	_draw_door(EXIT_DOOR, DOOR_OPEN if exit_open else DOOR_LOCKED, "出口")
	if branch_hidden and not branch_revealed:
		_draw_crack(BRANCH_DOOR)
	elif branch_hidden:
		_draw_door(BRANCH_DOOR, DOOR_BRANCH, "暗门")
	elif has_branch:
		_draw_door(BRANCH_DOOR, DOOR_BRANCH if exit_open else DOOR_LOCKED, "岔路")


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
	draw_polyline(points, tint, 2.0, true)
	draw_line(top + Vector2(-4.0, -3.0), top + Vector2(-1.0, 9.0), tint, 1.5, true)
	draw_line(top + Vector2(18.0, -2.0), top + Vector2(22.0, 8.0), tint, 1.5, true)


func _draw_door(bounds: Rect2, tint: Color, title: String) -> void:
	draw_rect(bounds, Color(tint, 0.35))
	draw_rect(bounds, tint, false, 2.0)
	var label_at := bounds.get_center() + Vector2(-30.0, 5.0)
	if bounds.size.x < bounds.size.y:
		label_at = Vector2(bounds.position.x - 30.0 + bounds.size.x * 0.5, bounds.position.y - 6.0)
	draw_string(ThemeDB.fallback_font, label_at, title, HORIZONTAL_ALIGNMENT_CENTER, 60.0, 13, tint)
