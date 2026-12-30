extends Window

## 조작 창. 게임 화면 창과 따로 뜨므로 그림에 찍히지 않는다. 누른 것을 `command` 로 알리고, 보일 것은
## `refresh` 로 받는다. 개인 도구라 글은 한국어로만 적는다.

const ADD_LIST := preload("res://scenes/photo/photo_add_list.gd")
const FIGURE := preload("res://scenes/photo/photo_figure.gd")
const HIDE_LABELS := {"hud": "위쪽 막대", "map": "미니맵", "list": "목록", "log": "기록 창", "names": "이름표", "buttons": "아래쪽 단추"}
const CROP_LABELS := {"iso": "방", "dialogue": "대화", "combat": "전투", "inventory": "소지품"}
const TIMES := {"": "기록한 대로", "day": "낮", "night": "밤"}
const LOCALES := {"en": "영어", "ko": "한국어"}
const LOGS := {"all": "전체", "chat": "대화", "party": "파티"}
const AS_RECORDED := "기록한 그대로"

signal command(name: String, value: Variant)

var _scene := OptionButton.new()
var _layout := OptionButton.new()
var _layout_name := LineEdit.new()
var _undo: Button = null
var _redo: Button = null
var _remove_layout: Button = null
var _time := OptionButton.new()
var _locale := OptionButton.new()
var _log := OptionButton.new()
var _hides: Dictionary[String, CheckBox] = {}
var _items := ItemList.new()
var _figure := FIGURE.new()
var _add := ADD_LIST.new()
var _message := Label.new()
var _body: VBoxContainer = null


func _init() -> void:
	visible = false
	force_native = true
	title = "포토 모드"


## scenes: 이름 → 제목, catalog: 넣을 수 있는 것, crops: 자르는 영역 이름들
func build(scenes: Dictionary, catalog: Dictionary, crops: Array) -> void:
	var back := PanelContainer.new()
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	back.add_child(margin)
	_body = VBoxContainer.new()
	margin.add_child(_body)

	_fill(_scene, scenes)
	_scene.item_selected.connect(func(i: int) -> void: command.emit("scene", _scene.get_item_metadata(i)))
	_row("장면", [_wide(_scene), _button("장면 다시 열기", "reload")])
	_layout.item_selected.connect(func(i: int) -> void: command.emit("layout", _layout.get_item_metadata(i)))
	_remove_layout = _button("배치 지우기", "remove_layout")
	_row("배치", [_wide(_layout), _remove_layout])
	_layout_name.placeholder_text = "배치 이름"
	_layout_name.text_submitted.connect(func(_text: String) -> void: _emit_save())
	var save := Button.new()
	save.text = "배치 저장"
	save.pressed.connect(_emit_save)
	_undo = _button("되돌리기", "undo")
	_redo = _button("다시 하기", "redo")
	_row("", [_wide(_layout_name), save, _undo, _redo])
	_body.add_child(HSeparator.new())

	_fill(_time, TIMES)
	_time.item_selected.connect(func(i: int) -> void: command.emit("time", _time.get_item_metadata(i)))
	_fill(_locale, LOCALES)
	_locale.item_selected.connect(func(i: int) -> void: command.emit("locale", _locale.get_item_metadata(i)))
	_fill(_log, LOGS)
	_log.item_selected.connect(func(i: int) -> void: command.emit("log", _log.get_item_metadata(i)))
	_row("시간", [_wide(_time), _label("언어"), _wide(_locale), _label("기록 탭"), _wide(_log)])
	var hides: Array[Control] = []
	for part: String in HIDE_LABELS:
		var box := _check(Protocol.as_string(HIDE_LABELS[part]), func(on: bool) -> void: command.emit("hide", [part, on]))
		_hides[part] = box
		hides.append(box)
	_row("숨기기", hides)
	var boxes: Array[Control] = []
	for crop: String in crops:
		boxes.append(_check(Protocol.as_string(CROP_LABELS.get(crop), crop),
			func(on: bool) -> void: command.emit("crop", [crop, on])))
	boxes.append(_check("게임 화면 직접 누르기", func(on: bool) -> void: command.emit("pass_through", on)))
	_row("자르는 영역", boxes)
	_body.add_child(HSeparator.new())

	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_child(columns)
	var left := _column(columns, "이 방에 있는 것")
	_items.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_items.item_selected.connect(func(i: int) -> void: command.emit("select", _items.get_item_metadata(i)))
	_items.custom_minimum_size.y = 90
	left.add_child(_items)
	_figure.command.connect(command.emit)
	left.add_child(_figure)
	_figure.build(catalog)
	var right := _column(columns, "넣을 것 고르기")
	_add.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_add.chosen.connect(func(entry: Dictionary) -> void: command.emit("add", entry))
	right.add_child(_add)
	_add.build(catalog)

	_body.add_child(HSeparator.new())
	var shoot := _button("한국어·영어 그림 저장 (F12)", "shoot")
	_row("", [_wide(shoot), _button("그림 폴더 열기", "open_shots")])
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.custom_minimum_size.y = 44
	_body.add_child(_message)


## state: {scene, layout_name, layouts, layout, locale, dirty, can_undo, can_redo, selection, entity, facing, items}
func refresh(state: Dictionary) -> void:
	_select(_scene, state["scene"])
	var layouts := {"": AS_RECORDED}
	for name: String in state["layouts"]:
		layouts[name] = name
	_fill(_layout, layouts)
	var current := Protocol.as_string(state["layout_name"])
	_select(_layout, current)
	if not _layout_name.has_focus():
		_layout_name.text = current
	_remove_layout.disabled = current.is_empty()
	_undo.disabled = not Protocol.as_bool(state["can_undo"])
	_redo.disabled = not Protocol.as_bool(state["can_redo"])
	title = "포토 모드" + (" (저장 안 한 배치)" if Protocol.as_bool(state["dirty"]) else "")

	var layout := Protocol.as_dict(state["layout"])
	_select(_time, layout["time"])
	_select(_locale, state["locale"])
	_select(_log, Protocol.as_string(Protocol.as_dict(layout["view"]).get("log"), "all"))
	for part: String in _hides:
		_hides[part].set_pressed_no_signal(Protocol.as_array(layout["hide"]).has(part))

	_items.clear()
	for value: Variant in Protocol.as_array(state["items"]):
		var item := Protocol.as_dict(value)
		var index := _items.add_item(Protocol.as_string(item["label"]))
		_items.set_item_metadata(index, item["target"])
		if item["target"] == state["selection"]:
			_items.select(index)
			_items.ensure_current_is_visible.call_deferred()
	_figure.refresh(Protocol.as_dict(state["entity"]), Protocol.as_dict(state["selection"]), Protocol.as_int(state["facing"]),
		Protocol.as_string(Protocol.as_dict(layout["view"]).get("select")))


func say(text: String) -> void:
	_message.text = text


## 글을 쓰는 중인가. 그때는 지우기 같은 키를 배치에 쓰지 않는다
func is_typing() -> bool:
	return gui_get_focus_owner() is LineEdit


func _emit_save() -> void:
	command.emit("save", _layout_name.text.strip_edges())


func _button(text: String, name: String) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(func() -> void: command.emit(name, null))
	return button


func _check(text: String, on_toggled: Callable) -> CheckBox:
	var box := CheckBox.new()
	box.text = text
	box.toggled.connect(on_toggled)
	return box


func _label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	return label


func _wide(control: Control) -> Control:
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return control


func _row(label: String, controls: Array[Control]) -> void:
	var row := HBoxContainer.new()
	if not label.is_empty():
		row.add_child(_label(label))
	for control: Control in controls:
		row.add_child(control)
	_body.add_child(row)


func _column(parent: Control, heading: String) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(column)
	column.add_child(_label(heading))
	return column


## entries: 값 → 보이는 글
static func _fill(options: OptionButton, entries: Dictionary) -> void:
	options.clear()
	for value: Variant in entries:
		options.add_item(Protocol.as_string(entries[value]))
		options.set_item_metadata(options.item_count - 1, value)
	options.fit_to_longest_item = false
	options.clip_text = true


static func _select(options: OptionButton, value: Variant) -> void:
	for i: int in options.item_count:
		if options.get_item_metadata(i) == value:
			options.select(i)
