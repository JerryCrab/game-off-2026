extends RefCounted

const FORMAT := "shooter-lab-experiment"
const VERSION := 1
const MAX_FILE_BYTES := 128 * 1024

var _controls: Dictionary[String, Control]
var _number_limits: Dictionary[String, Vector2]
var _presets: Dictionary[String, ButtonGroup]


func register(control: Control) -> void:
	var key := String(control.name)
	_controls[key] = control
	if control is SpinBox:
		_number_limits[key] = Vector2(control.min_value, control.max_value)


func register_preset(key: String, group: ButtonGroup) -> void:
	_presets[key] = group


## 读出所有登记控件的当前值。
func collect(read_number: Callable) -> Dictionary:
	var values := {}
	for key in _controls:
		var control := _controls[key]
		if control is SpinBox:
			values[key] = read_number.call(control)
		elif control is OptionButton:
			values[key] = control.get_selected_id()
		else:
			values[key] = (control as CheckBox).button_pressed
	for key in _presets:
		values[key] = _presets[key].get_pressed_button().get_meta("preset")
	return values


## 旧配置文件缺少后来新增的参数时，用控件当前值补上，返回补了几项。
func fill_missing(values: Dictionary, read_number: Callable) -> int:
	var current := collect(read_number)
	var count := 0
	for key in current:
		if not values.has(key):
			values[key] = current[key]
			count += 1
	return count


func save(path: String, read_number: Callable) -> String:
	var values := {}
	for key in _controls:
		var control := _controls[key]
		if control is SpinBox:
			values[key] = read_number.call(control)
		elif control is OptionButton:
			values[key] = control.get_selected_id()
		else:
			values[key] = (control as CheckBox).button_pressed
	for key in _presets:
		values[key] = _presets[key].get_pressed_button().get_meta("preset")
	var error := _validate(values)
	if not error.is_empty():
		return error
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return GameText.f("无法写入文件（%s）。", error_string(FileAccess.get_open_error()))
	var data := {"format": FORMAT, "version": VERSION, "settings": values}
	if not file.store_string(JSON.stringify(data, "\t", true, true) + "\n"):
		return GameText.t("写入文件失败。")
	file.flush()
	return "" if file.get_error() == OK else GameText.t("保存文件失败。")


func load_values(path: String, read_number := Callable()) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"error": GameText.f("无法读取文件（%s）。", error_string(FileAccess.get_open_error()))}
	if file.get_length() > MAX_FILE_BYTES:
		return {"error": GameText.t("文件超出配置文件大小限制。")}
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK:
		return {"error": GameText.f("JSON 格式错误（第 %d 行）。", json.get_error_line())}
	if not json.data is Dictionary or json.data.get("format") != FORMAT:
		return {"error": GameText.t("文件不是本实验场景的配置。")}
	if json.data.get("version") != VERSION:
		return {"error": GameText.t("此配置文件版本不受支持。")}
	var values: Variant = json.data.get("settings")
	if not values is Dictionary:
		return {"error": GameText.t("配置字段缺失或格式错误。")}
	var missing := 0
	if read_number.is_valid():
		missing = fill_missing(values, read_number)
	var error := _validate(values)
	return {"values": values, "missing": missing} if error.is_empty() else {"error": error}


func apply(values: Dictionary) -> void:
	# Registration order puts pigment limits and skill minimum distances before their dependent inputs.
	for key in _controls:
		var control := _controls[key]
		if control is SpinBox:
			control.value = float(values[key])
		elif control is OptionButton:
			control.select(control.get_item_index(int(values[key])))
		else:
			(control as CheckBox).button_pressed = values[key]
	for key in _presets:
		_preset_button(_presets[key], int(values[key])).button_pressed = true


func _validate(values: Dictionary) -> String:
	for key in _controls:
		var control := _controls[key]
		var value: Variant = values.get(key)
		var valid: bool
		if control is SpinBox:
			valid = _valid_number(value, _number_limits[key], control.step)
		elif control is OptionButton:
			valid = _valid_id(value) and control.get_item_index(int(value)) >= 0
		else:
			valid = value is bool
		if not valid:
			return GameText.f("配置项 %s 缺失或取值无效。", key)
	for key in _presets:
		var value: Variant = values.get(key)
		if not _valid_id(value) or _preset_button(_presets[key], int(value)) == null:
			return GameText.f("配置项 %s 缺失或预设不适用。", key)
	var batch_size := 0
	for hue in ShooterExperimentSettings.BATCH_HUES:
		batch_size += int(values["MeleeCount%d" % hue]) + int(values["RangedCount%d" % hue])
	if batch_size > ShooterArena.FIXED_SPAWN_POINTS.size():
		return GameText.t("固定批次敌人总数超出上限。")
	for hue in ShooterColor.PIGMENTS:
		if values["InitialPigment%d" % hue] > values["PigmentLimit%d" % hue]:
			return GameText.t("初始颜料超出对应颜色的上限。")
	for skill in ["Dash", "Recolor"]:
		if values[skill + "MinDistance"] > values[skill + "MaxDistance"]:
			return GameText.t("技能最近触发距离超过最远触发距离。")
	return ""


func _valid_number(value: Variant, limits: Vector2, step: float) -> bool:
	if not (value is int or value is float) or not is_finite(float(value)):
		return false
	var tolerance := step * 0.00001
	return (value >= limits.x - tolerance and value <= limits.y + tolerance
		and absf(float(value) - snappedf(float(value), step)) <= tolerance)


func _valid_id(value: Variant) -> bool:
	return (value is int or value is float) and float(value) >= 0.0 and float(value) <= 1000.0 and value == floorf(float(value))


func _preset_button(group: ButtonGroup, preset: int) -> BaseButton:
	for button in group.get_buttons():
		if button.get_meta("preset") == preset:
			return button
	return null
