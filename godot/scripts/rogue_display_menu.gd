class_name ShooterRogueDisplayMenu
extends ColorRect

signal back_requested

const DESIGN_SIZE := ShooterRogueHUD.DESIGN_SIZE
const PREFERENCES := "user://rogue-display.cfg"

static var _remembered_size := Vector2i.ZERO
static var _fullscreen := false

var visual_preview := false
var embedded := false

var _mode: OptionButton
var _width: SpinBox
var _height: SpinBox
var _note: Label
var _save_timer: Timer
var _applying := false
var _size_dirty := false


func _ready() -> void:
	hide()
	var parent: Control = self
	if embedded:
		color = Color.TRANSPARENT
		custom_minimum_size.y = 230
	else:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		color = Color(0.035, 0.056, 0.07, 0.86)
		var center := CenterContainer.new()
		add_child(center)
		center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var panel := PanelContainer.new()
		panel.custom_minimum_size.x = 540
		var style := StyleBoxFlat.new()
		style.bg_color = Color("#142128")
		style.border_color = Color("#587780")
		style.set_border_width_all(1)
		style.set_corner_radius_all(8)
		style.content_margin_left = 20
		style.content_margin_top = 16
		style.content_margin_right = 20
		style.content_margin_bottom = 16
		panel.add_theme_stylebox_override("panel", style)
		center.add_child(panel)
		parent = panel
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	parent.add_child(content)
	if embedded:
		content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_label(content, GameText.t("显示设置")).add_theme_font_size_override("font_size", 24)
	var controls := GridContainer.new()
	controls.columns = 2
	controls.add_theme_constant_override("v_separation", 10)
	controls.add_theme_constant_override("h_separation", 24)
	content.add_child(controls)
	_label(controls, GameText.t("显示模式"))
	_mode = OptionButton.new()
	_mode.name = "DisplayMode"
	_mode.add_item(GameText.t("窗口化"))
	_mode.add_item(GameText.t("当前显示器全屏"))
	_mode.item_selected.connect(func(_index: int) -> void: _update_edits())
	controls.add_child(_mode)
	_width = _dimension(controls, GameText.t("窗口宽度"), "WindowWidth")
	_height = _dimension(controls, GameText.t("窗口高度"), "WindowHeight")
	_note = _label(content, "")
	var actions := HBoxContainer.new()
	content.add_child(actions)
	var apply := _button(actions, GameText.t("应用并预览"), "ApplyDisplay")
	apply.pressed.connect(_apply_edits)
	apply.disabled = visual_preview
	if not embedded:
		_button(actions, GameText.t("返回"), "BackDisplay").pressed.connect(back_requested.emit)
	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.wait_time = 0.45
	_save_timer.timeout.connect(_save_preferences)
	add_child(_save_timer)
	if not visual_preview and DisplayServer.get_name() != "headless":
		_initialize_preferences()
		get_window().size_changed.connect(_on_resize)


func _label(parent: Control, text: String) -> Label:
	var label := Label.new()
	label.text = text
	parent.add_child(label)
	return label


func _button(parent: Control, text: String, id: String) -> Button:
	var button := Button.new()
	button.name = id
	button.text = text
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size.y = 36
	parent.add_child(button)
	return button


func _dimension(parent: Control, title: String, id: String) -> SpinBox:
	_label(parent, title)
	var input := SpinBox.new()
	input.name = id
	input.min_value = 1
	input.max_value = 16384
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	input.suffix = "px"
	input.get_line_edit().accessibility_name = title
	parent.add_child(input)
	return input


func open() -> void:
	var fullscreen := _is_fullscreen()
	_mode.select(1 if fullscreen else 0)
	var available := _usable_size()
	_width.max_value = available.x
	_height.max_value = available.y
	_width.min_value = mini(480, available.x)
	_height.min_value = mini(300, available.y)
	var size_to_show := _remembered_size if fullscreen else get_window().size
	_width.value = size_to_show.x
	_height.value = size_to_show.y
	_update_edits()
	_note.text = GameText.f("显示器可用窗口区域 %d × %d px", [available.x, available.y])
	show()
	_mode.grab_focus()


func close_popup() -> bool:
	if not _mode.get_popup().visible:
		return false
	_mode.get_popup().hide()
	return true


func _update_edits() -> void:
	_width.editable = _mode.selected == 0
	_height.editable = _mode.selected == 0


func _apply_edits() -> void:
	_width.apply()
	_height.apply()
	if DisplayServer.get_name() == "headless":
		return
	_save_timer.stop()
	if not _is_fullscreen():
		_remembered_size = _clamp_size(get_window().size)
	if _mode.selected == 0:
		_remembered_size = _clamp_size(Vector2i(int(_width.value), int(_height.value)))
	_fullscreen = _mode.selected == 1
	_apply_window()
	_note.text = GameText.t("已应用 · 战斗使用原有逻辑像素")
	_save_preferences()


func _initialize_preferences() -> void:
	var usable := _usable_size()
	get_window().min_size = Vector2i(mini(480, usable.x), mini(300, usable.y))
	if _remembered_size == Vector2i.ZERO:
		var config := ConfigFile.new()
		config.load(PREFERENCES)
		var available := _usable_size()
		var factor := minf(1.0, minf(float(available.x) / DESIGN_SIZE.x, float(available.y) / DESIGN_SIZE.y))
		var fallback := Vector2i(Vector2(DESIGN_SIZE) * factor)
		var stored: Variant = config.get_value("window", "size", fallback)
		_remembered_size = _clamp_size(stored if stored is Vector2i else fallback)
		_fullscreen = config.get_value("window", "fullscreen", false) == true
		_apply_window()


func _apply_window() -> void:
	var window := get_window()
	_applying = true
	if _fullscreen:
		window.mode = Window.MODE_FULLSCREEN
	else:
		var was_fullscreen := _is_fullscreen()
		var usable := DisplayServer.screen_get_usable_rect(window.current_screen)
		window.mode = Window.MODE_WINDOWED
		window.size = _remembered_size
		if was_fullscreen or usable.size.x > 0:
			# Position once on apply so a larger size does not extend past the screen edge.
			window.position = usable.position + (usable.size - _remembered_size) / 2
	_applying = false


func _is_fullscreen() -> bool:
	return get_window().mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]


func _usable_size() -> Vector2i:
	if DisplayServer.get_name() == "headless":
		return DESIGN_SIZE
	var region := DisplayServer.screen_get_usable_rect(get_window().current_screen).size
	if region.x <= 0 or region.y <= 0:
		return DESIGN_SIZE
	return Vector2i(maxi(1, region.x - 16), maxi(1, region.y - 48))


func _clamp_size(requested: Vector2i) -> Vector2i:
	var available := _usable_size()
	return Vector2i(clampi(requested.x, mini(480, available.x), available.x),
		clampi(requested.y, mini(300, available.y), available.y))


func _on_resize() -> void:
	if _applying or get_window().mode != Window.MODE_WINDOWED:
		return
	_remembered_size = _clamp_size(get_window().size)
	_size_dirty = true
	if visible and _mode.selected == 0:
		_width.value = _remembered_size.x
		_height.value = _remembered_size.y
	_save_timer.start()


func _save_preferences() -> void:
	_size_dirty = false
	var config := ConfigFile.new()
	config.set_value("window", "size", _remembered_size)
	config.set_value("window", "fullscreen", _fullscreen)
	if config.save(PREFERENCES) != OK:
		_note.text = GameText.t("已预览 · 当前环境无法保存显示偏好")


func _exit_tree() -> void:
	if _size_dirty:
		_save_preferences()
