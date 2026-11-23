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
@onready var _loot_fields: GridContainer = %LootFields
@onready var _continue: Button = %Continue
@onready var _reset: Button = %Reset
@onready var _spawn_interval: SpinBox = %SpawnInterval
@onready var _spawn_limit: SpinBox = %SpawnLimit
@onready var _spawn_mode: OptionButton = %SpawnMode

var _inputs: Dictionary[StringName, SpinBox]
var _loot_inputs: Dictionary[StringName, SpinBox]
var _spawn_defaults: ShooterTuning.SpawnSettings


func _ready() -> void:
	for field: StringName in FIELDS:
		var input := _add_input(_fields, field, FIELDS[field])
		input.min_value = 0.25
		input.max_value = 4.0
		input.step = 0.05
		input.suffix = "×"
		_inputs[field] = input
	_add_loot_input(&"drop_chance", "掉落概率", 0, 100, "%")
	_add_loot_input(&"health_drop_share", "掉落中回血物品占比", 0, 100, "%")
	_add_loot_input(&"heal_amount", "单次回血量", 1, 1000, "")
	_add_loot_input(&"coin_amount", "每枚金币价值", 1, 1000, "")

	_continue.pressed.connect(continue_requested.emit)
	_reset.pressed.connect(_reset_values)
	_spawn_mode.add_item("混合", ShooterTuning.SpawnMode.MIXED)
	_spawn_mode.add_item("仅近战", ShooterTuning.SpawnMode.MELEE_ONLY)
	_spawn_mode.add_item("仅远程", ShooterTuning.SpawnMode.RANGED_ONLY)


func _add_input(grid: GridContainer, field: StringName, title: String) -> SpinBox:
	var label := Label.new()
	label.text = title
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(label)
	var input := SpinBox.new()
	input.name = field
	input.custom_minimum_size = Vector2(128.0, 34.0)
	input.select_all_on_focus = true
	input.get_line_edit().accessibility_name = title
	grid.add_child(input)
	return input


func _add_loot_input(field: StringName, title: String, minimum: int, maximum: int, suffix: String) -> void:
	var input := _add_input(_loot_fields, field, title)
	input.min_value = minimum
	input.max_value = maximum
	input.step = 1.0
	input.suffix = suffix
	_loot_inputs[field] = input


func configure_pigment_experiment() -> void:
	var loot_title: Label = _loot_fields.get_parent().get_node("LootTitle")
	loot_title.text = "颜料掉落"
	for field: StringName in _loot_inputs:
		var input := _loot_inputs[field]
		var label := _loot_fields.get_child(input.get_index() - 1) as Label
		if field == &"heal_amount":
			label.text = "每份颜料回血量"
			input.get_line_edit().accessibility_name = label.text
		else:
			label.hide()
			input.hide()
	var shot_input := _inputs[&"player_shot_damage"]
	_fields.get_child(shot_input.get_index() - 1).hide()
	shot_input.hide()


func open(
	tuning: ShooterTuning, spawn: ShooterTuning.SpawnSettings, defaults: ShooterTuning.SpawnSettings
) -> void:
	for field: StringName in _inputs:
		_inputs[field].value = tuning.get(field)
	for field: StringName in _loot_inputs:
		_loot_inputs[field].value = tuning.get(field)
	_spawn_defaults = defaults
	_show_spawn_settings(spawn)
	show()
	_continue.grab_focus()


func apply_to(tuning: ShooterTuning) -> ShooterTuning.SpawnSettings:
	for field: StringName in _inputs:
		var input := _inputs[field]
		input.apply()
		tuning.set(field, input.value)
	for field: StringName in _loot_inputs:
		var input := _loot_inputs[field]
		input.apply()
		tuning.set(field, int(input.value))
	_spawn_interval.apply()
	_spawn_limit.apply()
	var settings := ShooterTuning.SpawnSettings.new(
		_spawn_interval.value, int(_spawn_limit.value), _spawn_mode.get_selected_id()
	)
	hide()
	return settings


func close_spawn_choices() -> bool:
	var choices := _spawn_mode.get_popup()
	if not choices.visible:
		return false
	choices.hide()
	return true


func _reset_values() -> void:
	for input: SpinBox in _inputs.values():
		input.apply()
		input.value = 1.0
	var defaults := ShooterTuning.new()
	for field: StringName in _loot_inputs:
		var input := _loot_inputs[field]
		input.apply()
		input.value = defaults.get(field)
	_spawn_interval.apply()
	_spawn_limit.apply()
	_show_spawn_settings(_spawn_defaults)


func _show_spawn_settings(settings: ShooterTuning.SpawnSettings) -> void:
	_spawn_interval.value = settings.interval
	_spawn_limit.value = settings.limit
	_spawn_mode.select(_spawn_mode.get_item_index(settings.mode))
