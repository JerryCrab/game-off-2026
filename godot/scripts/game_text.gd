class_name GameText
extends RefCounted
## 游戏文本查表（v0.6.47）：代码里仍写中文原文，显示时按 config/game_text.json 换成英文。
## 表从「COLORFORT 游戏文本中英对照」表格导出：每条中文对应 en（显示的英文）和 show（不勾选时显示为空）。
## 表里查不到的中文原样返回，所以漏掉的文本会以中文出现，方便发现。
## 改英文或开关显示只改 json，不用动代码。

const TABLE_PATH := "res://config/game_text.json"
const PREFERENCES := "user://colorfort-language.cfg"
const LANGUAGES := ["en", "zh"]
const PLACEHOLDER := "%[-+0-9.*]*[sdfxXoc]"

static var _language := "en"
static var _preferences_loaded := false
static var _table: Dictionary = {}
static var _loaded := false
static var _placeholder: RegEx


static func language() -> String:
	if not _preferences_loaded:
		_preferences_loaded = true
		var config := ConfigFile.new()
		if config.load(PREFERENCES) == OK:
			var stored := str(config.get_value("interface", "language", "en"))
			if stored in LANGUAGES:
				_language = stored
	return _language


static func set_language(code: String) -> void:
	if code not in LANGUAGES or code == language():
		return
	_language = code
	if DisplayServer.get_name() != "headless":
		var config := ConfigFile.new()
		config.set_value("interface", "language", _language)
		config.save(PREFERENCES)


static func language_picker(parent: Control, changed: Callable) -> OptionButton:
	var picker := OptionButton.new()
	picker.name = "Language"
	picker.accessibility_name = t("语言")
	picker.add_item("English")
	picker.add_item("简体中文")
	picker.select(LANGUAGES.find(language()))
	picker.item_selected.connect(func(index: int) -> void: changed.call(LANGUAGES[index]))
	parent.add_child(picker)
	return picker


static func bind_text(control: Control, source: String) -> void:
	control.set_meta(&"text_source", source)
	control.set("text", t(source))


static func refresh_texts(root: Node) -> void:
	if root.has_meta(&"text_source"):
		root.set("text", t(root.get_meta(&"text_source")))
	for child in root.get_children():
		refresh_texts(child)


## 中文原文 → 当前语言的文本。不显示的条目返回空字符串。
static func t(zh: String) -> String:
	if language() != "en":
		return zh
	_ensure_loaded()
	var entry: Variant = _table.get(zh)
	if entry == null:
		return zh
	if not bool(entry.get("show", true)):
		return ""
	return str(entry.get("en", zh))


## 带格式参数的文本：等于 t(zh) % args，但英文里删掉的占位符不会报错（多出来的参数按顺序丢掉），
## 不显示的条目直接返回空字符串。
static func f(zh: String, args: Variant) -> String:
	var text := t(zh)
	if text.is_empty():
		return ""
	var values: Array = args if args is Array else [args]
	var count := _placeholder_count(text)
	if count == 0:
		return text.replace("%%", "%")
	if values.size() > count:
		values = values.slice(0, count)
	return text % values


static func _placeholder_count(text: String) -> int:
	if _placeholder == null:
		_placeholder = RegEx.create_from_string(PLACEHOLDER)
	return _placeholder.search_all(text.replace("%%", "")).size()


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	if not FileAccess.file_exists(TABLE_PATH):
		push_warning("GameText: %s not found, showing original text" % TABLE_PATH)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(TABLE_PATH))
	if parsed is Dictionary:
		_table = parsed
	else:
		push_warning("GameText: %s is not a JSON object" % TABLE_PATH)


## 把一棵节点树里 Label / Button 等控件上直接写在场景文件里的文字换掉（.tscn 里的文字用这个）。
static func translate_tree(root: Node) -> void:
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is Label or node is Button or node is RichTextLabel or node is LineEdit:
			var current: String = node.get("text")
			if not current.is_empty():
				bind_text(node as Control, current)
		if node is SpinBox:
			(node as SpinBox).suffix = t((node as SpinBox).suffix)
			(node as SpinBox).prefix = t((node as SpinBox).prefix)
		if node is Control and not (node as Control).tooltip_text.is_empty():
			(node as Control).tooltip_text = t((node as Control).tooltip_text)
		if node is Window and not (node as Window).title.is_empty():
			(node as Window).title = t((node as Window).title)
		for child in node.get_children():
			stack.append(child)
