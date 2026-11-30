extends ColorRect
## 肉鸽测试的 Esc 菜单：看本局路线、跳房间、重开、开新的一局、开关 Shift 提示。

signal room_chosen(index: int)
signal encounter_chosen(encounter: int)
signal resume_requested
signal hint_toggled(enabled: bool)
signal god_toggled(enabled: bool)
signal skip_requested
signal settings_requested
signal display_requested
signal carry_toggled(enabled: bool)
signal new_run_requested
signal upgrade_grant_requested(id: StringName)

const RogueRooms := preload("res://scripts/rogue_rooms.gd")

var upgrade_pool: Array[ShooterUpgrade]
var _buttons: Array[Button] = []
var _description: Label
var _route: Label
var _hint: CheckBox
var _god: CheckBox
var _carry: CheckBox
var _current := 0
var _encounter: OptionButton


func _ready() -> void:
	hide()
	color = Color(0.035, 0.056, 0.07, 0.86)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 760.0
	var background := StyleBoxFlat.new()
	background.bg_color = Color("#142128")
	background.border_color = Color("#587780")
	background.set_border_width_all(1)
	background.set_corner_radius_all(8)
	background.content_margin_left = 22.0
	background.content_margin_right = 22.0
	background.content_margin_top = 18.0
	background.content_margin_bottom = 18.0
	panel.add_theme_stylebox_override("panel", background)
	center.add_child(panel)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	panel.add_child(content)
	var title := Label.new()
	title.text = "肉鸽房间测试"
	title.add_theme_font_size_override("font_size", 26)
	content.add_child(title)
	var note := Label.new()
	note.text = "正常流程：清空房间后走进出口进入下一个房间。下面的房间按钮用来直接跳过去测试，开启继承时带着当前生命、颜料和武器。"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_color_override("font_color", Color("#9fb4bd"))
	note.add_theme_font_size_override("font_size", 14)
	content.add_child(note)
	_route = Label.new()
	_route.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_route.add_theme_color_override("font_color", Color("#f2c14e"))
	_route.add_theme_font_size_override("font_size", 15)
	content.add_child(_route)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	content.add_child(grid)
	for index in range(RogueRooms.ROOMS.size()):
		var room: Dictionary = RogueRooms.ROOMS[index]
		var button := Button.new()
		button.text = "%s  %s · %s" % [room["id"], room["group"], room["name"]]
		button.custom_minimum_size = Vector2(230.0, 44.0)
		button.pressed.connect(room_chosen.emit.bind(index))
		button.mouse_entered.connect(_preview.bind(index))
		button.focus_entered.connect(_preview.bind(index))
		grid.add_child(button)
		_buttons.append(button)

	_description = Label.new()
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_description.custom_minimum_size = Vector2(0.0, 84.0)
	_description.add_theme_font_size_override("font_size", 15)
	content.add_child(_description)
	var encounter_row := HBoxContainer.new()
	encounter_row.add_theme_constant_override("separation", 12)
	content.add_child(encounter_row)
	var encounter_label := Label.new()
	encounter_label.text = "第 3 关 Boss（测试）"
	encounter_row.add_child(encounter_label)
	_encounter = OptionButton.new()
	_encounter.name = "MidBossEncounter"
	_encounter.add_item("随机", RogueRooms.Encounter.NORMAL)
	_encounter.add_item("赤焰三角", RogueRooms.Encounter.TRIANGLE)
	_encounter.add_item("潮汐圆环", RogueRooms.Encounter.RING)
	_encounter.add_item("藤蔓方阵", RogueRooms.Encounter.VINE)
	encounter_row.add_child(_encounter)
	var start_test := Button.new()
	start_test.name = "StartMidBossEncounter"
	start_test.text = "进入／重开第 3 关"
	start_test.pressed.connect(func() -> void: encounter_chosen.emit(_encounter.get_selected_id()))
	encounter_row.add_child(start_test)

	_hint = CheckBox.new()
	_hint.text = "Shift 换色提示：3 秒没换成克制色时，在屏幕下方提示"
	_hint.toggled.connect(hint_toggled.emit)
	content.add_child(_hint)
	_carry = CheckBox.new()
	_carry.text = "跨房间继承状态：换房间时保留生命、颜料、武器和当前颜色；重开本房间回到进入时的状态"
	_carry.toggled.connect(carry_toggled.emit)
	content.add_child(_carry)
	_god = CheckBox.new()
	_god.text = "无敌（测试用）：生命不会降到 0，方便看完每一波"
	_god.toggled.connect(god_toggled.emit)
	content.add_child(_god)

	var upgrades := HFlowContainer.new()
	upgrades.add_theme_constant_override("h_separation", 8)
	upgrades.add_theme_constant_override("v_separation", 4)
	content.add_child(upgrades)
	var upgrade_label := Label.new()
	upgrade_label.text = "直接添加能力（测试，金色为稀有）"
	upgrades.add_child(upgrade_label)
	for upgrade in upgrade_pool:
		if upgrade == null:
			continue
		var button := Button.new()
		button.name = "Grant_" + String(upgrade.id)
		button.text = upgrade.title
		button.icon = upgrade.icon
		button.add_theme_font_size_override("font_size", 12)
		if upgrade.rarity == ShooterUpgrade.RARE:
			button.add_theme_color_override("font_color", Color("#f2c14e"))
		button.tooltip_text = upgrade.description
		button.pressed.connect(upgrade_grant_requested.emit.bind(upgrade.id))
		upgrades.add_child(button)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_END
	content.add_child(row)
	var help := AcceptDialog.new()
	help.title = "操作说明"
	help.dialog_text = "WASD 移动\n鼠标瞄准，左键攻击\nE 换装，F 选择清房强化\n左 Shift 单击换色、双击回白、长按打开轮盘\nEsc 暂停或返回\n阵亡后按 R 回到存档点"
	help.min_size = Vector2i(360, 220)
	add_child(help)
	var controls := Button.new()
	controls.name = "ControlsHelp"
	controls.text = "操作说明"
	controls.custom_minimum_size = Vector2(100, 38)
	controls.pressed.connect(func() -> void: help.popup_centered())
	row.add_child(controls)
	var display := Button.new()
	display.name = "DisplaySettings"
	display.text = "显示设置"
	display.custom_minimum_size = Vector2(100, 38)
	display.pressed.connect(display_requested.emit)
	row.add_child(display)
	var settings := Button.new()
	settings.text = "参数设置"
	settings.tooltip_text = "玩家、武器、敌人、房间规则等全部参数，可导入导出配置"
	settings.custom_minimum_size = Vector2(100.0, 38.0)
	settings.pressed.connect(settings_requested.emit)
	row.add_child(settings)
	var new_run := Button.new()
	new_run.text = "新的一局"
	new_run.tooltip_text = "重新抽取路线，从教学房开始，清空强化、存档点和遗落的武器"
	new_run.custom_minimum_size = Vector2(100.0, 38.0)
	new_run.pressed.connect(new_run_requested.emit)
	row.add_child(new_run)
	var skip := Button.new()
	skip.text = "清掉场上敌人"
	skip.tooltip_text = "测试用：直接击杀场上所有敌人，房间会按规则进入下一波"
	skip.custom_minimum_size = Vector2(108.0, 38.0)
	skip.pressed.connect(skip_requested.emit)
	row.add_child(skip)
	var restart := Button.new()
	restart.text = "重开本房间"
	restart.custom_minimum_size = Vector2(108.0, 38.0)
	restart.pressed.connect(func() -> void: room_chosen.emit(_current))
	row.add_child(restart)
	var next := Button.new()
	next.text = "跳到下一个"
	next.custom_minimum_size = Vector2(108.0, 38.0)
	next.pressed.connect(func() -> void: room_chosen.emit((_current + 1) % RogueRooms.ROOMS.size()))
	row.add_child(next)
	var resume := Button.new()
	resume.text = "继续"
	resume.custom_minimum_size = Vector2(108.0, 38.0)
	resume.pressed.connect(resume_requested.emit)
	row.add_child(resume)


func set_route(text: String) -> void:
	_route.text = text


func open(current: int, hint_enabled: bool, god_enabled: bool, carry_enabled: bool, encounter: int) -> void:
	_current = current
	_encounter.select(_encounter.get_item_index(encounter))
	for index in range(_buttons.size()):
		var room: Dictionary = RogueRooms.ROOMS[index]
		var marker := "▶ " if index == current else ""
		_buttons[index].text = "%s%s  %s · %s" % [marker, room["id"], room["group"], room["name"]]
	_hint.set_pressed_no_signal(hint_enabled)
	_god.set_pressed_no_signal(god_enabled)
	_carry.set_pressed_no_signal(carry_enabled)
	_preview(current)
	show()
	_buttons[current].grab_focus()


func close_encounter_choices() -> bool:
	var popup := _encounter.get_popup()
	if not popup.visible:
		return false
	popup.hide()
	return true


func _preview(index: int) -> void:
	var room: Dictionary = RogueRooms.ROOMS[index]
	_description.text = "%s  %s · %s\n%s" % [room["id"], room["group"], room["name"], room["desc"]]
