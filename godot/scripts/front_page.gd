extends Control

const RogueRound := preload("res://scripts/rogue_round.gd")
const TITLE_SCENE := "res://scenes/title_screen.tscn"
const GAME_SCENE := "res://scenes/rogue_demo.tscn"

@export var victory := false

var _actions: VBoxContainer
var _settings: ShooterRogueDisplayMenu
var _settings_button: Button


func _ready() -> void:
	get_window().content_scale_size = ShooterRogueHUD.DESIGN_SIZE
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_actions = VBoxContainer.new()
	_actions.custom_minimum_size.x = 260.0
	_actions.add_theme_constant_override("separation", 14)
	center.add_child(_actions)

	var title := Label.new()
	title.name = "PageTitle"
	title.text = "感谢游玩" if victory else "COLORFORT"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 52)
	_actions.add_child(title)

	if victory:
		_button("ReturnToTitle", "回到标题界面", _return_to_title).grab_focus()
		_button("PlayAgain", "再来一把", _play)
	else:
		_button("StartGame", "进入游戏", _play).grab_focus()
		_settings_button = _button("Settings", "设置", _open_settings)
		_button("QuitGame", "退出游戏", get_tree().quit)
		_settings = ShooterRogueDisplayMenu.new()
		_settings.name = "DisplaySettings"
		_settings.back_requested.connect(_close_settings)
		add_child(_settings)


func _button(id: String, caption: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = id
	button.text = caption
	button.custom_minimum_size.y = 42.0
	_actions.add_child(button)
	button.pressed.connect(action)
	return button


func _play() -> void:
	RogueRound.prepare_new_run()
	get_tree().change_scene_to_file(GAME_SCENE)


func _return_to_title() -> void:
	get_tree().change_scene_to_file(TITLE_SCENE)


func _open_settings() -> void:
	_actions.hide()
	_settings.open()


func _close_settings() -> void:
	_settings.hide()
	_actions.show()
	_settings_button.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if _settings == null or not _settings.visible or not event.is_action_pressed("ui_cancel"):
		return
	if not _settings.close_popup():
		_close_settings()
	get_viewport().set_input_as_handled()
