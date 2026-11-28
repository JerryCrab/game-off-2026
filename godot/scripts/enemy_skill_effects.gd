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
		var tint := Color(Color("#ffc58e"), 0.86 * (1.0 - age))
		var side := trace.direction.orthogonal() * (7.0 + 7.0 * age)
		for sign_value: float in [-1.0, 1.0]:
			var angle := trace.direction.angle() + PI * 0.5 - sign_value * 0.24
			ShooterVfx.centered(self, ShooterVfx.DASH_TRACE, center + side * sign_value,
				Vector2(18, 31 + age * 15.0), tint, angle)
	for burst: ColorBurst in _bursts:
		var age := burst.age / BURST_LIFETIME
		var expansion := 1.0 - (1.0 - age) * (1.0 - age)
		var radius := 17.0 + 47.0 * expansion
		var tint := Color(burst.tint, 0.95 * (1.0 - age))
		ShooterVfx.ring(self, burst.center, radius, tint)
		for index in range(8):
			var direction := Vector2.from_angle(TAU * float(index) / 8.0 + PI * 0.125)
			draw_line(burst.center + direction * (radius + 3.0),
				burst.center + direction * (radius + 9.0), tint, 2.0, true)
