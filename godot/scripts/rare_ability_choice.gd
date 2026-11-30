extends ColorRect

signal chosen(upgrade: ShooterUpgrade)

var _options: HBoxContainer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color = Color(0.035, 0.056, 0.07, 0.84)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var stack := VBoxContainer.new()
	panel.add_child(stack)
	var title := Label.new()
	title.text = "选择稀有能力"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	stack.add_child(title)
	_options = HBoxContainer.new()
	_options.add_theme_constant_override("separation", 12)
	stack.add_child(_options)
	hide()


func open(choices: Array[ShooterUpgrade]) -> void:
	for child in _options.get_children():
		_options.remove_child(child)
		child.queue_free()
	for index in choices.size():
		var upgrade := choices[index]
		var button := Button.new()
		button.name = "RareChoice%d" % (index + 1)
		button.text = "%s\n\n%s" % [upgrade.title, upgrade.description]
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.custom_minimum_size = Vector2(315, 150)
		if upgrade.icon != null:
			button.icon = upgrade.icon
		button.pressed.connect(chosen.emit.bind(upgrade))
		_options.add_child(button)
	show()
	(_options.get_child(0) as Button).grab_focus()
