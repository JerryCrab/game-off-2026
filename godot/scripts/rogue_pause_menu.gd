extends ColorRect

signal resume_requested
signal test_requested
signal title_requested

var test_tools_enabled := false
var visual_preview := false
var display: ShooterRogueDisplayMenu
var _help: VBoxContainer
var _help_button: Button


func _ready() -> void:
	hide()
	color = Color(0.035, 0.056, 0.07, 0.86)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 650
	var surface := StyleBoxFlat.new()
	surface.bg_color = Color("#142128")
	surface.border_color = Color("#587780")
	surface.set_border_width_all(1)
	surface.set_corner_radius_all(8)
	surface.content_margin_left = 24
	surface.content_margin_right = 24
	surface.content_margin_top = 20
	surface.content_margin_bottom = 20
	panel.add_theme_stylebox_override("panel", surface)
	center.add_child(panel)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 12)
	panel.add_child(stack)
	var pages := HBoxContainer.new()
	stack.add_child(pages)
	_help_button = _button(pages, GameText.t("操作说明"), "ControlsHelp", show_help)
	_button(pages, GameText.t("显示设置"), "DisplaySettings", show_display)
	_help = VBoxContainer.new()
	_help.name = "ControlsPage"
	_help.custom_minimum_size.y = 230
	stack.add_child(_help)
	var label := Label.new()
	label.text = GameText.t("WASD 移动 · 鼠标瞄准 · 左键攻击\nE 拾取武器 · 在奖励弹窗中选择能力\n数字键或滚轮切换武器 · 长按 Tab 打开武器轮盘\n左 Shift 单击换色、双击回白、长按打开换色轮盘\n阵亡后按 R 回到存档点")
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_constant_override("line_spacing", 10)
	_help.add_child(label)
	display = ShooterRogueDisplayMenu.new()
	display.name = "RogueDisplayMenu"
	display.embedded = true
	display.visual_preview = visual_preview
	stack.add_child(display)
	var actions := HBoxContainer.new()
	stack.add_child(actions)
	if test_tools_enabled:
		_button(actions, GameText.t("测试配置"), "TestConfiguration", test_requested.emit)
	_button(actions, GameText.t("返回标题界面"), "ReturnToTitle", title_requested.emit)
	_button(actions, GameText.t("继续"), "ResumeGame", resume_requested.emit)
	hide()


func _button(row: HBoxContainer, title: String, id: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = id
	button.text = title
	button.custom_minimum_size.y = 36
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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
