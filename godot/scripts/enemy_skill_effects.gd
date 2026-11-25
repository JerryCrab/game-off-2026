class_name ShooterEnemySkillEffects
extends Node2D

const TRAIL_LIFETIME := 0.28
const BURST_LIFETIME := 0.44
const MAX_TRAILS := 384
const MAX_BURSTS := 64

class DashTrace:
	var center: Vector2
	var direction: Vector2
	var age := 0.0

	func _init(at: Vector2, travel: Vector2) -> void:
		center = at
		direction = travel

class ColorBurst:
	var center: Vector2
	var tint: Color
	var age := 0.0

	func _init(at: Vector2, color: Color) -> void:
		center = at
		tint = color

var _traces: Array[DashTrace]
var _bursts: Array[ColorBurst]


func _ready() -> void:
	z_index = 1
	set_process(false)


func add_dash_travel(origin: Vector2, destination: Vector2) -> void:
	var start := to_local(origin)
	var end := to_local(destination)
	var travel := end - start
	if travel.is_zero_approx():
		return
	var direction := travel.normalized()
	var length := travel.length()
	var sample_count := ceili(length / 14.0)
	for index in range(sample_count):
		if _traces.size() == MAX_TRAILS:
			_traces.pop_front()
		var center := start + travel * (float(index) / sample_count)
		_traces.append(DashTrace.new(center, direction))
	set_process(true)
	queue_redraw()


func add_recolor(origin: Vector2, hue: ShooterColor.Hue) -> void:
	if _bursts.size() == MAX_BURSTS:
		_bursts.pop_front()
	_bursts.append(ColorBurst.new(to_local(origin), ShooterColor.PALETTE[hue]))
	set_process(true)
	queue_redraw()


func clear() -> void:
	_traces.clear()
	_bursts.clear()
	set_process(false)
	queue_redraw()


func _process(delta: float) -> void:
	for index in range(_traces.size() - 1, -1, -1):
		_traces[index].age += delta
		if _traces[index].age >= TRAIL_LIFETIME:
			_traces.remove_at(index)
	for index in range(_bursts.size() - 1, -1, -1):
		_bursts[index].age += delta
		if _bursts[index].age >= BURST_LIFETIME:
			_bursts.remove_at(index)
	if _traces.is_empty() and _bursts.is_empty():
		set_process(false)
	queue_redraw()


func _draw() -> void:
	for trace: DashTrace in _traces:
		var age := trace.age / TRAIL_LIFETIME
		var center := trace.center - trace.direction * (3.0 + 13.0 * age)
		var back_angle := trace.direction.angle() + PI
		var tint := Color(Color("#ffc58e"), 0.82 * (1.0 - age))
		draw_arc(center, 11.0 + 8.0 * age, back_angle - 0.83, back_angle + 0.83, 12, tint,
			2.5 - 1.3 * age, true)
	for burst: ColorBurst in _bursts:
		var age := burst.age / BURST_LIFETIME
		var expansion := 1.0 - (1.0 - age) * (1.0 - age)
		var radius := 17.0 + 47.0 * expansion
		var tint := Color(burst.tint, 0.95 * (1.0 - age))
		draw_circle(burst.center, radius, tint, false, 3.2 - 1.4 * age, true)
		for index in range(8):
			var direction := Vector2.from_angle(TAU * float(index) / 8.0 + PI * 0.125)
			draw_line(burst.center + direction * (radius + 3.0),
				burst.center + direction * (radius + 9.0), tint, 2.0, true)
