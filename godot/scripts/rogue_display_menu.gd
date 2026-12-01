class_name ShooterRogueDisplayMenu
extends PanelContainer

signal back_requested

const DESIGN_SIZE := ShooterRogueHUD.DESIGN_SIZE
const PAGE_MIN_HEIGHT := 300.0
const ACTION_SIZE := Vector2(132, 36)
const ACTION_GAP := 16
const PREFERENCES := "user://rogue-display.cfg"
const EMBEDDED_NOTE := "当前由 Godot 编辑器控制窗口。请在 Game 菜单关闭下次运行时嵌入游戏，然后重新运行以更改显示设置。"
const WEB_NOTE := "网页版的显示尺寸由页面决定。可使用游戏页面的全屏按钮。"
const DEFAULT_SIZE := Vector2i(1280, 720)
const RESOLUTIONS: Array[Vector2i] = [
	Vector2i(640, 360), Vector2i(960, 540), Vector2i(1024, 768), Vector2i(1280, 720),
	Vector2i(1280, 800), Vector2i(1440, 900), Vector2i(1600, 900), Vector2i(1920, 1080),
]

static var _remembered_size := Vector2i.ZERO
static var _fullscreen := false

var visual_preview := false
var embedded := false

var _mode: OptionButton
var _resolution: OptionButton
var _note: Label
var _note_key := ""
var _volume: HSlider
var _volume_value: Label
var _volume_dragging := false


func _ready() -> void:
	hide()
	var parent: Control = self
	if embedded:
		add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	else:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var backdrop := StyleBoxFlat.new()
		backdrop.bg_color = Color(0.035, 0.056, 0.07, 0.86)
		add_theme_stylebox_override("panel", backdrop)
		var center := CenterContainer.new()
		add_child(center)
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
	content.custom_minimum_size.y = PAGE_MIN_HEIGHT
	content.add_theme_constant_override("separation", 16)
	parent.add_child(content)
	_label(content, "显示设置").add_theme_font_size_override("font_size", 24)
	var controls := GridContainer.new()
	controls.columns = 2
	controls.add_theme_constant_override("v_separation", 10)
	controls.add_theme_constant_override("h_separation", 24)
	content.add_child(controls)
	_label(controls, "显示模式")
	_mode = OptionButton.new()
	_mode.name = "DisplayMode"
	_mode.add_item(GameText.t("窗口化"))
	_mode.add_item(GameText.t("当前显示器全屏"))
	_mode.disabled = OS.has_feature("web") or Engine.is_embedded_in_editor()
	_mode.item_selected.connect(func(_index: int) -> void: _update_edits())
	controls.add_child(_mode)
	_label(controls, "窗口分辨率")
	_resolution = OptionButton.new()
	_resolution.name = "WindowResolution"
	_resolution.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for preset in RESOLUTIONS:
		var aspect := "16:9"
		if preset.x * 3 == preset.y * 4:
			aspect = "4:3"
		elif preset.x * 10 == preset.y * 16:
			aspect = "16:10"
		_resolution.add_item("%d × %d · %s" % [preset.x, preset.y, aspect])
	controls.add_child(_resolution)
	_add_volume_control(controls)
	_note = _label(content, "")
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END if embedded else BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", ACTION_GAP)
	content.add_child(actions)
	var apply := _button(actions, "应用并预览", "ApplyDisplay")
	apply.pressed.connect(_apply_edits)
	apply.disabled = visual_preview or _mode.disabled
	if not embedded:
		_button(actions, "返回", "BackDisplay").pressed.connect(back_requested.emit)
	if not apply.disabled and DisplayServer.get_name() != "headless":
		_initialize_preferences()


func _label(parent: Control, text: String) -> Label:
	var label := Label.new()
	GameText.bind_text(label, text)
	parent.add_child(label)
	return label


func _button(parent: Control, text: String, id: String) -> Button:
	var button := Button.new()
	button.name = id
	GameText.bind_text(button, text)
	button.custom_minimum_size = ACTION_SIZE
	parent.add_child(button)
	return button


func _add_volume_control(controls: Control) -> void:
	_label(controls, "音效音量")
	var row := HBoxContainer.new()
	controls.add_child(row)
	_volume = HSlider.new()
	_volume.name = "SfxVolume"
	_volume.max_value = 100.0
	_volume.step = 1.0
	_volume.editable = not visual_preview
	_volume.custom_minimum_size.x = 160.0
	_volume.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_volume.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_volume)
	_volume_value = Label.new()
	_volume_value.name = "SfxVolumeValue"
	_volume_value.custom_minimum_size.x = 50.0
	_volume_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(_volume_value)
	_sync_volume()
	_volume.accessibility_name = GameText.t("音效音量")
	_volume.drag_started.connect(func() -> void: _volume_dragging = true)
	_volume.drag_ended.connect(func(changed: bool) -> void:
		_volume_dragging = false
		if changed:
			ShooterBattleAudio.save_volume())
	_volume.value_changed.connect(_on_volume_changed)


func _sync_volume() -> void:
	_volume.set_value_no_signal(ShooterBattleAudio.volume_percent())
	_volume_value.text = "%d%%" % int(_volume.value)


func _on_volume_changed(value: float) -> void:
	ShooterBattleAudio.set_volume(value)
	_volume_value.text = "%d%%" % int(value)
	if not _volume_dragging:
		ShooterBattleAudio.save_volume()


func open() -> void:
	var fullscreen := _is_fullscreen()
	_mode.select(1 if fullscreen else 0)
	var available := _usable_size()
	for index in RESOLUTIONS.size():
		_resolution.set_item_disabled(index, not _fits(RESOLUTIONS[index], available))
	var fallback := _remembered_size if _remembered_size != Vector2i.ZERO else DEFAULT_SIZE
	_resolution.select(RESOLUTIONS.find(_nearest_preset(fallback, available)))
	_update_edits()
	_note_key = EMBEDDED_NOTE if Engine.is_embedded_in_editor() else ""
	if OS.has_feature("web"):
		_note_key = WEB_NOTE
	refresh_language()
	_sync_volume()
	show()
	_mode.grab_focus()


func close_popup() -> bool:
	for picker in [_mode, _resolution]:
		if picker.get_popup().visible:
			picker.get_popup().hide()
			return true
	return false


func _update_edits() -> void:
	_resolution.disabled = _mode.disabled or _mode.selected != 0 or _resolution.selected < 0


func refresh_language() -> void:
	GameText.refresh_texts(self)
	_mode.set_item_text(0, GameText.t("窗口化"))
	_mode.set_item_text(1, GameText.t("当前显示器全屏"))
	_resolution.accessibility_name = GameText.t("窗口分辨率")
	_volume.accessibility_name = GameText.t("音效音量")
	var available := _usable_size()
	_note.text = GameText.f("显示器可用窗口区域 %d × %d px", [available.x, available.y]) \
		if _note_key.is_empty() else GameText.t(_note_key)


func _apply_edits() -> void:
	if visual_preview or _mode.disabled or DisplayServer.get_name() == "headless":
		return
	if _mode.selected == 0 and _resolution.selected >= 0:
		_remembered_size = RESOLUTIONS[_resolution.selected]
	_fullscreen = _mode.selected == 1
	_apply_window()
	_note_key = "已应用 · 战斗使用原有逻辑像素"
	if not _save_preferences():
		_note_key = "已预览 · 当前环境无法保存显示偏好"
	refresh_language()


func _initialize_preferences() -> void:
	get_window().unresizable = true
	if _remembered_size == Vector2i.ZERO:
		var config := ConfigFile.new()
		config.load(PREFERENCES)
		var stored: Variant = config.get_value("window", "size", DEFAULT_SIZE)
		_remembered_size = _nearest_preset(stored if stored is Vector2i else DEFAULT_SIZE, _usable_size())
		_fullscreen = config.get_value("window", "fullscreen", false) == true
		_apply_window()


func _apply_window() -> void:
	var window := get_window()
	if _fullscreen:
		window.mode = Window.MODE_FULLSCREEN
	else:
		var usable := DisplayServer.screen_get_usable_rect(window.current_screen)
		window.mode = Window.MODE_WINDOWED
		var available := _usable_size()
		var preset := _nearest_preset(_remembered_size, available)
		if preset == Vector2i.ZERO:
			var scale := maxi(1, mini(available.x / 16, available.y / 9))
			preset = Vector2i(16, 9) * scale
		window.size = preset
		window.position = usable.position + (usable.size - preset) / 2


func _is_fullscreen() -> bool:
	return get_window().mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]


func _usable_size() -> Vector2i:
	if DisplayServer.get_name() == "headless":
		return DESIGN_SIZE
	var region := DisplayServer.screen_get_usable_rect(get_window().current_screen).size
	if region.x <= 0 or region.y <= 0:
		return DESIGN_SIZE
	return Vector2i(maxi(1, region.x - 16), maxi(1, region.y - 48))


static func _fits(preset: Vector2i, available: Vector2i) -> bool:
	return preset.x <= available.x and preset.y <= available.y


static func _nearest_preset(requested: Vector2i, available: Vector2i) -> Vector2i:
	var selected := Vector2i.ZERO
	var distance := INF
	for preset in RESOLUTIONS:
		var candidate_distance := Vector2(preset).distance_squared_to(Vector2(requested))
		if _fits(preset, available) and candidate_distance < distance:
			selected = preset
			distance = candidate_distance
	return selected


func _save_preferences() -> bool:
	var config := ConfigFile.new()
	config.set_value("window", "size", _remembered_size)
	config.set_value("window", "fullscreen", _fullscreen)
	return config.save(PREFERENCES) == OK
