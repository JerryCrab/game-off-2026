extends Control

signal continue_requested

const RogueRound := preload("res://scripts/rogue_round.gd")
const TITLE_SCENE := "res://scenes/title_screen.tscn"
const GAME_SCENE := "res://scenes/rogue_demo.tscn"
const TITLE := "COLORFORT"
const TITLE_FONT_SIZE := 112
const TITLE_GLOW := preload("res://resources/vfx/light-particle-pack-v1/radial_soft_256.png")
const CREDITS := preload("res://resources/credits.tres")
const TITLE_HUES: Array[ShooterColor.Hue] = [
	ShooterColor.Hue.RED, ShooterColor.Hue.GREEN, ShooterColor.Hue.BLUE,
	ShooterColor.Hue.WHITE, ShooterColor.Hue.BLACK, ShooterColor.Hue.RED,
	ShooterColor.Hue.BLUE, ShooterColor.Hue.GREEN, ShooterColor.Hue.WHITE,
]

@export var victory := false
var allow_endless := false

var _actions: VBoxContainer
var _buttons: VBoxContainer
var _settings: ShooterRogueDisplayMenu
var _settings_button: Button
var _credits_page: VBoxContainer
var _credits_button: Button
var _language_label: Label
var _language_picker: OptionButton


func _ready() -> void:
	get_window().content_scale_size = ShooterRogueHUD.DESIGN_SIZE
	if victory:
		_build_victory_backdrop()
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_actions = VBoxContainer.new()
	_actions.add_theme_constant_override("separation", 28)
	center.add_child(_actions)

	if victory:
		var title := Label.new()
		title.name = "PageTitle"
		title.text = GameText.t("无尽挑战结束") if RogueRound.endless_stage > 0 else GameText.t("感谢游玩")
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.add_theme_font_size_override("font_size", 92)
		_actions.add_child(title)
		if RogueRound.endless_stage > 0:
			var progress := Label.new()
			progress.name = "EndlessProgress"
			progress.text = GameText.f("到达第 %d 大关 · 第 %d/5 小关", [RogueRound.endless_stage, RogueRound.run_step + 1])
			progress.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			progress.add_theme_font_size_override("font_size", 30)
			_actions.add_child(progress)
	else:
		_actions.add_child(_wordmark())

	_buttons = VBoxContainer.new()
	_buttons.custom_minimum_size.x = 440.0
	_buttons.size_flags_horizontal = SIZE_SHRINK_CENTER
	_buttons.add_theme_constant_override("separation", 16)
	_actions.add_child(_buttons)

	if victory:
		var first := _button("ReturnToTitle", "回到标题界面", _return_to_title)
		if allow_endless:
			first = _button("ContinuePlaying", "继续游玩", continue_requested.emit)
			_buttons.move_child(first, 0)
		first.grab_focus()
		_button("PlayAgain", "再来一把", _play)
		_credits_button = _button("Credits", "制作人名单", _open_credits)
	else:
		_button("StartGame", "进入游戏", _play).grab_focus()
		_settings_button = _button("Settings", "设置", _open_settings)
		_credits_button = _button("Credits", "制作人名单", _open_credits)
		_button("QuitGame", "退出游戏", get_tree().quit)
		var language_row := HBoxContainer.new()
		language_row.alignment = BoxContainer.ALIGNMENT_CENTER
		language_row.add_theme_constant_override("separation", 12)
		_buttons.add_child(language_row)
		_language_label = Label.new()
		GameText.bind_text(_language_label, "语言")
		language_row.add_child(_language_label)
		_language_picker = GameText.language_picker(language_row, _change_language)
		_settings = ShooterRogueDisplayMenu.new()
		_settings.name = "DisplaySettings"
		_settings.back_requested.connect(_close_settings)
		add_child(_settings)
	_build_credits(center)


func _build_victory_backdrop() -> void:
	if RogueRound.end_screen_frame != null:
		var snapshot := TextureRect.new()
		snapshot.name = "FrozenRoom"
		snapshot.texture = RogueRound.end_screen_frame
		RogueRound.end_screen_frame = null
		snapshot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		snapshot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		snapshot.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(snapshot)
		snapshot.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.name = "VictoryShade"
	shade.color = Color(0.025, 0.04, 0.055, 0.58)
	shade.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)


func _build_credits(center: CenterContainer) -> void:
	_credits_page = VBoxContainer.new()
	_credits_page.name = "CreditsPage"
	_credits_page.add_theme_constant_override("separation", 20)
	center.add_child(_credits_page)
	_credits_page.hide()
	GameText.bind_text(_credit_line("制作人名单", 64), "制作人名单")
	for producer: String in CREDITS.data:
		_credit_line(producer, 32)
	var back := Button.new()
	back.name = "Back"
	GameText.bind_text(back, "返回")
	back.custom_minimum_size.y = 58.0
	back.add_theme_font_size_override("font_size", 26)
	back.pressed.connect(_close_credits)
	_credits_page.add_child(back)


func _credit_line(caption: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = caption
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	_credits_page.add_child(label)
	return label


func _open_credits() -> void:
	_actions.hide()
	_credits_page.show()
	(_credits_page.get_node("Back") as Button).grab_focus()


func _close_credits() -> void:
	_credits_page.hide()
	_actions.show()
	_credits_button.grab_focus()


func _wordmark() -> HBoxContainer:
	var letters := HBoxContainer.new()
	letters.name = "PageTitle"
	letters.add_theme_constant_override("separation", 5)
	var font := FontVariation.new()
	font.base_font = ThemeDB.fallback_font
	font.variation_embolden = 0.75
	for index in TITLE.length():
		var hue := TITLE_HUES[index]
		var color := ShooterColor.PALETTE[hue]
		var letter := Label.new()
		letter.text = TITLE[index]
		letter.add_theme_font_override("font", font)
		letter.add_theme_font_size_override("font_size", TITLE_FONT_SIZE)
		letter.add_theme_color_override("font_color", color)
		if hue == ShooterColor.Hue.BLACK:
			letter.add_theme_color_override("font_outline_color", Color("#c4cad6"))
			letter.add_theme_constant_override("outline_size", 4)
		letters.add_child(letter)
		var glow := TextureRect.new()
		glow.texture = TITLE_GLOW
		glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		glow.mouse_filter = MOUSE_FILTER_IGNORE
		glow.z_index = -1
		glow.self_modulate = Color(color.lightened(0.45), 0.38)
		letter.add_child(glow)
		glow.set_anchors_and_offsets_preset(PRESET_CENTER)
		glow.offset_left = -89.0
		glow.offset_top = -73.0
		glow.offset_right = 89.0
		glow.offset_bottom = 81.0
	return letters


func _button(id: String, caption: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = id
	GameText.bind_text(button, caption)
	button.custom_minimum_size.y = 66.0
	button.add_theme_font_size_override("font_size", 26)
	_buttons.add_child(button)
	button.pressed.connect(action)
	return button


func _play() -> void:
	RogueRound.prepare_new_run()
	get_tree().paused = false
	get_tree().change_scene_to_file(GAME_SCENE)


func _return_to_title() -> void:
	RogueRound.prepare_new_run()
	get_tree().paused = false
	get_tree().change_scene_to_file(TITLE_SCENE)


func _open_settings() -> void:
	_actions.hide()
	_settings.open()


func _close_settings() -> void:
	_settings.hide()
	_actions.show()
	_settings_button.grab_focus()


func _change_language(code: String) -> void:
	GameText.set_language(code)
	GameText.refresh_texts(_actions)
	GameText.refresh_texts(_credits_page)
	_language_picker.accessibility_name = _language_label.text
	_settings.refresh_language()


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	if _credits_page != null and _credits_page.visible:
		_close_credits()
		get_viewport().set_input_as_handled()
	elif _settings != null and _settings.visible:
		if not _settings.close_popup():
			_close_settings()
		get_viewport().set_input_as_handled()
