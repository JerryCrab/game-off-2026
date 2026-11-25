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
var _obstacles: CheckBox
var _parameter_inputs: Dictionary[String, SpinBox]
var _array_inputs: Dictionary[String, Array]
var _multiplier_inputs: Array[SpinBox]
var _continue: Button
var _message: Label
var _batch_total: Label
var _count_inputs: Dictionary[ShooterColor.Hue, Array]
var _loading_counts := false
var _weapon_inputs: Dictionary[ShooterWeapon.Kind, Dictionary]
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
	var scroll := ScrollContainer.new()
	scroll.name = "数值参数"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(scroll)
	var page := VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 10)
	scroll.add_child(page)
	var player := _section(page, "玩家", 2)
	_parameter(player, "player_speed", "PlayerSpeed", "移速（px/s）", 1, 1000)
	_parameter(player, "player_health", "PlayerHealth", "生命上限", 1, 1000)
	_parameter(player, "switch_interval", "SwitchInterval", "换色冷却（秒）", 0, 10, 0.01)
	_parameter(player, "stagger_duration", "StaggerDuration", "破韧硬直（秒）", 0, 10, 0.01)
	_parameter(player, "guard_break_distance", "GuardBreakDistance", "破韧击退距离（px）", 0, 1000)
	_parameter(player, "weakness_duration", "WeaknessDuration", "虚弱时长（秒）", 0, 30, 0.05)
	_parameter(player, "weakness_taken", "WeaknessTaken", "虚弱受伤倍率", 0, 10, 0.01)
	_parameter(player, "weakness_dealt", "WeaknessDealt", "虚弱输出倍率", 0, 10, 0.01)
	for hue: ShooterColor.Hue in ShooterColor.PIGMENTS:
		var color := ShooterColor.LABELS[hue]
		var limit := _array_parameter(player, "pigment_limits", "PigmentLimit%d" % hue,
			color + "色颜料上限", 1, 1000)
		var initial := _array_parameter(player, "initial_pigments", "InitialPigment%d" % hue,
			color + "色初始颜料（重开生效）", 0, 1000)
		limit.value_changed.connect(func(value: float) -> void: initial.max_value = value)

	var enemies := _section(page, "敌人", 5)
	for heading in ["类型", "移速 px/s", "生命", "伤害", "攻击间隔（秒）"]:
		_label(enemies, heading)
	for profile: ShooterExperimentSettings.Profile in PROFILE_LABELS:
		_label(enemies, PROFILE_LABELS[profile])
		_enemy_inputs[profile] = [
			_number(enemies, "Speed%d" % profile, 1, 1000),
			_number(enemies, "Health%d" % profile, 1, 1000),
			_number(enemies, "Damage%d" % profile, 1, 1000),
			_number(enemies, "Interval%d" % profile, 0.1, 5.0, 0.01),
		]
	var enemy_options := _grid(page, 2, 0)
	for index in range(2):
		var kind := ["近战", "远程"][index] as String
		_array_parameter(enemy_options, "enemy_windups", "EnemyWindup%d" % index,
			kind + "前摇（秒，最多为间隔的一半）", 0, 5, 0.01)
		_array_parameter(enemy_options, "enemy_ranges", "EnemyRange%d" % index,
			kind + "攻击距离（px）", 1, 1200)
	_parameter(enemy_options, "enemy_projectile_speed", "EnemyProjectileSpeed", "敌人弹速（px/s）", 1, 5000)

	for weapon in ShooterExperimentSettings.WEAPONS:
		_build_weapon_section(page, weapon)

	var rules := _section(page, "战斗规则", 2)
	_parameter(rules, "projectile_lifetime", "ProjectileLifetime", "敌我子弹存续（秒）", 0.05, 30, 0.05)
	var multipliers := _grid(page, 6, 0)
	_label(multipliers, "伤害倍率（攻 → 防）")
	for target in ShooterColor.LABELS:
		_label(multipliers, target)
	for attack: int in range(ShooterColor.LABELS.size()):
		_label(multipliers, ShooterColor.LABELS[attack])
		for target: int in range(ShooterColor.LABELS.size()):
			var input := _number(multipliers, "Multiplier%d_%d" % [attack, target], 0, 10, 0.01)
			input.get_line_edit().accessibility_name = "%s攻%s伤害倍率" % [
				ShooterColor.LABELS[attack], ShooterColor.LABELS[target]]
			_multiplier_inputs.append(input)

	var pickups := _section(page, "补给与掉落", 2)
	_parameter(pickups, "pigment_drop_chance", "PigmentDropChance", "颜料掉落概率（%）", 0, 100)
	_parameter(pickups, "pigment_drop_amount", "PigmentDropAmount", "每份掉落补充颜料", 0, 1000)
	_parameter(pickups, "heal_amount", "DropHealing", "每份颜料回血量", 0, 1000)
	_parameter(pickups, "barrel_amount", "BarrelAmount", "每桶补充颜料", 0, 1000)

	var arena := _section(page, "场地与刷新", 2)
	_label(arena, "固定障碍物（重开生效）")
	_obstacles = CheckBox.new()
	_obstacles.name = "ObstaclesEnabled"
	_obstacles.text = "开启"
	arena.add_child(_obstacles)
	_parameter(arena, "first_spawn_delay", "FirstSpawnDelay", "随机首刷延迟（秒，重开生效）", 0.05, 30, 0.05)
	_parameter(arena, "spawn_safe_distance", "SpawnSafeDistance", "随机刷怪安全距离（px）", 0, 1200)


func _build_weapon_section(page: VBoxContainer, weapon: ShooterWeapon) -> void:
	var grid := _section(page, "武器 · " + weapon.title, 2)
	var options := {
		"damage": ["基础伤害", 1, 1000, 1],
		"interval": ["攻击间隔（秒）", 0.01, 10, 0.01],
		"pigment_cost": ["每次攻击消耗颜料", 0, 1000, 1],
		"reach": ["攻击距离 / 射程（px）", 1, 1500, 1],
		"windup": ["攻击前摇（秒）", 0, 10, 0.01],
		"player_displacement": ["攻击后位移（px）", -500, 500, 1],
		"firing_move_scale": ["攻击时移速系数", 0, 2, 0.01],
	}
	if weapon.projectile_count == 0:
		options["sweep_degrees"] = ["扫击角（度）", 1, 360, 1]
		options["knockback"] = ["击退距离（px）", 0, 500, 1]
	else:
		options["projectile_count"] = ["子弹数", 1, 30, 1]
		options["projectile_speed"] = ["子弹速度（px/s）", 1, 5000, 1]
		options["spread_degrees"] = ["散布角（度）", 0, 180, 1]
		if weapon.kind == ShooterWeapon.Kind.AUTOMATIC:
			options["spread_ramp_time"] = ["持续射击散布增长时间（秒）", 0.01, 10, 0.01]
	var inputs: Dictionary[String, SpinBox]
	for field: String in options:
		var spec: Array = options[field]
		var id := "Weapon%d" % weapon.kind if field == "damage" else "Weapon%d_%s" % [weapon.kind, field]
		inputs[field] = _named_number(grid, id, spec[0], spec[1], spec[2], spec[3])
	_weapon_inputs[weapon.kind] = inputs


func _section(page: VBoxContainer, title: String, columns: int) -> GridContainer:
	_label(page, title).add_theme_font_size_override("font_size", 19)
	return _grid(page, columns, 0)


func _parameter(parent: GridContainer, field: String, id: String, title: String,
		low: float, high: float, step := 1.0) -> void:
	_parameter_inputs[field] = _named_number(parent, id, title, low, high, step)


func _array_parameter(parent: GridContainer, field: String, id: String, title: String,
		low: float, high: float, step := 1.0) -> SpinBox:
	var input := _named_number(parent, id, title, low, high, step)
	if not _array_inputs.has(field):
		_array_inputs[field] = []
	_array_inputs[field].append(input)
	return input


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


func _grid(parent: Control, columns: int, width: float) -> GridContainer:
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
	settings.obstacles_enabled = _obstacles.button_pressed
	for field: String in _parameter_inputs:
		settings.set(field, _read_number(_parameter_inputs[field]))
	for field: String in _array_inputs:
		var values: Array = settings.get(field)
		for index in range(values.size()):
			values[index] = _read_number(_array_inputs[field][index])
	var color_count := ShooterColor.LABELS.size()
	for index in range(_multiplier_inputs.size()):
		@warning_ignore("integer_division")
		settings.damage_multipliers[index / color_count][index % color_count] = _read_number(_multiplier_inputs[index])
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
		for field: String in _weapon_inputs[kind]:
			settings.weapon_stats[kind].set(field, _read_number(_weapon_inputs[kind][field]))
	return settings


func _load(settings: ShooterExperimentSettings) -> void:
	_strategy.select(settings.strategy)
	_mode.select(settings.spawn_mode)
	_interval.value = settings.spawn_interval
	_limit.value = settings.max_enemies
	_obstacles.button_pressed = settings.obstacles_enabled
	for field: String in _parameter_inputs:
		_parameter_inputs[field].value = settings.get(field)
	for field: String in _array_inputs:
		var values: Array = settings.get(field)
		for index in range(values.size()):
			_array_inputs[field][index].value = values[index]
	var color_count := ShooterColor.LABELS.size()
	for index in range(_multiplier_inputs.size()):
		@warning_ignore("integer_division")
		_multiplier_inputs[index].value = settings.damage_multipliers[index / color_count][index % color_count]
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
		for field: String in _weapon_inputs[kind]:
			_weapon_inputs[kind][field].value = settings.weapon_stats[kind].get(field)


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
