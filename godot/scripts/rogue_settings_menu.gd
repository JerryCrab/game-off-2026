extends ShooterExperimentMenu
## 肉鸽测试的参数菜单：保留实验四页，加入肉鸽敌人、房间和 Boss 参数。
## 导出的文件同时包含两部分；也能导入颜料实验导出的配置，此时只替换实验部分。

const RogueRooms := preload("res://scripts/rogue_rooms.gd")
const RogueSettings := preload("res://scripts/rogue_settings.gd")
const RogueConfigFile := preload("res://scripts/rogue_config_file.gd")
const ROGUE_FORMAT := "shooter-lab-rogue"
const ROGUE_VERSION := 1
static var TYPE_COLUMNS := [
	["hp", GameText.t("生命"), 1.0, 5000.0, 1.0], ["speed", GameText.t("移速"), 0.0, 1000.0, 1.0],
	["damage", GameText.t("伤害"), 0.0, 1000.0, 1.0], ["interval", GameText.t("攻击间隔"), 0.05, 10.0, 0.01],
	["windup", GameText.t("前摇"), 0.0, 5.0, 0.01], ["range", GameText.t("攻击距离"), 1.0, 1200.0, 1.0],
	["shots", GameText.t("弹数"), 1.0, 30.0, 1.0], ["spread", GameText.t("散布角"), 0.0, 180.0, 1.0],
	["splash", GameText.t("溅色秒"), 0.0, 10.0, 0.1], ["push", GameText.t("击退玩家"), 0.0, 1000.0, 1.0],
	["kb", GameText.t("受击退倍率"), 0.0, 3.0, 0.05],
]
static var ROOM_COLUMNS := [
	["next_wave", GameText.t("剩几只刷下一波"), 0.0, 10.0, 1.0], ["drop", GameText.t("掉落倍率"), 0.0, 5.0, 0.05],
	["pigment_r", GameText.t("进房红"), 0.0, 1000.0, 1.0], ["pigment_g", GameText.t("进房绿"), 0.0, 1000.0, 1.0],
	["pigment_b", GameText.t("进房蓝"), 0.0, 1000.0, 1.0], ["checkpoint", GameText.t("存档点"), 0.0, 1.0, 1.0],
]
static var GLOBAL_ROWS := [
	["spawn_warning", GameText.t("刷怪预警（秒）"), 0.0, 5.0, 0.05],
	["shift_hint_delay", GameText.t("Shift 提示延迟（秒）"), 0.5, 30.0, 0.1],
	["patrol_detect", GameText.t("巡逻发现距离（px）"), 1.0, 1200.0, 1.0],
	["counter_refund", GameText.t("克制返还：敌人死后，用克制色打它花掉的颜料返还（%，直接飞回）"), 0.0, 300.0, 1.0],
	["own_drop", GameText.t("敌人掉自己的颜色（按它的生命折算成颜料的 %，落在地上）"), 0.0, 300.0, 1.0],
	["black_drop", GameText.t("黑色击杀掉落总量（三色，偏向缺得多的）"), 0.0, 1000.0, 1.0],
	["elite_drop_scale", GameText.t("精英掉落倍率"), 0.0, 10.0, 0.1],
	["clear_pigment", GameText.t("清房奖励：三色各补"), 0.0, 1000.0, 1.0],
	["clear_heal", GameText.t("清房奖励：回血"), 0.0, 1000.0, 1.0],
	["entry_floor", GameText.t("进房颜料保底（不足补到）"), 0.0, 1000.0, 1.0],
	["pickup_magnet", GameText.t("掉落物吸附半径（px，0 为关闭）"), 0.0, 600.0, 1.0],
	["skill_hp_scale", GameText.t("带技能（冲刺 / 变色）的敌人生命倍率"), 0.1, 10.0, 0.1],
	["ability_drop", GameText.t("普通怪掉普通能力（%，教学房不掉）"), 0.0, 100.0, 1.0],
	["elite_ability_drop", GameText.t("精英掉普通能力（%）"), 0.0, 100.0, 1.0],
	["elite_rare_drop", GameText.t("精英掉稀有能力（%，Boss 普通、稀有各必掉一个）"), 0.0, 100.0, 1.0],
	["boss_entry_heal", GameText.t("进 Boss 房回血到（最大生命 %，0 为不回）"), 0.0, 100.0, 1.0],
	["boss_shed_step", GameText.t("Boss 每掉多少生命掉一包克制色颜料（最大生命 %，0 为不掉）"), 0.0, 100.0, 1.0],
	["boss_shed_amount", GameText.t("Boss 每包颜料量"), 0.0, 1000.0, 1.0],
	["boss_shed_heal", GameText.t("Boss 每包附带回血"), 0.0, 1000.0, 1.0],
]

var _rogue_file := RogueConfigFile.new()
var _type_inputs: Dictionary = {}
var _room_inputs: Dictionary = {}
var _global_inputs: Dictionary = {}
var _boss_inputs: Dictionary = {}


func _init() -> void:
	_config_file = RogueConfigFile.new()


func _ready() -> void:
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color = Color(0.035, 0.056, 0.07, 0.86)
	super._ready()
	var tabs := find_child("Tabs", true, false) as TabContainer
	_add_notes(tabs)
	_build_type_page(tabs)
	_build_room_page(tabs)
	_build_boss_page(tabs)
	for node in find_children("*", "Label", true, false):
		var label := node as Label
		if label.text == GameText.t("实验设置"):
			label.text = GameText.t("肉鸽测试设置")
			break


func _add_notes(tabs: TabContainer) -> void:
	var notes := {
		GameText.t("怪物生成"): GameText.t("肉鸽测试按房间波次刷怪，这一页的生成设置不生效，只随配置导出。下面三个按钮照常可用。"),
		GameText.t("数值参数"): GameText.t("肉鸽测试中：敌人数值以「肉鸽敌人」页为准，进房颜料以「肉鸽房间」页为准，「场地与刷新」不生效。其余玩家、武器、倍率和掉落设置都生效，掉落量再乘房间的掉落倍率。"),
		GameText.t("行为预设"): GameText.t("肉鸽房间里每组敌人的行为由房间数据决定，这一页不生效。"),
		GameText.t("行为参数"): GameText.t("肉鸽测试中：冲刺、变色只给房间数据里带技能的敌人（头顶有标记），这一页的「启用」勾选不生效；概率、冷却、距离和其余参数照常生效。"),
	}
	for index in range(tabs.get_tab_count()):
		var page := tabs.get_tab_control(index)
		var text: String = notes.get(String(page.name), "")
		if text.is_empty():
			continue
		var container: Node = page
		while container.get_child_count() > 0 and not (container is VBoxContainer):
			container = container.get_child(0)
		var note := Label.new()
		note.text = text
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.custom_minimum_size.x = 300.0
		note.add_theme_color_override("font_color", Color("#f2c14e"))
		container.add_child(note)
		container.move_child(note, 0)


func _build_type_page(tabs: TabContainer) -> void:
	var scroll := ScrollContainer.new()
	scroll.name = GameText.t("肉鸽敌人")
	tabs.add_child(scroll)
	var page := VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 8)
	scroll.add_child(page)
	var hint := _label(page, GameText.t("每种敌人的数值，所有房间共用。重开房间后生效。移速 px/s，间隔与前摇单位为秒，攻击距离 px，散布角为度，溅色秒为 0 时不溅色。击退玩家为普通攻击命中时把玩家推开的距离（px，冲刺撞击的击退在「行为参数」页）；受击退倍率乘在玩家武器的击退距离和停顿时间上，0 为不受击退。"))
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size.x = 780.0
	hint.add_theme_color_override("font_color", Color("#b7cdd4"))
	var grid := _grid(page, TYPE_COLUMNS.size() + 1, 0)
	_label(grid, GameText.t("敌人"))
	for column: Array in TYPE_COLUMNS:
		_label(grid, column[1])
	for id: String in RogueRooms.TYPES:
		var stats: Dictionary = RogueRooms.TYPES[id]
		var title := "%s %s" % [id, GameText.t(stats["name"])]
		if stats.has("weapon"):
			title += GameText.f("（%s）", {"knife": GameText.t("小刀"), "sword": GameText.t("剑"), "pistol": GameText.t("手枪"), "automatic": GameText.t("自动枪"),
				"shotgun": GameText.t("散弹枪")}.get(stats["weapon"], stats["weapon"]))
		_label(grid, title)
		var inputs := {}
		for column: Array in TYPE_COLUMNS:
			var spin := _rogue_number(grid, "Rogue_%s_%s" % [id, column[0]], column[2], column[3], column[4])
			spin.custom_minimum_size.x = 66.0
			spin.get_line_edit().accessibility_name = "%s %s" % [GameText.t(stats["name"]), column[1]]
			inputs[column[0]] = spin
		_type_inputs[id] = inputs


func _build_room_page(tabs: TabContainer) -> void:
	var scroll := ScrollContainer.new()
	scroll.name = GameText.t("肉鸽房间")
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(scroll)
	var page := VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 10)
	scroll.add_child(page)
	var globals := _section(page, GameText.t("全局"), 2)
	for row: Array in GLOBAL_ROWS:
		_label(globals, row[1]).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var spin := _rogue_number(globals, "Rogue_global_%s" % row[0], row[2], row[3], row[4])
		spin.get_line_edit().accessibility_name = row[1]
		_global_inputs[row[0]] = spin
	var hint := _label(page, GameText.t("每个房间的规则，重开房间后生效。「剩几只刷下一波」为 0 表示清完再刷。进房颜料只在不继承状态时使用（新的一局、阵亡后回到存档点、关闭继承），超过颜料上限时按上限算。勾选「存档点」的房间在进入时存档，阵亡后回到最近的存档点，按默认状态重来。\n颜料循环：敌人死后，用克制色打它花掉的颜料按「克制返还」直接飞回来；彩色敌人另按它的生命和「敌人掉自己的颜色」掉它的颜色（掉落概率见「数值参数」页）；黑色敌人掉三色，主要补缺得多的颜色。清房奖励、进房保底只在教学房以外生效，掉落物进入吸附半径且用得上时会飞向玩家。"))
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size.x = 780.0
	hint.add_theme_color_override("font_color", Color("#b7cdd4"))
	var grid := _grid(page, ROOM_COLUMNS.size() + 1, 0)
	_label(grid, GameText.t("房间"))
	for column: Array in ROOM_COLUMNS:
		_label(grid, column[1])
	for room: Dictionary in RogueRooms.ROOMS:
		var id: String = room["id"]
		_label(grid, "%s %s · %s" % [id, GameText.t(room["group"]), GameText.t(room["name"])])
		var inputs := {}
		for column: Array in ROOM_COLUMNS:
			var key := "Rogue_room_%s_%s" % [id, column[0]]
			if column[0] == "checkpoint":
				var check := CheckBox.new()
				check.name = key
				check.text = GameText.t("存档")
				check.accessibility_name = "%s %s" % [id, column[1]]
				grid.add_child(check)
				_rogue_file.register(check)
				inputs[column[0]] = check
				continue
			var spin := _rogue_number(grid, key, column[2], column[3], column[4])
			spin.get_line_edit().accessibility_name = "%s %s" % [id, column[1]]
			inputs[column[0]] = spin
		_room_inputs[id] = inputs


func _rogue_number(parent: Control, id: String, low: float, high: float, step: float) -> SpinBox:
	var spin := SpinBox.new()
	spin.name = id
	spin.min_value = low
	spin.max_value = high
	spin.step = step
	spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spin.custom_minimum_size = Vector2(75, 30)
	spin.select_all_on_focus = true
	parent.add_child(spin)
	_rogue_file.register(spin)
	return spin


func _build_boss_page(tabs: TabContainer) -> void:
	var scroll := ScrollContainer.new()
	scroll.name = GameText.t("Boss 参数")
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(scroll)
	var page := VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 10)
	scroll.add_child(page)
	_label(page, GameText.t("Boss 参数在重开测试房后生效。"))
	var sections := HBoxContainer.new()
	sections.add_theme_constant_override("separation", 26)
	page.add_child(sections)
	for id: String in ShooterRogueBossTuning.NAMES:
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var container: BoxContainer = sections if id in ["triangle", "tide"] else page
		container.add_child(column)
		var grid := _section(column, ShooterRogueBossTuning.NAMES[id], 2)
		var inputs := {}
		for field: Array in ShooterRogueBossTuning.fields(id):
			_label(grid, field[1]).size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var spin := _rogue_number(grid, "Rogue_boss_%s_%s" % [id, field[0]], field[3], field[4], field[5])
			spin.get_line_edit().accessibility_name = field[1]
			inputs[field[0]] = spin
		_boss_inputs[id] = inputs


func open_rogue(settings: ShooterExperimentSettings, status: String) -> void:
	_load_rogue(RogueSettings.current())
	open(settings, status)


func _load_rogue(source: Dictionary) -> void:
	var types: Dictionary = source["types"]
	for id: String in _type_inputs:
		for field: String in _type_inputs[id]:
			(_type_inputs[id][field] as SpinBox).value = float(types[id][field])
	var rooms: Dictionary = source["rooms"]
	for id: String in _room_inputs:
		for field: String in _room_inputs[id]:
			var control: Control = _room_inputs[id][field]
			if control is CheckBox:
				(control as CheckBox).button_pressed = bool(rooms[id][field])
			else:
				(control as SpinBox).value = float(rooms[id][field])
	var globals: Dictionary = source["globals"]
	for key: String in _global_inputs:
		(_global_inputs[key] as SpinBox).value = float(globals[key])
	for id: String in _boss_inputs:
		for field: String in _boss_inputs[id]:
			(_boss_inputs[id][field] as SpinBox).value = float(source["bosses"][id][field])


## 把肉鸽参数写回 RogueSettings。
func read_rogue() -> Dictionary:
	var result := RogueSettings.defaults()
	for id: String in _type_inputs:
		for field: String in _type_inputs[id]:
			result["types"][id][field] = _read_number(_type_inputs[id][field])
	for id: String in _room_inputs:
		for field: String in _room_inputs[id]:
			var control: Control = _room_inputs[id][field]
			if control is CheckBox:
				result["rooms"][id][field] = (control as CheckBox).button_pressed
			else:
				result["rooms"][id][field] = _read_number(control as SpinBox)
	for key: String in _global_inputs:
		result["globals"][key] = _read_number(_global_inputs[key])
	for id: String in _boss_inputs:
		for field: String in _boss_inputs[id]:
			result["bosses"][id][field] = _read_number(_boss_inputs[id][field])
	return result


func _reset() -> void:
	super._reset()
	_load_rogue(RogueSettings.defaults())
	if FileAccess.file_exists(RogueSettings.DEFAULT_CONFIG):
		_load_rogue_file(RogueSettings.DEFAULT_CONFIG)
		show_message(GameText.t("已填入团队默认配置（godot/config/rogue_default.json），继续或重开时应用。"))
		return
	show_message(GameText.t("默认值已填入（含肉鸽参数），继续或重开时应用。"))


func _open_config_dialog(exporting: bool) -> void:
	super._open_config_dialog(exporting)
	_config_dialog.title = GameText.t("导出肉鸽测试配置") if exporting else GameText.t("导入配置（肉鸽测试或颜料实验）")
	if exporting:
		_config_dialog.current_file = "rogue-config.json"


func _config_file_selected(path: String) -> void:
	if _config_dialog.file_mode == FileDialog.FILE_MODE_SAVE_FILE:
		show_message(_save_rogue(path))
	else:
		show_message(_load_rogue_file(path))


func _save_rogue(path: String) -> String:
	var experiment_file := _config_file as RogueConfigFile
	var settings_values := experiment_file.collect(_read_number)
	var error := experiment_file.validate_all(settings_values)
	if not error.is_empty():
		return error
	var rogue_values := _rogue_file.collect(_read_number)
	error = _rogue_file.check_controls(rogue_values)
	if not error.is_empty():
		return error
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return GameText.f("无法写入文件（%s）。", error_string(FileAccess.get_open_error()))
	var data := {"format": ROGUE_FORMAT, "version": ROGUE_VERSION, "settings": settings_values, "rogue": rogue_values}
	if not file.store_string(JSON.stringify(data, "\t", true, true) + "\n"):
		return GameText.t("写入文件失败。")
	file.flush()
	return GameText.t("已导出肉鸽测试配置（含实验和肉鸽参数）。") if file.get_error() == OK else GameText.t("保存文件失败。")


func _load_rogue_file(path: String) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return GameText.f("无法读取文件（%s）。", error_string(FileAccess.get_open_error()))
	if file.get_length() > 512 * 1024:
		return GameText.t("文件超出配置文件大小限制。")
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK:
		return GameText.f("JSON 格式错误（第 %d 行）。", json.get_error_line())
	if not json.data is Dictionary:
		return GameText.t("文件不是本工程的配置。")
	var data: Dictionary = json.data
	var format: Variant = data.get("format")
	var with_rogue: bool = format == ROGUE_FORMAT
	if not with_rogue and format != "shooter-lab-experiment":
		return GameText.t("文件不是本工程的配置。")
	if data.get("version") != (ROGUE_VERSION if with_rogue else 1):
		return GameText.t("此配置文件版本不受支持。")
	var settings_values: Variant = data.get("settings")
	if not settings_values is Dictionary:
		return GameText.t("配置字段缺失或格式错误。")
	var experiment_file := _config_file as RogueConfigFile
	## 旧版本导出的文件缺少后来加的参数（如击退、存档点），缺的项保留菜单里的当前值。
	var missing := experiment_file.fill_missing(settings_values, _read_number)
	var error := experiment_file.validate_all(settings_values)
	if not error.is_empty():
		return error
	var rogue_values: Variant = data.get("rogue")
	if with_rogue:
		if not rogue_values is Dictionary:
			return GameText.t("肉鸽配置字段缺失或格式错误。")
		missing += _rogue_file.fill_missing(rogue_values, _read_number)
		error = _rogue_file.check_controls(rogue_values)
		if not error.is_empty():
			return error
	_loading_counts = true
	for pair in _count_inputs.values():
		for spin: SpinBox in pair:
			spin.max_value = ShooterArena.FIXED_SPAWN_POINTS.size()
	experiment_file.apply(settings_values)
	_loading_counts = false
	_update_batch_limits()
	batch_queued = false
	var note := "" if missing == 0 else GameText.f("文件里缺 %d 项新参数，已保留当前值。", missing)
	if with_rogue:
		_rogue_file.apply(rogue_values)
		return GameText.t("肉鸽测试配置已导入，选择「继续」或「重开」应用。") + note
	return GameText.t("颜料实验配置已导入，肉鸽参数保留，选择「继续」或「重开」应用。") + note
