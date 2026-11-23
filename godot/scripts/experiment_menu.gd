class_name ShooterExperimentMenu
extends ColorRect

signal apply_requested(restart: bool)
signal clear_enemies_requested
signal clear_drops_requested
signal refill_requested

const PROFILE_LABELS := {
	ShooterExperimentSettings.Profile.COLOR_MELEE: "彩色近战",
	ShooterExperimentSettings.Profile.COLOR_RANGED: "彩色远程",
	ShooterExperimentSettings.Profile.WHITE: "白色",
	ShooterExperimentSettings.Profile.BLACK: "黑色",
}

var _strategy: OptionButton
var _mode: OptionButton
var _interval: SpinBox
var _limit: SpinBox
var _player_speed: SpinBox
var _heal: SpinBox
var _continue: Button
var _message: Label
var _batch_total: Label
var _count_inputs: Dictionary[ShooterColor.Hue, Array]
var _loading_counts := false
var _weapon_inputs: Dictionary[ShooterWeapon.Kind, SpinBox]
var _enemy_inputs: Dictionary[ShooterExperimentSettings.Profile, Array]
var batch_queued := false


func _ready() -> void:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 850.0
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
	var title := _label(content, "实验设置")
	title.add_theme_font_size_override("font_size", 27)
	var tabs := TabContainer.new()
	tabs.name = "Tabs"
	tabs.custom_minimum_size.y = 330.0
	content.add_child(tabs)
	_build_spawn_page(tabs)
	_build_parameter_page(tabs)
	_message = _label(content, "")
	_message.custom_minimum_size.y = 24.0
	_message.add_theme_color_override("font_color", Color("#c7dce0"))

	var actions := HBoxContainer.new()
	content.add_child(actions)
	_button(actions, "Reset", "恢复默认").pressed.connect(_reset)
	_continue = _button(actions, "Continue", "继续")
	_continue.pressed.connect(apply_requested.emit.bind(false))
	_button(actions, "Restart", "重开").pressed.connect(apply_requested.emit.bind(true))


func _build_spawn_page(tabs: TabContainer) -> void:
	var page := _page(tabs, "怪物生成")
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 340.0
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 8)
	page.add_child(left)
	var options := GridContainer.new()
	options.columns = 2
	options.add_theme_constant_override("v_separation", 7)
	left.add_child(options)
	_label(options, "生成模式")
	_strategy = _option(options, "Strategy", ["随机无限", "固定批次"])
	_strategy.item_selected.connect(_on_strategy_changed)
	_label(options, "随机敌人类型")
	_mode = _option(options, "EnemyType", ["混合", "仅近战", "仅远程"])
	_interval = _named_number(options, "SpawnInterval", "随机刷新间隔（秒）", 0.1, 30.0, 0.05)
	_limit = _named_number(options, "SpawnLimit", "随机场上上限", 1, 24)
	_button(left, "ClearEnemies", "清除场上所有怪物").pressed.connect(clear_enemies_requested.emit)
	_button(left, "ClearDrops", "清除掉落物").pressed.connect(clear_drops_requested.emit)
	_button(left, "RefillPigment", "补充燃料").pressed.connect(refill_requested.emit)

	var fixed := VBoxContainer.new()
	fixed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(fixed)
	_batch_total = _label(fixed, "")
	var counts := GridContainer.new()
	counts.columns = 3
	counts.add_theme_constant_override("h_separation", 12)
	counts.add_theme_constant_override("v_separation", 5)
	fixed.add_child(counts)
	for title in ["颜色", "近战", "远程"]:
		_label(counts, title).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var capacity := ShooterArena.FIXED_SPAWN_POINTS.size()
	for hue: ShooterColor.Hue in ShooterExperimentSettings.BATCH_HUES:
		var color := ShooterColor.LABELS[hue]
		_label(counts, color)
		var melee := _number(counts, "MeleeCount%d" % hue, 0, capacity)
		var ranged := _number(counts, "RangedCount%d" % hue, 0, capacity)
		melee.update_on_text_changed = true
		ranged.update_on_text_changed = true
		melee.get_line_edit().accessibility_name = color + "色近战数量"
		ranged.get_line_edit().accessibility_name = color + "色远程数量"
		melee.value_changed.connect(_update_batch_limits)
		ranged.value_changed.connect(_update_batch_limits)
		_count_inputs[hue] = [melee, ranged]
	_button(fixed, "QueueBatch", "生成一批").pressed.connect(_queue_batch)


func _update_batch_limits(_value := 0.0) -> void:
	if _loading_counts:
		return
	var total := 0
	for pair in _count_inputs.values():
		total += int(pair[0].value) + int(pair[1].value)
	var capacity := ShooterArena.FIXED_SPAWN_POINTS.size()
	var remaining := maxi(0, capacity - total)
	for pair in _count_inputs.values():
		for spin: SpinBox in pair:
			spin.max_value = spin.value + remaining
	_batch_total.text = "固定批次  %d / %d 只" % [total, capacity]


func _build_parameter_page(tabs: TabContainer) -> void:
	var page := _page(tabs, "数值参数")
	var enemies := _grid(page, 5, 480.0)
	for heading in ["敌人", "移速 px/s", "生命", "伤害", "间隔（秒）"]:
		_label(enemies, heading)
	for profile: ShooterExperimentSettings.Profile in PROFILE_LABELS:
		_label(enemies, PROFILE_LABELS[profile])
		_enemy_inputs[profile] = [
			_number(enemies, "Speed%d" % profile, 1, 1000),
			_number(enemies, "Health%d" % profile, 1, 1000),
			_number(enemies, "Damage%d" % profile, 1, 1000),
			_number(enemies, "Interval%d" % profile, 0.1, 5.0, 0.05),
		]
	var player_values := _grid(page, 2, 255.0)
	_player_speed = _named_number(player_values, "PlayerSpeed", "玩家移速（px/s）", 1, 1000)
	_heal = _named_number(player_values, "DropHealing", "每份颜料回血量", 1, 1000)
	for weapon in ShooterExperimentSettings.WEAPONS:
		_weapon_inputs[weapon.kind] = _named_number(player_values, "Weapon%d" % weapon.kind,
			weapon.title + "基础伤害", 1, 1000)


func _page(tabs: TabContainer, title: String) -> HBoxContainer:
	var margin := MarginContainer.new()
	margin.name = title
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	tabs.add_child(margin)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 20)
	margin.add_child(columns)
	return columns


func _label(parent: Control, title: String) -> Label:
	var label := Label.new()
	label.text = title
	parent.add_child(label)
	return label


func _grid(parent: HBoxContainer, columns: int, width: float) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = columns
	grid.custom_minimum_size.x = width
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 7)
	parent.add_child(grid)
	return grid


func _button(parent: Control, id: String, title: String) -> Button:
	var button := Button.new()
	button.name = id
	button.text = title
	button.custom_minimum_size.y = 35.0
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(button)
	return button


func _option(parent: Control, id: String, titles: Array[String]) -> OptionButton:
	var option := OptionButton.new()
	option.name = id
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	option.custom_minimum_size.y = 30.0
	for title in titles:
		option.add_item(title)
	parent.add_child(option)
	return option


func _number(parent: GridContainer, id: String, low: float, high: float, step := 1.0) -> SpinBox:
	var spin := SpinBox.new()
	spin.name = id
	spin.min_value = low
	spin.max_value = high
	spin.step = step
	spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spin.custom_minimum_size = Vector2(75, 30)
	spin.select_all_on_focus = true
	parent.add_child(spin)
	return spin


func _named_number(parent: GridContainer, id: String, title: String,
		low: float, high: float, step := 1.0) -> SpinBox:
	_label(parent, title).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var spin := _number(parent, id, low, high, step)
	spin.get_line_edit().accessibility_name = title
	return spin


func open(settings: ShooterExperimentSettings, status: String) -> void:
	_load(settings)
	batch_queued = false
	show_message(status)
	show()
	_continue.grab_focus()


func read_settings() -> ShooterExperimentSettings:
	var settings := ShooterExperimentSettings.new()
	settings.strategy = _strategy.selected as ShooterExperimentSettings.SpawnStrategy
	settings.spawn_mode = _mode.selected as ShooterTuning.SpawnMode
	settings.spawn_interval = _read_number(_interval)
	settings.max_enemies = int(_read_number(_limit))
	settings.player_speed = _read_number(_player_speed)
	settings.heal_amount = int(_read_number(_heal))
	for hue: ShooterColor.Hue in ShooterExperimentSettings.BATCH_HUES:
		var inputs := _count_inputs[hue]
		settings.melee_count_by_hue[hue] = int(_read_number(inputs[0]))
		settings.ranged_count_by_hue[hue] = int(_read_number(inputs[1]))
	for profile: ShooterExperimentSettings.Profile in _enemy_inputs:
		var inputs := _enemy_inputs[profile]
		settings.enemy_stats[profile] = ShooterExperimentSettings.EnemyStats.new(
			_read_number(inputs[0]), int(_read_number(inputs[1])), int(_read_number(inputs[2])),
			_read_number(inputs[3])
		)
	for kind: ShooterWeapon.Kind in _weapon_inputs:
		settings.weapon_damage[kind] = int(_read_number(_weapon_inputs[kind]))
	return settings


func _load(settings: ShooterExperimentSettings) -> void:
	_strategy.select(settings.strategy)
	_mode.select(settings.spawn_mode)
	_interval.value = settings.spawn_interval
	_limit.value = settings.max_enemies
	_player_speed.value = settings.player_speed
	_heal.value = settings.heal_amount
	_loading_counts = true
	for hue: ShooterColor.Hue in ShooterExperimentSettings.BATCH_HUES:
		var inputs := _count_inputs[hue]
		inputs[0].max_value = ShooterArena.FIXED_SPAWN_POINTS.size()
		inputs[1].max_value = ShooterArena.FIXED_SPAWN_POINTS.size()
		inputs[0].value = settings.melee_count_by_hue[hue]
		inputs[1].value = settings.ranged_count_by_hue[hue]
	_loading_counts = false
	_update_batch_limits()
	for profile: ShooterExperimentSettings.Profile in _enemy_inputs:
		var inputs := _enemy_inputs[profile]
		var stats := settings.enemy_stats[profile]
		inputs[0].value = stats.speed
		inputs[1].value = stats.health
		inputs[2].value = stats.damage
		inputs[3].value = stats.interval
	for kind: ShooterWeapon.Kind in _weapon_inputs:
		_weapon_inputs[kind].value = settings.weapon_damage[kind]


func _read_number(spin: SpinBox) -> float:
	if spin.get_line_edit().is_editing():
		spin.apply()
	return spin.value


func _queue_batch() -> void:
	if _strategy.selected != ShooterExperimentSettings.SpawnStrategy.FIXED:
		show_message("先选择固定批次模式。")
		return
	batch_queued = true
	show_message("继续时生成一批，重开时按当前配置开局。")


func _on_strategy_changed(_index: int) -> void:
	batch_queued = false
	show_message("")


func _reset() -> void:
	var focused := get_viewport().gui_get_focus_owner()
	if focused != null:
		focused.release_focus()
	_load(ShooterExperimentSettings.new())
	batch_queued = false
	show_message("默认值已填入，继续或重开时应用。")


func close_spawn_choices() -> bool:
	for option in [_strategy, _mode]:
		if option.get_popup().visible:
			option.get_popup().hide()
			return true
	return false


func show_message(message: String) -> void:
	_message.text = message
