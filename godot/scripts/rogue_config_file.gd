extends "res://scripts/experiment_config_file.gd"
## 在实验配置文件的控件登记上，加上整体校验和只校验控件取值两个功能，供肉鸽设置菜单组合导出。


func validate_all(values: Dictionary) -> String:
	return _validate(values)


func check_controls(values: Dictionary) -> String:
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
	return ""
