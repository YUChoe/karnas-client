class_name DialogueToolRow
extends RefCounted

## 대사 줄과 선택지 줄의 입력 위젯을 만들고 읽는다.
##
## 화면 스크립트에서 뺀 것은 500행 상한 때문이기도 하고, 위젯을 만드는 일과 읽는
## 일이 같은 자리에 있어야 짝이 어긋나지 않기 때문이다.

const LOCALE_WIDTH := 40


static func fill_lines(box: VBoxContainer, lines: Array) -> void:
	_clear(box)
	for i: int in range(lines.size()):
		var line: Dictionary = lines[i]
		box.add_child(_line_row(i + 1, line))


static func fill_choices(box: VBoxContainer, choices: Array,
		branches: Array[String]) -> void:
	_clear(box)
	for i: int in range(choices.size()):
		var choice: Dictionary = choices[i]
		box.add_child(_choice_row(i + 1, choice, branches))


static func read_line(row: Node) -> Dictionary:
	return {
		"en": _text_of(row, "en"),
		"ko": _text_of(row, "ko"),
	}


static func read_choice(row: Node) -> Dictionary:
	var target := ""
	var bye := false
	var picker: Node = row.get_node_or_null("Target")
	if picker is OptionButton:
		var options: OptionButton = picker
		if options.selected >= 0:
			target = options.get_item_text(options.selected)
	var toggle: Node = row.get_node_or_null("Bye")
	if toggle is CheckBox:
		var check: CheckBox = toggle
		bye = check.button_pressed

	return {
		"en": _text_of(row, "en"),
		"ko": _text_of(row, "ko"),
		"target": "" if bye else target,
		"bye": bye,
	}


static func _line_row(number: int, line: Dictionary) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.add_child(_number(number))
	for locale: String in DialogueModel.LOCALES:
		row.add_child(_locale_edit(locale, line.get(locale, "")))
	return row


static func _choice_row(number: int, choice: Dictionary,
		branches: Array[String]) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.add_child(_number(number))
	for locale: String in DialogueModel.LOCALES:
		row.add_child(_locale_edit(locale, choice.get(locale, "")))

	var picker := OptionButton.new()
	picker.name = "Target"
	picker.custom_minimum_size = Vector2(140, 0)
	var target: String = choice.get("target", "")
	for i: int in range(branches.size()):
		picker.add_item(branches[i])
		if branches[i] == target:
			picker.select(i)
	row.add_child(picker)

	var bye := CheckBox.new()
	bye.name = "Bye"
	bye.text = "종료"
	bye.button_pressed = bool(choice.get("bye", false))
	row.add_child(bye)
	return row


static func _number(value: int) -> Label:
	var label := Label.new()
	label.text = "%d" % value
	label.custom_minimum_size = Vector2(24, 0)
	return label


static func _locale_edit(locale: String, value: String) -> LineEdit:
	var edit := LineEdit.new()
	edit.name = locale
	edit.text = value
	edit.placeholder_text = locale
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit.custom_minimum_size = Vector2(LOCALE_WIDTH * 4, 0)
	return edit


static func _text_of(row: Node, locale: String) -> String:
	var node: Node = row.get_node_or_null(locale)
	if node is LineEdit:
		var edit: LineEdit = node
		return edit.text
	return ""


static func _clear(box: VBoxContainer) -> void:
	for child: Node in box.get_children():
		box.remove_child(child)
		child.queue_free()
