class_name LookRows
extends VBoxContainer

## 외형 화면의 줄 묶음(목업 1·2). 키마다 한 줄이다.
##
## - `body`: 체형 단추 둘. `trait_hints` 면 단추 아래에 체형이 주는 것("성벽 — 지구력 · 힘 +1")과
##   툴팁을 단다(item 178, 서버가 기준 체형을 보낼 때만)
## - 모양 부위: ◂ 이름 n / 전체 ▸
## - 색 자리: 이름과 n / 전체, 아래에 견본 전부. 고른 견본은 금색 테두리
##
## `show_changes` 면 바뀐 줄 끝에 "바뀜 (전: …)" 을 단다(바꾸기 화면). 단추 이름(`LookNext_<키>`,
## `LookSwatch_<id>` 등)은 캡처 도구의 `press` 단계가 쓴다.

signal value_changed(key: String, id: String)
signal stepped(key: String, delta: int)

const LABEL_WIDTH := 92
const VALUE_WIDTH := 190
const MARK := Color("e2b04a")
const SELECTED := Color("e8c45c")
const SWATCH_BORDER := Color(0, 0, 0, 0.6)

## 체형 단추 아래 줄과 툴팁을 보일까. `setup` 전에 정한다
var trait_hints := false
var _translator: TranslatorService = null
var _show_changes := false
var _swatch := 22
## 키 → {"value": Label, "mark": Label, "buttons": {id: Button}, "count": Label}
var _rows: Dictionary = {}


func setup(keys: Array[String], translator: TranslatorService, show_changes: bool, swatch: int = 22) -> void:
	_translator = translator
	_show_changes = show_changes
	_swatch = swatch
	add_theme_constant_override("separation", 6)
	# 이름을 다시 쓰므로 바로 떼어 낸다
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	_rows.clear()
	for key: String in keys:
		if key == "body":
			_add_body_row()
		elif Looks.is_colour_key(key):
			_add_colour_row(key)
		else:
			_add_shape_row(key)


func refresh(edit: LookEdit) -> void:
	for key: String in _rows:
		var row: Dictionary = _rows[key]
		var id := Protocol.as_string(edit.draft.get(key))
		var value: Label = row.get("value")
		var count: Label = row.get("count")
		var total := Looks.values(key).size()
		var counted := _translator.t("ui.look.count", {"n": Looks.ordinal(key, id), "total": total})
		if value != null:
			value.text = _translator.t("look.value." + id)
		if count != null:
			count.text = counted
		var buttons: Dictionary = row.get("buttons", {})
		for option: Variant in buttons:
			var button: Button = buttons[option]
			if button.toggle_mode:
				button.set_pressed_no_signal(option == id)
			else:
				_style_swatch(button, Looks.colour_of(key, Protocol.as_string(option)), option == id)
		var mark: Label = row.get("mark")
		if mark != null:
			mark.visible = _show_changes and edit.is_changed(key)
			mark.text = _translator.t("ui.look.changed_mark",
				{"before": _translator.t("look.value." + Protocol.as_string(edit.original.get(key)))})


func _key_label(key: String) -> Label:
	var label := Label.new()
	label.text = _translator.t("ui.look.key." + key)
	label.custom_minimum_size.x = LABEL_WIDTH
	return label


func _mark_label() -> Label:
	var mark := Label.new()
	mark.add_theme_color_override("font_color", MARK)
	mark.visible = false
	return mark


func _add_body_row() -> void:
	var row := HBoxContainer.new()
	var title := _key_label("body")
	row.add_child(title)
	if trait_hints:
		row.add_theme_constant_override("separation", 14)
	var buttons: Dictionary = {}
	for id: String in Looks.values("body"):
		var button := Button.new()
		button.name = "LookBody_" + id
		button.toggle_mode = true
		button.text = _translator.t("look.value." + id)
		button.custom_minimum_size.x = VALUE_WIDTH * 0.5
		button.pressed.connect(func() -> void: value_changed.emit("body", id))
		buttons[id] = button
		if not trait_hints:
			row.add_child(button)
			continue
		button.tooltip_text = _translator.t(BodyTraits.TIP_KEY % id)
		var column := VBoxContainer.new()
		column.add_child(button)
		var caption := Label.new()
		caption.name = "LookBodyCaption_" + id
		caption.text = _translator.render(BodyTraits.caption(id))
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.modulate = Color(1, 1, 1, 0.7)
		caption.add_theme_font_size_override("font_size", 13)
		column.add_child(caption)
		row.add_child(column)
	var mark := _mark_label()
	row.add_child(mark)
	add_child(row)
	_rows["body"] = {"buttons": buttons, "mark": mark}
	if trait_hints and not buttons.is_empty():
		# 단추 아래 줄이 줄을 높인다. 이름과 바뀜 표시는 가운데가 아니라 단추 높이에 맞춘다
		var first: Button = buttons.values()[0]
		for label: Label in [title, mark]:
			label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		first.resized.connect(func() -> void:
			title.custom_minimum_size.y = first.size.y
			mark.custom_minimum_size.y = first.size.y)


func _add_shape_row(key: String) -> void:
	var row := HBoxContainer.new()
	row.add_child(_key_label(key))
	var back := Button.new()
	back.name = "LookPrev_" + key
	back.text = "◂"
	back.pressed.connect(func() -> void: stepped.emit(key, -1))
	row.add_child(back)
	var value := Label.new()
	value.custom_minimum_size.x = VALUE_WIDTH
	value.clip_text = true
	row.add_child(value)
	var count := Label.new()
	count.custom_minimum_size.x = 56
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	count.modulate = Color(1, 1, 1, 0.7)
	row.add_child(count)
	var forward := Button.new()
	forward.name = "LookNext_" + key
	forward.text = "▸"
	forward.pressed.connect(func() -> void: stepped.emit(key, 1))
	row.add_child(forward)
	var mark := _mark_label()
	row.add_child(mark)
	add_child(row)
	_rows[key] = {"value": value, "count": count, "mark": mark}


func _add_colour_row(key: String) -> void:
	var head := HBoxContainer.new()
	var title := _key_label(key)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var mark := _mark_label()
	head.add_child(mark)
	var count := Label.new()
	count.modulate = Color(1, 1, 1, 0.7)
	head.add_child(count)
	add_child(head)
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 4)
	flow.add_theme_constant_override("v_separation", 4)
	var buttons: Dictionary = {}
	for id: String in Looks.values(key):
		var button := Button.new()
		button.name = "LookSwatch_" + id
		button.custom_minimum_size = Vector2(_swatch, _swatch)
		button.focus_mode = Control.FOCUS_NONE
		button.set_meta("pad_focus_only", true)  # 패드로는 색 칸에도 간다(4단계)
		button.tooltip_text = _translator.t("look.value." + id)
		button.pressed.connect(func() -> void: value_changed.emit(key, id))
		buttons[id] = button
		flow.add_child(button)
	add_child(flow)
	_rows[key] = {"count": count, "mark": mark, "buttons": buttons}


func _style_swatch(button: Button, colour: Color, selected: bool) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = colour
	style.border_color = SELECTED if selected else SWATCH_BORDER
	style.set_border_width_all(3 if selected else 1)
	style.set_corner_radius_all(3)
	for state: String in ["normal", "hover", "pressed", "focus"]:
		button.add_theme_stylebox_override(state, style)
