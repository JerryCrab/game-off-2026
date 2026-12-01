extends ColorRect

signal resume_requested
signal title_requested
signal language_changed

var visual_preview := false
var display: ShooterRogueDisplayMenu
var _help: VBoxContainer
var _help_button: Button
var _language: OptionButton


func _ready() -> void:
	hide()
	color = Color(0.035, 0.056, 0.07, 0.86)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.name = "PausePanel"
	panel.custom_minimum_size.x = 650
	var surface := StyleBoxFlat.new()
	surface.bg_color = Color("#142128")
	surface.border_color = Color("#587780")
	surface.set_border_width_all(1)
	surface.set_corner_radius_all(8)
	surface.content_margin_left = 24
	surface.content_margin_right = 24
	surface.content_margin_top = 24
	surface.content_margin_bottom = 24
	panel.add_theme_stylebox_override("panel", surface)
	center.add_child(panel)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 16)
	panel.add_child(stack)
	var pages := HBoxContainer.new()
	pages.add_theme_constant_override("separation", ShooterRogueDisplayMenu.ACTION_GAP)
	stack.add_child(pages)
	_help_button = _button(pages, "操作说明", "ControlsHelp", show_help)
	_button(pages, "显示设置", "DisplaySettings", show_display)
	_language = GameText.language_picker(pages, _change_language)
	_language.disabled = visual_preview
	_help = VBoxContainer.new()
	_help.name = "ControlsPage"
	_help.custom_minimum_size.y = ShooterRogueDisplayMenu.PAGE_MIN_HEIGHT
	stack.add_child(_help)
	var label := Label.new()
	GameText.bind_text(label, "WASD 移动 · 鼠标瞄准 · 左键攻击\nE 拾取武器 · 在奖励弹窗中选择能力\n数字键或滚轮切换武器 · 长按 Tab 打开武器轮盘\n左 Shift 单击换色、双击回白、长按打开换色轮盘\n阵亡后按 R 回到存档点")
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_constant_override("line_spacing", 10)
	_help.add_child(label)
	display = ShooterRogueDisplayMenu.new()
	display.name = "RogueDisplayMenu"
	display.embedded = true
	display.visual_preview = visual_preview
	stack.add_child(display)
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", ShooterRogueDisplayMenu.ACTION_GAP)
	stack.add_child(actions)
	_button(actions, "返回标题界面", "ReturnToTitle", title_requested.emit)
	_button(actions, "继续", "ResumeGame", resume_requested.emit)
	hide()


func _button(row: HBoxContainer, title: String, id: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = id
	GameText.bind_text(button, title)
	button.custom_minimum_size = ShooterRogueDisplayMenu.ACTION_SIZE
	button.pressed.connect(action)
	row.add_child(button)
	return button


func open() -> void:
	show()
	show_help()


func show_help() -> void:
	display.hide()
	_help.show()
	_help_button.grab_focus()


func show_display() -> void:
	_help.hide()
	display.open()


func close_popup() -> bool:
	if _language.get_popup().visible:
		_language.get_popup().hide()
		return true
	return display.visible and display.close_popup()


func _change_language(code: String) -> void:
	GameText.set_language(code)
	GameText.refresh_texts(self)
	_language.accessibility_name = GameText.t("语言")
	display.refresh_language()
	language_changed.emit()
