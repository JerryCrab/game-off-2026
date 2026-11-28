extends SceneTree

const Frames := preload("res://scripts/enemy_body_frames.gd")
const MELEE := preload("res://scenes/melee_enemy.tscn")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for key in Frames.Shape.values():
		var shape: Frames.Shape = key
		var count := Frames.BOSS_FRAMES
		match shape:
			Frames.Shape.SQUARE, Frames.Shape.DIAMOND, Frames.Shape.TRIANGLE, Frames.Shape.BUBBLE:
				count = Frames.SMALL_FRAMES
			Frames.Shape.CORE:
				count = Frames.CORE_FRAMES
		var first := Frames.get_frame(shape, 0)
		_check(Frames.get_frame(shape, count) == first, "Frame cache wraps at %d for shape %d" % [count, shape])
		var valid := true
		for index in count:
			var frame := Frames.get_frame(shape, index)
			valid = valid and frame.fill.get_surface_count() == 1 and _simple_outline(frame.outline)
			if shape == Frames.Shape.BOSS_TRIANGLE:
				valid = valid and frame.second_fill.get_surface_count() == 1
		_check(valid, "Shape %d has valid fills and non-crossing perimeters" % shape)
		if not first.outline.is_empty():
			_check(first.outline != Frames.get_frame(shape, 1).outline, "Shape %d deforms between frames" % shape)

	_check_tail_sweep(Frames.Shape.TRIANGLE, Frames.SMALL_FRAMES, Vector2(-12, -13), Vector2(-12, 13))
	_check_tail_sweep(Frames.Shape.BOSS_TRIANGLE, Frames.BOSS_FRAMES, Frames.TRIANGLE_LEFT, Frames.TRIANGLE_RIGHT)

	var enemy := MELEE.instantiate() as ShooterEnemy
	root.add_child(enemy)
	var collider := enemy.get_child(0) as CollisionShape2D
	var collision := collider.shape as CircleShape2D
	var radius := collision.radius
	var original_frame := enemy.body_frame(Frames.SMALL_FRAMES)
	await create_timer(0.19).timeout
	_check(enemy.body_frame(Frames.SMALL_FRAMES) != original_frame, "A live enemy advances its visual frame")
	paused = true
	var frozen := enemy.body_frame(Frames.SMALL_FRAMES)
	await create_timer(0.22).timeout
	_check(enemy.body_frame(Frames.SMALL_FRAMES) == frozen, "Pausing the game freezes body animation")
	enemy.step_body_animation()
	_check(enemy.body_frame(Frames.SMALL_FRAMES) == (frozen + 1) % Frames.SMALL_FRAMES,
		"Single-step advances one frame while paused")
	paused = false
	await create_timer(0.11).timeout
	_check(enemy.body_frame(Frames.SMALL_FRAMES) != (frozen + 1) % Frames.SMALL_FRAMES,
		"Resuming continues body animation")
	_check(collider.shape == collision and is_equal_approx(collision.radius, radius),
		"Animation leaves the gameplay collision shape intact")
	print("Enemy animation smoke checks: %d total, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


func _check_tail_sweep(shape: Frames.Shape, count: int, upper_corner: Vector2, lower_corner: Vector2) -> void:
	var swept_upper := false
	var swept_lower := false
	for index in count:
		var outline := Frames.get_frame(shape, index).outline
		for point in outline:
			swept_upper = swept_upper or (point.x < upper_corner.x and point.y < upper_corner.y)
			swept_lower = swept_lower or (point.x < lower_corner.x and point.y > lower_corner.y)
	_check(swept_upper and swept_lower, "Shape %d sweeps past both original rear corners across its cycle" % shape)


func _simple_outline(outline: PackedVector2Array) -> bool:
	# 环带由对应的内外采样点成对连接，实心形状额外检查多边形边缘。
	if outline.is_empty():
		return true
	var edges := outline.size() - 1
	if edges < 3 or outline[0] != outline[edges]:
		return false
	for first in edges:
		for second in range(first + 2, edges):
			if first == 0 and second == edges - 1:
				continue
			if Geometry2D.segment_intersects_segment(outline[first], outline[first + 1], outline[second], outline[second + 1]) != null:
				return false
	return true


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAILED: " + description)
