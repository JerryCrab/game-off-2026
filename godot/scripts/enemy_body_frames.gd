class_name ShooterEnemyBodyFrames
extends RefCounted
## 每种形状只生成一次。帧只包含局部几何，颜色与朝向由战斗节点提供。

enum Shape { SQUARE, DIAMOND, TRIANGLE, BOSS_TRIANGLE, TIDE_OUTER, TIDE_INNER, VINE_CELL, CORE, BUBBLE }

const SMALL_FRAMES := 6
const BOSS_FRAMES := 12
const CORE_FRAMES := 16
const SMALL_FPS := 11.0
const BOSS_FPS := 14.0
const TRIANGLE_TIP := Vector2(39, 0)
const TRIANGLE_LEFT := Vector2(-28, -30)
const TRIANGLE_RIGHT := Vector2(-28, 30)
const TRIANGLE_REAR := Vector2(-28, 0)
const TIDE_RADIUS := 46.0
const VINE_RADIUS := 20.0
const BUBBLE_RADIUS := 12.0
const CORE_SPIKES := 10
const CURVE_STEPS := 48


class Frame:
	var fill: ArrayMesh
	var second_fill: ArrayMesh
	var outline: PackedVector2Array


static var _cache: Dictionary[Shape, Array] = {}


static func get_frame(shape: Shape, index: int) -> Frame:
	if not _cache.has(shape):
		_cache[shape] = _build(shape)
	var frames: Array = _cache[shape]
	return frames[posmod(index, frames.size())]


static func _build(shape: Shape) -> Array[Frame]:
	var count := BOSS_FRAMES
	match shape:
		Shape.SQUARE, Shape.DIAMOND, Shape.TRIANGLE, Shape.BUBBLE: count = SMALL_FRAMES
		Shape.CORE: count = CORE_FRAMES
	var frames: Array[Frame] = []
	var rng := RandomNumberGenerator.new()
	var seed_value := 827 + int(shape)
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 0.085
	for index in count:
		rng.seed = seed_value
		var time := index * TAU / count
		var frame := Frame.new()
		match shape:
			Shape.SQUARE:
				var corners := PackedVector2Array([Vector2(-12, -12), Vector2(12, -12), Vector2(12, 12), Vector2(-12, 12)])
				_solid(frame, _quadrilateral(corners, time, rng))
			Shape.DIAMOND:
				var corners := PackedVector2Array([Vector2(16, 0), Vector2(0, 16), Vector2(-16, 0), Vector2(0, -16)])
				_solid(frame, _quadrilateral(corners, time, rng))
			Shape.TRIANGLE:
				_triangle(frame, Vector2(17, 0), Vector2(-12, -13), Vector2(-12, 13), time, rng)
			Shape.BOSS_TRIANGLE:
				_triangle(frame, TRIANGLE_TIP, TRIANGLE_LEFT, TRIANGLE_RIGHT, time, rng, noise)
			Shape.TIDE_OUTER:
				_band(frame, TIDE_RADIUS, 8.0, 1.85, time, noise)
			Shape.TIDE_INNER:
				_band(frame, 31.5, 7.0, 1.25, time, noise)
			Shape.VINE_CELL:
				_solid(frame, _curve(VINE_RADIUS, 1.7, time), time, noise)
			Shape.CORE:
				_solid(frame, _star(time, rng), time, noise)
			Shape.BUBBLE:
				_solid(frame, _curve(BUBBLE_RADIUS, 0.8, time))
		frames.append(frame)
	return frames


static func _quadrilateral(corners: PackedVector2Array, time: float, rng: RandomNumberGenerator) -> PackedVector2Array:
	var points := PackedVector2Array()
	for edge in corners.size():
		var start := corners[edge]
		points.append(start)
		points.append_array(_edge(start, corners[(edge + 1) % corners.size()], time, rng))
	return points


static func _edge(
	start: Vector2, finish: Vector2, time: float, rng: RandomNumberGenerator, sharp := false
) -> PackedVector2Array:
	var points := PackedVector2Array()
	var tangent := finish - start
	var normal := tangent.orthogonal().normalized()
	if normal.dot(start + finish) < 0.0:
		normal = -normal
	for group in 2:
		var middle := 0.29 + 0.39 * group + rng.randf_range(-0.035, 0.035)
		var width := rng.randf_range(0.085, 0.115)
		var phase := rng.randf_range(0.0, TAU)
		var wave := sin(time + phase) * 0.83 + sin(2.0 * time - phase) * 0.17
		var tip := middle
		var back := middle + width
		if sharp:
			# 沿斜边向尾部延展。前一根尖刺保留间距，后一根可以掠过底角。
			if group == 0:
				back = middle + 0.025
			var sweep := 0.18 if group == 0 else 0.66
			tip = minf(middle + sweep * maxf(0.0, wave), 1.22)
			wave *= 0.52 if wave >= 0.0 else 0.58
		points.append(start.lerp(finish, middle - width))
		points.append(start.lerp(finish, tip) + normal * tangent.length() * 0.10 * wave)
		points.append(start.lerp(finish, back))
	return points


static func _triangle(
	frame: Frame, tip: Vector2, left: Vector2, right: Vector2, time: float,
	rng: RandomNumberGenerator, noise: FastNoiseLite = null
) -> void:
	var upper := _edge(tip, left, time, rng, true)
	var lower := _edge(tip, right, time, rng, true)
	lower.reverse()
	var perimeter := PackedVector2Array([tip])
	perimeter.append_array(upper)
	perimeter.append(left)
	perimeter.append(right)
	perimeter.append_array(lower)
	if noise == null:
		_solid(frame, perimeter)
		return
	var rear := (left + right) * 0.5
	var red := PackedVector2Array([tip])
	red.append_array(upper)
	red.append_array(PackedVector2Array([left, rear]))
	var blue := PackedVector2Array([tip, rear, right])
	blue.append_array(lower)
	frame.fill = _polygon_mesh(red, time, noise)
	frame.second_fill = _polygon_mesh(blue, time, noise)
	frame.outline = _closed(perimeter)


static func _curve(radius: float, amplitude: float, time: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for index in CURVE_STEPS:
		var angle := index * TAU / CURVE_STEPS
		var ripple := 0.53 * sin(3.0 * angle + time) + 0.31 * sin(5.0 * angle - time) + 0.16 * cos(7.0 * angle + 2.0 * time)
		points.append(Vector2.from_angle(angle) * (radius + amplitude * ripple))
	return points


static func _band(frame: Frame, radius: float, thickness: float, amplitude: float, time: float, noise: FastNoiseLite) -> void:
	var outer := _curve(radius, amplitude, time)
	var inner := _curve(radius - thickness, amplitude, time)
	var vertices := outer.duplicate()
	vertices.append_array(inner)
	var indices := PackedInt32Array()
	for index in CURVE_STEPS:
		var next := (index + 1) % CURVE_STEPS
		indices.append_array(PackedInt32Array([index, next, next + CURVE_STEPS, index, next + CURVE_STEPS, index + CURVE_STEPS]))
	frame.fill = _mesh(vertices, indices, time, noise)


static func _star(time: float, rng: RandomNumberGenerator) -> PackedVector2Array:
	var points := PackedVector2Array()
	var step := TAU / CORE_SPIKES
	for index in CORE_SPIKES:
		var angle := index * step
		var phase := rng.randf_range(0.0, TAU)
		var pivot := angle + step * 0.17 * sin(time + phase)
		var half_width := step * (0.22 + 0.065 * cos(time - phase))
		var length := 41.0 + 5.5 * sin(time * 2.0 + phase) + 2.0 * cos(time - phase)
		points.append(Vector2.from_angle(pivot - half_width) * 25.0)
		points.append(Vector2.from_angle(pivot) * length)
		points.append(Vector2.from_angle(pivot + half_width) * 25.0)
	return points


static func _solid(frame: Frame, points: PackedVector2Array, time := 0.0, noise: FastNoiseLite = null) -> void:
	frame.fill = _polygon_mesh(points, time, noise)
	frame.outline = _closed(points)


static func _closed(points: PackedVector2Array) -> PackedVector2Array:
	var outline := points.duplicate()
	outline.append(points[0])
	return outline


static func _polygon_mesh(points: PackedVector2Array, time: float, noise: FastNoiseLite) -> ArrayMesh:
	var faces := Geometry2D.triangulate_polygon(points)
	if noise == null:
		return _mesh(points, faces, time, noise)
	var vertices := points.duplicate()
	var indices := PackedInt32Array()
	# 每个三角面的内部也采样明暗，避免纹理只出现在外缘。
	for offset in range(0, faces.size(), 3):
		var a := faces[offset]
		var b := faces[offset + 1]
		var c := faces[offset + 2]
		var center := vertices.size()
		vertices.append((points[a] + points[b] + points[c]) / 3.0)
		indices.append_array(PackedInt32Array([a, b, center, b, c, center, c, a, center]))
	return _mesh(vertices, indices, time, noise)


static func _mesh(points: PackedVector2Array, indices: PackedInt32Array, time: float, noise: FastNoiseLite) -> ArrayMesh:
	var surface: Array = []
	surface.resize(Mesh.ARRAY_MAX)
	surface[Mesh.ARRAY_VERTEX] = points
	surface[Mesh.ARRAY_INDEX] = indices
	if noise != null:
		var colors := PackedColorArray()
		var drift := Vector2.from_angle(time) * 4.0
		for point in points:
			var sample := noise.get_noise_2dv(point + drift)
			var shade := clampf(0.9 + 0.20 * sample, 0.78, 1.0)
			colors.append(Color(shade, shade, shade))
		surface[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface)
	return mesh
