class_name ShooterVfx
extends RefCounted
## 只负责在现有 CanvasItem 上叠加贴图，伤害、时长和范围仍由调用者控制。

const SLASH_NARROW := preload("res://resources/vfx/brackeys/particles/slash_03_a.png")
const SLASH_WIDE := preload("res://resources/vfx/brackeys/particles/slash_04_a.png")
const RING := preload("res://resources/vfx/brackeys/particles/circle_02_a.png")
const TRACE := preload("res://resources/vfx/brackeys/particles/trace_01_a.png")
const DASH_TRACE := preload("res://resources/vfx/brackeys/particles/trace_06_a.png")
const SWIRL := preload("res://resources/vfx/brackeys/particles/twirl_02_a.png")
const VORTEX := preload("res://resources/vfx/brackeys/predrawn/vortex_6x5.png")
const SPAWN_GLOW := preload("res://resources/vfx/brackeys/particles/spotlight_01_a.png")
const LASER := preload("res://resources/vfx/brackeys/particles/spark_07_a.png")
const FIREBALL := preload("res://resources/vfx/brackeys/predrawn/fire_point_6x5.png")
const FIRE_RING := preload("res://resources/vfx/brackeys/predrawn/fire_ring_6x5.png")
const FIREBALL_NEUTRAL := preload("res://resources/vfx/brackeys/predrawn/fire_point_neutral_6x5.png")
const FIRE_RING_NEUTRAL := preload("res://resources/vfx/brackeys/predrawn/fire_ring_neutral_6x5.png")
const CHARGE := preload("res://resources/vfx/brackeys/predrawn/charge_7x6.png")
const IMPACT_SPARK := preload("res://resources/vfx/light-particle-pack-v1/spark_streak_256.png")
const STATE_BACKLIGHT := preload("res://resources/vfx/light-particle-pack-v1/radial_soft_256.png")
const STATE_STAR := preload("res://resources/vfx/light-particle-pack-v1/flare_star4_256.png")
const PLAYER_GLOW := preload("res://resources/vfx/free-textures-of-light/player-glow.png")
const VINE_TILES := preload("res://resources/vfx/alien-plant/tiles.png")
const WATERFALL := preload("res://resources/vfx/waterfall/waterfall.png")
const RING_REGION := Rect2(6, 0, 482, 449)


static var _vortex_gradient: Texture2D
static var _vine_pattern: Texture2D

static func centered(canvas: CanvasItem, texture: Texture2D, at: Vector2, size: Vector2,
		tint: Color, angle := 0.0) -> void:
	if angle == 0.0:
		canvas.draw_texture_rect(texture, Rect2(at - size * 0.5, size), false, tint)
		return
	canvas.draw_set_transform(at, angle)
	canvas.draw_texture_rect(texture, Rect2(-size * 0.5, size), false, tint)
	canvas.draw_set_transform(Vector2.ZERO)


static func ring(canvas: CanvasItem, at: Vector2, radius: float, tint: Color) -> void:
	var size := Vector2.ONE * radius * 2.0
	canvas.draw_texture_rect_region(RING, Rect2(at - size * 0.5, size), RING_REGION, tint)


static func shot_trace(canvas: CanvasItem, at: Vector2, size: Vector2, angle: float, tint: Color) -> void:
	canvas.draw_set_transform(at, angle + PI * 0.5)
	canvas.draw_texture_rect_region(TRACE, Rect2(-size * 0.5, size), Rect2(216, 2, 80, 504), tint)
	canvas.draw_set_transform(Vector2.ZERO)


static func vortex_swirl(canvas: CanvasItem, radius: float, angle: float, tint: Color) -> void:
	if _vortex_gradient == null:
		_vortex_gradient = _build_vortex_gradient()
	centered(canvas, _vortex_gradient, Vector2.ZERO, Vector2.ONE * radius * 1.88, tint, angle)


## 保留旋流原有的透明度，以半径控制明度，让内侧沉下去，外侧亮起来。
static func _build_vortex_gradient() -> ImageTexture:
	var image := SWIRL.get_image().duplicate() as Image
	image.convert(Image.FORMAT_RGBA8)
	image.resize(256, 256, Image.INTERPOLATE_BILINEAR)
	var center := Vector2(image.get_size()) * 0.5
	for y in image.get_height():
		for x in image.get_width():
			var pixel := image.get_pixel(x, y)
			var distance := center.distance_to(Vector2(x, y) + Vector2(0.5, 0.5)) / center.x
			var shade := lerpf(0.28, 1.0, smoothstep(0.10, 0.90, distance))
			image.set_pixel(x, y, Color(pixel.r * shade, pixel.g * shade, pixel.b * shade, pixel.a))
	return ImageTexture.create_from_image(image)


static func vortex_core(canvas: CanvasItem, radius: float, angle: float, tint: Color) -> void:
	var size := Vector2.ONE * radius * 2.0
	# 第 9 格是面积稳定的实心蓝色漩涡，按本体核心的范围绘制。
	canvas.draw_set_transform(Vector2.ZERO, angle)
	canvas.draw_texture_rect_region(VORTEX, Rect2(-size * 0.5, size), Rect2(860, 438, 418, 420), tint)
	canvas.draw_set_transform(Vector2.ZERO)


static func vine_strip(canvas: CanvasItem, start: Vector2, end: Vector2, width: float, tint: Color) -> void:
	var direction := end - start
	var length := direction.length()
	if length <= 0.0 or width <= 0.0:
		return
	if _vine_pattern == null:
		_vine_pattern = _build_vine_pattern()
	var source_size := _vine_pattern.get_size()
	var scale := width / source_size.x
	canvas.draw_set_transform(start, direction.angle() - PI * 0.5, Vector2.ONE * scale)
	canvas.draw_texture_rect(_vine_pattern, Rect2(-source_size.x * 0.5, 0.0, source_size.x, length / scale),
		true, tint)
	canvas.draw_set_transform(Vector2.ZERO)


## 去掉浅色底，保留枝叶的两档明暗。纵向拼接原片和镜像，首尾接缝使用同一行像素。
static func _build_vine_pattern() -> ImageTexture:
	var strip := VINE_TILES.get_image().get_region(Rect2i(96, 0, 32, 96))
	var width := strip.get_width()
	var height := strip.get_height()
	var pattern := Image.create_empty(width, height * 2, false, Image.FORMAT_RGBA8)
	for y in height:
		for x in width:
			var leaf := strip.get_pixel(x, y)
			var coverage := 1.0 - smoothstep(135.0, 190.0, float(leaf.g8))
			var shade := lerpf(0.50, 1.0, smoothstep(63.0, 135.0, float(leaf.g8)))
			var edge := smoothstep(0.0, 3.0, float(mini(x, width - 1 - x)))
			var color := Color(shade, shade, shade, leaf.a * coverage * edge)
			pattern.set_pixel(x, y, color)
			pattern.set_pixel(x, pattern.get_height() - 1 - y, color)
	return ImageTexture.create_from_image(pattern)


static func slash(canvas: CanvasItem, at: Vector2, angle: float, reach: float,
		half_angle: float, heavy: bool, tint: Color) -> void:
	var start := cos(half_angle) * reach
	var vertical := sin(minf(half_angle, PI * 0.5)) * reach
	var width := reach - start
	if heavy:
		# 宽弧原图朝上，绕挥砍轴旋转后朝右。
		canvas.draw_set_transform(at, angle + PI * 0.5)
		canvas.draw_texture_rect_region(SLASH_WIDE, Rect2(-vertical, -reach, vertical * 2.0, width),
			Rect2(24, 178, 465, 154), tint)
	else:
		canvas.draw_set_transform(at, angle)
		canvas.draw_texture_rect_region(SLASH_NARROW, Rect2(start, -vertical, width, vertical * 2.0),
			Rect2(194, 37, 125, 438), tint)
	canvas.draw_set_transform(Vector2.ZERO)


static func sheet_frame(canvas: CanvasItem, texture: Texture2D, grid: Vector2i,
		frame: int, at: Vector2, size: Vector2, tint: Color) -> void:
	var cell := Vector2i(texture.get_size()) / grid
	var tile := Vector2i(frame % grid.x, frame / grid.x)
	canvas.draw_texture_rect_region(texture, Rect2(at - size * 0.5, size),
		Rect2(Vector2(tile * cell), Vector2(cell)), tint)
