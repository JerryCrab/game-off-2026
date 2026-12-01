class_name ShooterExperimentMenu
extends ColorRect

signal apply_requested(restart: bool)
signal clear_enemies_requested
signal clear_drops_requested
signal refill_requested

static var PROFILE_LABELS := {
	ShooterExperimentSettings.Profile.COLOR_MELEE: GameText.t("彩色近战"),
	ShooterExperimentSettings.Profile.COLOR_RANGED: GameText.t("彩色远程"),
	ShooterExperimentSettings.Profile.WHITE: GameText.t("白色"),
	ShooterExperimentSettings.Profile.BLACK: GameText.t("黑色"),
}
static var BEHAVIOR_TITLES := {
	ShooterEnemyBehavior.Preset.RANGED_STATIONARY: GameText.t("就位射击"),
	ShooterEnemyBehavior.Preset.RANGED_INTERMITTENT: GameText.t("间歇追击射击"),
	ShooterEnemyBehavior.Preset.MELEE_CHASE: GameText.t("持续追击"),
	ShooterEnemyBehavior.Preset.MELEE_ALERT: GameText.t("范围警戒"),
	ShooterEnemyBehavior.Preset.WANDER_DISCOVERY: GameText.t("游荡发现"),
}
const ExperimentConfigFile := preload("res://scripts/experiment_config_file.gd")

var _strategy: OptionButton
var _mode: OptionButton
var _interval: SpinBox
var _limit: SpinBox
var _obstacles: CheckBox
var _parameter_inputs: Dictionary[String, SpinBox]
var _array_inputs: Dictionary[String, Array]
var _multiplier_inputs: Array[SpinBox]
var _knockback_inputs: Array[SpinBox]
var _continue: Button
var _message: Label
var _batch_total: Label
var _count_inputs: Dictionary[ShooterColor.Hue, Array]
var _loading_counts := false
var _weapon_inputs: Dictionary[ShooterWeapon.Kind, Dictionary]
var _enemy_inputs: Dictionary[ShooterExperimentSettings.Profile, Array]
var _melee_preset_groups: Array[ButtonGroup]
var _ranged_preset_groups: Array[ButtonGroup]
var _behavior_inputs: Dictionary[String, SpinBox]
var _skill_numbers: Dictionary[String, Dictionary]
var _skill_toggles: Dictionary[String, Dictionary]
var _config_file := ExperimentConfigFile.new()
var _config_dialog: FileDialog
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
	var title := _label(content, GameText.t("实验设置"))
	title.add_theme_font_size_override("font_size", 27)
	var tabs := TabContainer.new()
	tabs.name = "Tabs"
	tabs.custom_minimum_size.y = 330.0
	content.add_child(tabs)
	_build_spawn_page(tabs)
	_build_parameter_page(tabs)
	_build_preset_page(tabs)
	_build_behavior_parameters_page(tabs)
	_message = _label(content, "")
	_message.custom_minimum_size.y = 24.0
	_message.add_theme_color_override("font_color", Color("#c7dce0"))

	var actions := HBoxContainer.new()
	content.add_child(actions)
	_button(actions, "ImportConfig", GameText.t("导入配置")).pressed.connect(_open_config_dialog.bind(false))
	_button(actions, "ExportConfig", GameText.t("导出配置")).pressed.connect(_open_config_dialog.bind(true))
	_button(actions, "Reset", GameText.t("恢复默认")).pressed.connect(_reset)
	_continue = _button(actions, "Continue", GameText.t("继续"))
	_continue.pressed.connect(apply_requested.emit.bind(false))
	_button(actions, "Restart", GameText.t("重开")).pressed.connect(apply_requested.emit.bind(true))
	_config_dialog = FileDialog.new()
	_config_dialog.name = "ConfigFileDialog"
	_config_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_config_dialog.add_filter("*.json", GameText.t("JSON 配置"))
	_config_dialog.file_selected.connect(_config_file_selected)
	add_child(_config_dialog)


func _build_spawn_page(tabs: TabContainer) -> void:
	var page := _page(tabs, GameText.t("怪物生成"))
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 340.0
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 8)
	page.add_child(left)
	var options := GridContainer.new()
	options.columns = 2
	options.add_theme_constant_override("v_separation", 7)
	left.add_child(options)
	_label(options, GameText.t("生成模式"))
	_strategy = _option(options, "Strategy", [GameText.t("随机无限"), GameText.t("固定批次")])
	_strategy.item_selected.connect(_on_strategy_changed)
	_label(options, GameText.t("随机敌人类型"))
	_mode = _option(options, "EnemyType", [GameText.t("混合"), GameText.t("仅近战"), GameText.t("仅远程")])
	_interval = _named_number(options, "SpawnInterval", GameText.t("随机刷新间隔（秒）"), 0.1, 30.0, 0.05)
	_limit = _named_number(options, "SpawnLimit", GameText.t("随机场上上限"), 1, 24)
	_button(left, "ClearEnemies", GameText.t("清除场上所有怪物")).pressed.connect(clear_enemies_requested.emit)
	_button(left, "ClearDrops", GameText.t("清除掉落物")).pressed.connect(clear_drops_requested.emit)
	_button(left, "RefillPigment", GameText.t("补充燃料")).pressed.connect(refill_requested.emit)

	var fixed := VBoxContainer.new()
	fixed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(fixed)
	_batch_total = _label(fixed, "")
	var counts := GridContainer.new()
	counts.columns = 3
	counts.add_theme_constant_override("h_separation", 12)
	counts.add_theme_constant_override("v_separation", 5)
	fixed.add_child(counts)
	for title in [GameText.t("颜色"), GameText.t("近战"), GameText.t("远程")]:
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
	_button(fixed, "QueueBatch", GameText.t("生成一批")).pressed.connect(_queue_batch)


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
	_batch_total.text = GameText.f("固定批次  %d / %d 只", [total, capacity])


func _build_parameter_page(tabs: TabContainer) -> void:
	var scroll := ScrollContainer.new()
	scroll.name = GameText.t("数值参数")
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(scroll)
	var page := VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 10)
	scroll.add_child(page)
	var player := _section(page, GameText.t("玩家"), 2)
	_parameter(player, "player_speed", "PlayerSpeed", GameText.t("移速（px/s）"), 1, 1000)
	_parameter(player, "player_health", "PlayerHealth", GameText.t("生命上限"), 1, 1000)
	_parameter(player, "player_acceleration", "PlayerAcceleration", GameText.t("起步加速度（px/s²，0 为立即到速）"), 0, 20000)
	_parameter(player, "player_deceleration", "PlayerDeceleration", GameText.t("停下减速度（px/s²，0 为立即停下）"), 0, 20000)
	_parameter(player, "player_trail_time", "PlayerTrailTime", GameText.t("移动拖尾时长（秒，0 为关闭）"), 0, 2, 0.01)
	_parameter(player, "switch_interval", "SwitchInterval", GameText.t("换色冷却（秒）"), 0, 10, 0.01)
	_parameter(player, "shift_hold_time", "ShiftHoldTime", GameText.t("长按 Shift 呼出轮盘（秒）"), 0.05, 2, 0.01)
	_parameter(player, "shift_double_time", "ShiftDoubleTime", GameText.t("双击 Shift 切白色的间隔（秒）"), 0.05, 2, 0.01)
	_parameter(player, "wheel_time_scale", "WheelTimeScale", GameText.t("轮盘子弹时间倍率"), 0.01, 1, 0.01)
	_parameter(player, "pigment_per_damage", "PigmentPerDamage", GameText.t("每点伤害消耗颜料（0 为按发射扣武器消耗）"), 0, 5, 0.01)
	_parameter(player, "stagger_duration", "StaggerDuration", GameText.t("破韧硬直（秒）"), 0, 10, 0.01)
	_parameter(player, "guard_break_distance", "GuardBreakDistance", GameText.t("破韧击退距离（px）"), 0, 1000)
	_parameter(player, "knockback_time", "KnockbackTime", GameText.t("击退位移时长（秒，敌我共用）"), 0, 2, 0.01)
	_parameter(player, "weakness_duration", "WeaknessDuration", GameText.t("虚弱时长（秒）"), 0, 30, 0.05)
	_parameter(player, "weakness_taken", "WeaknessTaken", GameText.t("虚弱受伤倍率"), 0, 10, 0.01)
	_parameter(player, "weakness_dealt", "WeaknessDealt", GameText.t("虚弱输出倍率"), 0, 10, 0.01)
	for hue: ShooterColor.Hue in ShooterColor.PIGMENTS:
		var color := ShooterColor.LABELS[hue]
		var limit := _array_parameter(player, "pigment_limits", "PigmentLimit%d" % hue,
			color + GameText.t("色颜料上限"), 1, 1000)
		var initial := _array_parameter(player, "initial_pigments", "InitialPigment%d" % hue,
			color + GameText.t("色初始颜料（重开生效）"), 0, 1000)
		limit.value_changed.connect(func(value: float) -> void: initial.max_value = value)

	var enemies := _section(page, GameText.t("敌人"), 5)
	for heading in [GameText.t("类型"), GameText.t("移速 px/s"), GameText.t("生命"), GameText.t("伤害"), GameText.t("攻击间隔（秒）")]:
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
		var kind := [GameText.t("近战"), GameText.t("远程")][index] as String
		_array_parameter(enemy_options, "enemy_windups", "EnemyWindup%d" % index,
			kind + GameText.t("前摇（秒，最多为间隔的一半）"), 0, 5, 0.01)
		_array_parameter(enemy_options, "enemy_ranges", "EnemyRange%d" % index,
			kind + GameText.t("攻击距离（px）"), 1, 1200)
	_parameter(enemy_options, "enemy_projectile_speed", "EnemyProjectileSpeed", GameText.t("敌人弹速（px/s）"), 1, 5000)

	for weapon in ShooterExperimentSettings.WEAPONS:
		_build_weapon_section(page, weapon)

	var rules := _section(page, GameText.t("战斗规则"), 2)
	_parameter(rules, "projectile_lifetime", "ProjectileLifetime", GameText.t("敌我子弹存续（秒）"), 0.05, 30, 0.05)
	var multipliers := _grid(page, 6, 0)
	_label(multipliers, GameText.t("伤害倍率（攻 → 防）"))
	for target in ShooterColor.LABELS:
		_label(multipliers, target)
	for attack: int in range(ShooterColor.LABELS.size()):
		_label(multipliers, ShooterColor.LABELS[attack])
		for target: int in range(ShooterColor.LABELS.size()):
			var input := _number(multipliers, "Multiplier%d_%d" % [attack, target], 0, 10, 0.01)
			input.get_line_edit().accessibility_name = "%s攻%s伤害倍率" % [
				ShooterColor.LABELS[attack], ShooterColor.LABELS[target]]
			_multiplier_inputs.append(input)
	var knock_table := _grid(page, 6, 0)
	_label(knock_table, GameText.t("击退倍率（攻 → 防）"))
	for target in ShooterColor.LABELS:
		_label(knock_table, target)
	for attack: int in range(ShooterColor.LABELS.size()):
		_label(knock_table, ShooterColor.LABELS[attack])
		for target: int in range(ShooterColor.LABELS.size()):
			var input := _number(knock_table, "KnockMultiplier%d_%d" % [attack, target], 0, 10, 0.05)
			input.get_line_edit().accessibility_name = "%s推%s击退倍率" % [
				ShooterColor.LABELS[attack], ShooterColor.LABELS[target]]
			_knockback_inputs.append(input)
	var knock_hint := _label(page, GameText.t("击退倍率同时乘在击退距离和停顿时间上，敌人推玩家也用这张表。为 0 时推不动，被打的一方头上显示「顶住」。"))
	knock_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	knock_hint.add_theme_color_override("font_color", Color("#b7cdd4"))

	var pickups := _section(page, GameText.t("补给与掉落"), 2)
	_parameter(pickups, "pigment_drop_chance", "PigmentDropChance", GameText.t("颜料掉落概率（%）"), 0, 100)
	_parameter(pickups, "pigment_drop_amount", "PigmentDropAmount", GameText.t("每份掉落补充颜料"), 0, 1000)
	_parameter(pickups, "heal_amount", "DropHealing", GameText.t("每份颜料回血量"), 0, 1000)
	_parameter(pickups, "barrel_amount", "BarrelAmount", GameText.t("每桶补充颜料"), 0, 1000)

	var arena := _section(page, GameText.t("场地与刷新"), 2)
	_label(arena, GameText.t("固定障碍物（重开生效）"))
	_obstacles = CheckBox.new()
	_obstacles.name = "ObstaclesEnabled"
	_obstacles.text = GameText.t("开启")
	arena.add_child(_obstacles)
	_config_file.register(_obstacles)
	_parameter(arena, "first_spawn_delay", "FirstSpawnDelay", GameText.t("随机首刷延迟（秒，重开生效）"), 0.05, 30, 0.05)
	_parameter(arena, "spawn_safe_distance", "SpawnSafeDistance", GameText.t("随机刷怪安全距离（px）"), 0, 1200)


func _build_weapon_section(page: VBoxContainer, weapon: ShooterWeapon) -> void:
	var grid := _section(page, GameText.t("武器 · ") + weapon.display_title(), 2)
	var options := {
		"damage": [GameText.t("基础伤害"), 1, 1000, 1],
		"interval": [GameText.t("攻击间隔（秒）"), 0.01, 10, 0.01],
		"pigment_cost": [GameText.t("每次攻击消耗颜料"), 0, 1000, 1],
		"reach": [GameText.t("攻击距离 / 射程（px）"), 1, 1500, 1],
		"windup": [GameText.t("攻击前摇（秒）"), 0, 10, 0.01],
		"player_displacement": [GameText.t("攻击后位移（px）"), -500, 500, 1],
		"firing_move_scale": [GameText.t("攻击时移速系数"), 0, 2, 0.01],
		"knockback": [GameText.t("命中击退敌人（px）"), 0, 500, 1],
		"hit_stun": [GameText.t("命中敌人停顿（秒）"), 0, 5, 0.01],
		"hit_slow": [GameText.t("命中减速比例（0.5 为移速减半，0 为不减速）"), 0, 0.9, 0.05],
		"slow_time": [GameText.t("减速持续（秒）"), 0, 10, 0.1],
	}
	var melee := weapon.kind in [ShooterWeapon.Kind.KNIFE, ShooterWeapon.Kind.SWORD]
	if melee:
		options["sweep_degrees"] = [GameText.t("扫击角（度）"), 1, 360, 1]
	if weapon.kind == ShooterWeapon.Kind.SWORD:
		options["spin_max_time"] = [GameText.t("按住旋转：最长转几秒（0 为不能转）"), 0, 60, 0.1]
		options["spin_ramp_time"] = [GameText.t("旋转加速到最快的时间（秒）"), 0.01, 30, 0.01]
		options["spin_start_turns"] = [GameText.t("刚开始的转速（圈 / 秒）"), 0, 20, 0.05]
		options["spin_max_turns"] = [GameText.t("最快转速（圈 / 秒）"), 0.05, 20, 0.05]
		options["spin_damage_scale"] = [GameText.t("旋转每次扫中的伤害倍率（乘基础伤害）"), 0, 10, 0.05]
		options["spin_pigment_rate"] = [GameText.t("彩色旋转每秒额外消耗颜料"), 0, 100, 0.1]
		options["spin_dizzy_time"] = [GameText.t("转完眩晕（秒，提前松开按转过的时长折算）"), 0, 10, 0.1]
	if not melee:
		options["projectile_count"] = [GameText.t("子弹数"), 1, 30, 1]
		options["projectile_speed"] = [GameText.t("子弹速度（px/s）"), 1, 5000, 1]
		options["spread_degrees"] = [GameText.t("散布角（度）"), 0, 180, 1]
		options["knockback_stack"] = [GameText.t("击退按命中弹数叠加（满额颗数，1 为不叠加）"), 1, 30, 1]
		if weapon.kind in [ShooterWeapon.Kind.AUTOMATIC, ShooterWeapon.Kind.RAINBOW]:
			options["spread_ramp_time"] = [GameText.t("持续射击散布增长时间（秒）"), 0.01, 10, 0.01]
	var inputs: Dictionary[String, SpinBox]
	for field: String in options:
		var spec: Array = options[field]
		var id := "Weapon%d" % weapon.kind if field == "damage" else "Weapon%d_%s" % [weapon.kind, field]
		inputs[field] = _named_number(grid, id, spec[0], spec[1], spec[2], spec[3])
	_weapon_inputs[weapon.kind] = inputs


func _build_preset_page(tabs: TabContainer) -> void:
	var margin := MarginContainer.new()
	margin.name = GameText.t("行为预设")
	tabs.add_child(margin)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 10)
	margin.add_child(page)
	_label(page, GameText.t("按敌人的出生颜色选择预设。新生成的敌人采用新预设。"))
	var tables := HBoxContainer.new()
	tables.add_theme_constant_override("separation", 22)
	page.add_child(tables)
	_build_preset_table(tables, GameText.t("近战"), _melee_preset_groups,
		[ShooterEnemyBehavior.Preset.MELEE_CHASE, ShooterEnemyBehavior.Preset.MELEE_ALERT,
			ShooterEnemyBehavior.Preset.WANDER_DISCOVERY])
	_build_preset_table(tables, GameText.t("远程"), _ranged_preset_groups,
		[ShooterEnemyBehavior.Preset.RANGED_STATIONARY, ShooterEnemyBehavior.Preset.RANGED_INTERMITTENT,
			ShooterEnemyBehavior.Preset.WANDER_DISCOVERY])
	var hint := _label(page, GameText.t("随机模式只生成红、绿、蓝和黑色近战，以及红、绿、蓝色远程。可用固定批次测试其余类型。"))
	hint.add_theme_color_override("font_color", Color("#b7cdd4"))


func _build_preset_table(parent: HBoxContainer, title: String, groups: Array[ButtonGroup],
		presets: Array[ShooterEnemyBehavior.Preset]) -> void:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(column)
	_label(column, title).add_theme_font_size_override("font_size", 19)
	var grid := _grid(column, presets.size() + 1, 0)
	_label(grid, GameText.t("颜色"))
	for preset in presets:
		_label(grid, BEHAVIOR_TITLES[preset]).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for hue in range(ShooterColor.LABELS.size()):
		var color := ShooterColor.LABELS[hue]
		_label(grid, color)
		var group := ButtonGroup.new()
		groups.append(group)
		_config_file.register_preset("%sPreset%d" % ["Melee" if title == GameText.t("近战") else "Ranged", hue], group)
		for preset in presets:
			var radio := Button.new()
			radio.name = "Preset%s%d_%d" % ["Melee" if title == GameText.t("近战") else "Ranged", hue, preset]
			radio.accessibility_name = "%s色%s · %s" % [color, title, BEHAVIOR_TITLES[preset]]
			radio.set_meta("preset", preset)
			radio.toggle_mode = true
			radio.button_group = group
			radio.text = "○"
			radio.toggled.connect(func(selected: bool) -> void: radio.text = "●" if selected else "○")
			radio.custom_minimum_size = Vector2(40, 28)
			radio.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			grid.add_child(radio)


func _build_behavior_parameters_page(tabs: TabContainer) -> void:
	var scroll := ScrollContainer.new()
	scroll.name = GameText.t("行为参数")
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(scroll)
	var page := VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 10)
	scroll.add_child(page)
	var hint := _label(page, GameText.t("继续后，场上和之后生成的敌人共用这些参数。已开始的蓄力和冷却按原计时结束。"))
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_color_override("font_color", Color("#b7cdd4"))
	var behavior_grid := _section(page, GameText.t("行为条件"), 2)
	_behavior_number(behavior_grid, "alert_distance", "AlertDistance", GameText.t("警戒距离（px）"), 1, 1200)
	_behavior_number(behavior_grid, "discovery_distance", "DiscoveryDistance", GameText.t("发现距离（px）"), 1, 1200)
	_behavior_number(behavior_grid, "lose_sight_time", "LoseSightTime", GameText.t("丢失视线等待（秒）"), 0, 30, 0.05)
	_behavior_number(behavior_grid, "wander_radius", "WanderRadius", GameText.t("游荡范围（px）"), 1, 1200)
	_behavior_number(behavior_grid, "wander_interval", "WanderInterval", GameText.t("重选游荡点间隔（秒）"), 0.05, 30, 0.05)
	_behavior_number(behavior_grid, "pursuit_chance", "PursuitChance", GameText.t("攻击后短追击概率（%）"), 0, 100)
	_behavior_number(behavior_grid, "pursuit_time", "PursuitTime", GameText.t("短追击时长（秒）"), 0, 20, 0.05)
	var dash_grid := _section(page, GameText.t("冲刺（仅近战）"), 2)
	_build_skill_fields(dash_grid, "dash", "Dash")
	_behavior_number(dash_grid, "dash_speed", "DashSpeed", GameText.t("冲刺速度（px/s）"), 1, 5000)
	_behavior_number(dash_grid, "dash_distance", "DashDistance", GameText.t("最大冲刺距离（px）"), 1, 1200)
	_behavior_number(dash_grid, "dash_damage", "DashDamage", GameText.t("撞击基础伤害"), 0, 1000)
	_behavior_number(dash_grid, "dash_stun", "DashStun", GameText.t("冲刺后晕厥（秒）"), 0, 10, 0.05)
	_behavior_number(dash_grid, "dash_knockback", "DashKnockback", GameText.t("撞中玩家击退（px）"), 0, 1000)
	var react_grid := _section(page, GameText.t("受击反应（被击退后）"), 2)
	_behavior_number(react_grid, "react_min_knockback", "ReactMinKnockback", GameText.t("触发反应的最小击退（px）"), 0, 1000)
	_behavior_number(react_grid, "rush_chance", "RushChance", GameText.t("近战反扑概率（%）"), 0, 100)
	_behavior_number(react_grid, "rush_speed_scale", "RushSpeedScale", GameText.t("反扑移速倍率"), 0.1, 10, 0.05)
	_behavior_number(react_grid, "rush_time", "RushTime", GameText.t("反扑最长时间（秒）"), 0, 10, 0.05)
	_behavior_number(react_grid, "cover_chance", "CoverChance", GameText.t("远程找掩体概率（%）"), 0, 100)
	_behavior_number(react_grid, "cover_time", "CoverTime", GameText.t("躲藏时长（秒）"), 0, 30, 0.05)
	_behavior_number(react_grid, "cover_distance", "CoverDistance", GameText.t("找掩体最远距离（px）"), 0, 1200)
	var react_hint := _label(page, GameText.t("被击退到最小击退以上、停顿结束后触发：近战按移速倍率冲回玩家身边，进入攻击距离或超时后恢复；远程找附近玩家看不到的掩体位置躲起来，躲藏期间不射击，被玩家绕到视线里会换一个掩体，找不到就照常行动。"))
	react_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	react_hint.add_theme_color_override("font_color", Color("#b7cdd4"))
	_build_skill_fields(_section(page, GameText.t("变色"), 2), "recolor", "Recolor")
	_label(page, GameText.t("变色结束时，玩家需处于红、绿或蓝色才会改变敌人的颜色。"))


func _behavior_number(grid: GridContainer, field: String, id: String, title: String,
		low: float, high: float, step := 1.0) -> void:
	_behavior_inputs[field] = _named_number(grid, id, title, low, high, step)


func _build_skill_fields(grid: GridContainer, skill_name: String, id: String) -> void:
	var toggles := {}
	for entry in [["enabled", "Enabled", GameText.t("启用技能")], ["requires_sight", "RequiresSight", GameText.t("要求视线畅通")]]:
		_label(grid, entry[2])
		var check := CheckBox.new()
		check.name = id + entry[1]
		check.text = GameText.t("是")
		check.accessibility_name = entry[2]
		grid.add_child(check)
		_config_file.register(check)
		toggles[entry[0]] = check
	_skill_toggles[skill_name] = toggles
	_skill_numbers[skill_name] = {
		"chance": _named_number(grid, id + "Chance", GameText.t("触发概率（%）"), 0, 100),
		"cooldown": _named_number(grid, id + "Cooldown", GameText.t("冷却（秒）"), 0, 60, 0.05),
		"minimum_distance": _named_number(grid, id + "MinDistance", GameText.t("最近触发距离（px）"), 0, 1200),
		"maximum_distance": _named_number(grid, id + "MaxDistance", GameText.t("最远触发距离（px）"), 0, 1200),
		"charge": _named_number(grid, id + "Charge", GameText.t("蓄力时长（秒）"), 0.05, 20, 0.05),
	}
	var minimum: SpinBox = _skill_numbers[skill_name]["minimum_distance"]
	var maximum: SpinBox = _skill_numbers[skill_name]["maximum_distance"]
	minimum.value_changed.connect(func(value: float) -> void: maximum.min_value = value)


func _read_behavior_parameters(parameters: ShooterEnemyBehavior.Parameters) -> void:
	for field: String in _behavior_inputs:
		parameters.set(field, _read_number(_behavior_inputs[field]))
	for skill_name: String in _skill_numbers:
		var skill: ShooterEnemyBehavior.Skill = parameters.get(skill_name)
		for field: String in _skill_numbers[skill_name]:
			skill.set(field, _read_number(_skill_numbers[skill_name][field]))
		for field: String in _skill_toggles[skill_name]:
			skill.set(field, _skill_toggles[skill_name][field].button_pressed)


func _load_behavior_parameters(parameters: ShooterEnemyBehavior.Parameters) -> void:
	for field: String in _behavior_inputs:
		_behavior_inputs[field].value = parameters.get(field)
	for skill_name: String in _skill_numbers:
		var skill: ShooterEnemyBehavior.Skill = parameters.get(skill_name)
		for field: String in _skill_numbers[skill_name]:
			_skill_numbers[skill_name][field].value = skill.get(field)
		for field: String in _skill_toggles[skill_name]:
			_skill_toggles[skill_name][field].button_pressed = skill.get(field)


func _load_preset_groups(groups: Array[ButtonGroup], presets: Array[ShooterEnemyBehavior.Preset]) -> void:
	for hue in range(groups.size()):
		for button in groups[hue].get_buttons():
			if button.get_meta("preset") == presets[hue]:
				button.button_pressed = true
				break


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
	_config_file.register(option)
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
	_config_file.register(spin)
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
	for hue in range(ShooterColor.LABELS.size()):
		settings.melee_presets[hue] = _melee_preset_groups[hue].get_pressed_button().get_meta("preset")
		settings.ranged_presets[hue] = _ranged_preset_groups[hue].get_pressed_button().get_meta("preset")
	_read_behavior_parameters(settings.behavior_parameters)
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
	for index in range(_knockback_inputs.size()):
		@warning_ignore("integer_division")
		settings.knockback_multipliers[index / color_count][index % color_count] = _read_number(_knockback_inputs[index])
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
	_load_preset_groups(_melee_preset_groups, settings.melee_presets)
	_load_preset_groups(_ranged_preset_groups, settings.ranged_presets)
	_load_behavior_parameters(settings.behavior_parameters)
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
	for index in range(_knockback_inputs.size()):
		@warning_ignore("integer_division")
		_knockback_inputs[index].value = settings.knockback_multipliers[index / color_count][index % color_count]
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
		show_message(GameText.t("先选择固定批次模式。"))
		return
	batch_queued = true
	show_message(GameText.t("继续时生成一批，重开时按当前配置开局。"))


func _on_strategy_changed(_index: int) -> void:
	batch_queued = false
	show_message("")


func _reset() -> void:
	var focused := get_viewport().gui_get_focus_owner()
	if focused != null:
		focused.release_focus()
	_load(ShooterExperimentSettings.new())
	batch_queued = false
	show_message(GameText.t("默认值已填入，继续或重开时应用。"))


func _open_config_dialog(exporting: bool) -> void:
	# Commit any pending number before focus moves into the file dialog.
	read_settings()
	_config_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE if exporting else FileDialog.FILE_MODE_OPEN_FILE
	_config_dialog.title = GameText.t("导出实验配置") if exporting else GameText.t("导入实验配置")
	_config_dialog.current_file = "shooter-config.json" if exporting else ""
	_config_dialog.popup_centered_ratio(0.82)


func _config_file_selected(path: String) -> void:
	if _config_dialog.file_mode == FileDialog.FILE_MODE_SAVE_FILE:
		var error := _config_file.save(path, _read_number)
		show_message(GameText.t("已导出配置。") if error.is_empty() else error)
		return
	var result := _config_file.load_values(path, _read_number)
	if result.has("error"):
		show_message(result["error"])
		return
	_loading_counts = true
	for pair in _count_inputs.values():
		for spin: SpinBox in pair:
			spin.max_value = ShooterArena.FIXED_SPAWN_POINTS.size()
	_config_file.apply(result["values"])
	_loading_counts = false
	_update_batch_limits()
	batch_queued = false
	var missing := int(result.get("missing", 0))
	show_message(GameText.t("配置已导入，选择「继续」或「重开」应用。") + (
		"" if missing == 0 else GameText.f("文件里缺 %d 项新参数，已保留当前值。", missing)))


func close_spawn_choices() -> bool:
	if _config_dialog.visible:
		_config_dialog.hide()
		return true
	for option in [_strategy, _mode]:
		if option.get_popup().visible:
			option.get_popup().hide()
			return true
	return false


func show_message(message: String) -> void:
	_message.text = message
