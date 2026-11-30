class_name ShooterRingFx
extends Node2D
## 一圈向外扩散的光环，用于「冲击波！」和「连锁反应」的爆炸。自己播完就删掉。

var radius := 120.0
var tint := Color.WHITE
var duration := 0.3
var _age := 0.0


static func spawn(parent: Node, at: Vector2, ring_radius: float, color: Color, seconds := 0.3) -> ShooterRingFx:
	var ring := ShooterRingFx.new()
	ring.radius = ring_radius
	ring.tint = color
	ring.duration = seconds
	ring.z_index = 3
	parent.add_child(ring)
	ring.global_position = at
	return ring


func _process(delta: float) -> void:
	_age += delta
	if _age >= duration:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var progress := clampf(_age / duration, 0.0, 1.0)
	var fade := 1.0 - progress
	var current := lerpf(radius * 0.25, radius, progress)
	draw_circle(Vector2.ZERO, current, Color(tint, 0.14 * fade), true, -1.0, true)
	draw_arc(Vector2.ZERO, current, 0.0, TAU, 48, Color(tint, 0.9 * fade), 4.0 * fade + 1.0, true)
	draw_arc(Vector2.ZERO, current * 0.8, 0.0, TAU, 40, Color(tint.lightened(0.4), 0.5 * fade), 2.0, true)
