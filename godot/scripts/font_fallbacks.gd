extends Node

const SIMPLIFIED_CHINESE_PATH := "res://resources/fonts/NotoSansSC-Regular.otf"


func _enter_tree() -> void:
	var chinese := load(SIMPLIFIED_CHINESE_PATH) as Font
	if chinese == null:
		return
	# The shared font serves both Control themes and CanvasItem draw_string() calls.
	var font := ThemeDB.fallback_font
	var fallbacks := font.fallbacks
	fallbacks.append(chinese)
	font.fallbacks = fallbacks
