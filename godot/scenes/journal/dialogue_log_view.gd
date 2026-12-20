class_name DialogueLogView
extends VBoxContainer

## 기록 모달의 대화 탭(journal spec R9, design 7.4). 위에 화자 거르기, 아래에 대화 묶음
## (N일째·화자, 펼치면 NPC/나 줄), 처음 들은 외침, [더 보기].
##
## 받은 값(`DialogueLogModel`)을 지금 언어로 그리므로 언어를 바꾸면 다시 그린다. 요청은 직접
## 보내지 않고 `request_made` 로 알린다.

signal request_made(params: Dictionary)

const TITLE_COLOR := Color(0.83, 0.66, 0.29)
const MUTED_COLOR := Color(0.62, 0.6, 0.56)
const ME_COLOR := Color(0.62, 0.78, 0.92)

var _model: DialogueLogModel = null
var _translator: TranslatorService = null
var _filter_label: Label = null
var _filter: OptionButton = null
var _list: VBoxContainer = null


func _init() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 8)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_filter_label = Label.new()
	row.add_child(_filter_label)
	_filter = OptionButton.new()
	_filter.item_selected.connect(_on_filter_selected)
	row.add_child(_filter)
	add_child(row)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	scroll.add_child(_list)
	add_child(scroll)


func bind(model: DialogueLogModel, translator: TranslatorService) -> void:
	_model = model
	_translator = translator


## 탭을 열 때. 이전 요청 상태를 버리고 첫 쪽을 새로 받는다.
func open() -> void:
	if _model == null:
		return
	_model.loading = false
	_request(_model.first_page_params())


func refresh() -> void:
	if _model == null or _translator == null:
		return
	_filter_label.text = _translator.t("ui.journal.speaker_label")
	_refresh_filter()
	for child: Node in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	for record: Dictionary in _model.records:
		_list.add_child(_build_record(record))
	if _model.filter.is_empty() and not _model.shouts.is_empty():
		_list.add_child(_build_shouts())
	if _model.received and _model.records.is_empty() and _model.shouts.is_empty():
		_list.add_child(_label(_translator.t("ui.journal.empty.dialogue"), MUTED_COLOR))
	if _model.more:
		var more := Button.new()
		more.text = _translator.t("ui.journal.more")
		more.disabled = not _model.can_load_more()
		more.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		more.pressed.connect(_on_more_pressed)
		_list.add_child(more)


func _refresh_filter() -> void:
	_filter.clear()
	_filter.add_item(_translator.t("ui.journal.speaker_all"))
	_filter.set_item_metadata(0, "")
	var selected := 0
	for speaker: Dictionary in _model.speakers:
		var key := Protocol.as_string(speaker.get("npc_key"))
		_filter.add_item(_translator.pick(speaker.get("name")))
		_filter.set_item_metadata(_filter.item_count - 1, key)
		if key == _model.filter:
			selected = _filter.item_count - 1
	_filter.select(selected)
	_filter.disabled = _model.loading


func _build_record(record: Dictionary) -> Control:
	var id := Protocol.as_int(record.get("id"))
	var speaker: Variant = Protocol.as_dict(record.get("speaker")).get("name")
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	var open := _model.is_expanded(id)
	var head := Button.new()
	head.flat = true
	head.alignment = HORIZONTAL_ALIGNMENT_LEFT
	head.text = "%s %s" % ["▾" if open else "▸", _record_title(record, speaker)]
	head.name = "RecordHead_%d" % id
	head.add_theme_color_override("font_color", TITLE_COLOR)
	head.pressed.connect(_on_record_pressed.bind(id))
	box.add_child(head)
	if open:
		var lines := VBoxContainer.new()
		lines.add_theme_constant_override("separation", 2)
		var margin := MarginContainer.new()
		margin.add_theme_constant_override("margin_left", 20)
		margin.add_child(lines)
		for value: Variant in Protocol.as_array(record.get("lines")):
			var line := Protocol.as_dict(value)
			var color: Variant = ME_COLOR if DialogueLogModel.is_mine(line) else null
			lines.add_child(_label(
				DialogueLogModel.line_text(line, speaker, _translator), color))
		box.add_child(margin)
	return box


func _record_title(record: Dictionary, speaker: Variant) -> String:
	var day := Protocol.as_int(record.get("game_day"), -1)
	var speaker_name := _translator.pick(speaker)
	if day < 0:
		return speaker_name
	return "%s · %s" % [speaker_name, _translator.t("ui.journal.day", {"n": day})]


func _build_shouts() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.add_child(_label(_translator.t("ui.journal.shouts"), TITLE_COLOR))
	for shout: Dictionary in _model.shouts:
		var margin := MarginContainer.new()
		margin.add_theme_constant_override("margin_left", 20)
		var text := DialogueLogModel.shout_text(shout, _translator)
		var day := Protocol.as_int(shout.get("game_day"), -1)
		if day >= 0:
			text += "  (%s)" % _translator.t("ui.journal.day", {"n": day})
		margin.add_child(_label(text))
		box.add_child(margin)
	return box


func _on_filter_selected(index: int) -> void:
	_model.filter = Protocol.as_string(_filter.get_item_metadata(index))
	_request(_model.first_page_params())


func _on_more_pressed() -> void:
	if _model.can_load_more():
		_request(_model.next_page_params())


func _on_record_pressed(id: int) -> void:
	_model.toggle(id)
	refresh()


func _request(params: Dictionary) -> void:
	_model.loading = true
	refresh()
	request_made.emit(params)


func _label(text: String, color: Variant = null) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if color is Color:
		label.add_theme_color_override("font_color", color)
	return label
