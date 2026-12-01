extends ColorRect

signal chosen(upgrade: ShooterUpgrade)

const GOLD := Color("#d2b768")
const LIGHT_GOLD := Color("#fff1a8")

var _title: Label
var _options: HBoxContainer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color = Color(0.035, 0.056, 0.07, 0.84)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	var panel_style := _gold_box(Color("#211d15"), GOLD, 2)
	panel_style.set_content_margin_all(18.0)
	panel.add_theme_stylebox_override("panel", panel_style)
	center.add_child(panel)
	var stack := VBoxContainer.new()
	panel.add_child(stack)
	_title = Label.new()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 26)
	_title.add_theme_color_override("font_color", LIGHT_GOLD)
	stack.add_child(_title)
	_options = HBoxContainer.new()
	_options.add_theme_constant_override("separation", 12)
	stack.add_child(_options)
	hide()


func open(choices: Array[ShooterUpgrade], rare: bool) -> void:
	_title.text = GameText.t("选择稀有能力") if rare else GameText.t("选择清房能力")
	for child in _options.get_children():
		_options.remove_child(child)
		child.queue_free()
	for index in choices.size():
		var upgrade := choices[index]
		var button := Button.new()
		button.name = "AbilityChoice%d" % (index + 1)
		button.text = "%s\n\n%s" % [upgrade.display_title(), upgrade.display_description()]
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.custom_minimum_size = Vector2(315, 150)
		button.add_theme_stylebox_override("normal", _card_box(Color("#332a1a"), GOLD))
		button.add_theme_stylebox_override("hover", _card_box(Color("#4b3b20"), LIGHT_GOLD))
		button.add_theme_stylebox_override("pressed", _card_box(Color("#594621"), LIGHT_GOLD))
		button.add_theme_stylebox_override("focus", _gold_box(Color.TRANSPARENT, LIGHT_GOLD, 3))
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			button.add_theme_color_override(state, LIGHT_GOLD)
		if upgrade.icon != null:
			button.icon = upgrade.icon
		button.pressed.connect(chosen.emit.bind(upgrade))
		_options.add_child(button)
	show()
	(_options.get_child(0) as Button).grab_focus()


static func _gold_box(background: Color, border: Color, width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(width)
	style.set_corner_radius_all(8)
	return style



static func _card_box(background: Color, border: Color) -> StyleBoxFlat:
	var style := _gold_box(background, border, 2)
	style.set_content_margin_all(14.0)
	return style
