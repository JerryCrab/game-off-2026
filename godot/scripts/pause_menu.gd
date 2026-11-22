class_name ShooterPauseMenu
extends ColorRect

signal continue_requested

const FIELDS := {
	&"enemy_move_speed": "敌人移速",
	&"enemy_attack_speed": "敌人攻速",
	&"enemy_health": "敌人最大生命",
	&"enemy_damage": "敌人攻击力",
	&"player_shot_damage": "玩家射击伤害",
	&"player_melee_damage": "玩家近战伤害",
}

@onready var _fields: GridContainer = %Fields
@onready var _continue: Button = %Continue
@onready var _reset: Button = %Reset

var _inputs: Dictionary[StringName, SpinBox]


func _ready() -> void:
	for field: StringName in FIELDS:
		var label := Label.new()
		label.text = FIELDS[field]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_fields.add_child(label)

		var input := SpinBox.new()
		input.name = field
		input.custom_minimum_size = Vector2(128.0, 34.0)
		input.min_value = 0.25
		input.max_value = 4.0
		input.step = 0.05
		input.suffix = "×"
		input.select_all_on_focus = true
		input.get_line_edit().accessibility_name = label.text
		_fields.add_child(input)
		_inputs[field] = input

	_continue.pressed.connect(continue_requested.emit)
	_reset.pressed.connect(_reset_values)


func open(tuning: ShooterTuning) -> void:
	for field: StringName in _inputs:
		_inputs[field].value = tuning.get(field)
	show()
	_continue.grab_focus()


func apply_to(tuning: ShooterTuning) -> void:
	for field: StringName in _inputs:
		var input := _inputs[field]
		input.apply()
		tuning.set(field, input.value)
	hide()


func _reset_values() -> void:
	for input: SpinBox in _inputs.values():
		input.apply()
		input.value = 1.0
