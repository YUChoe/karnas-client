class_name CombatCommands
extends VBoxContainer

## 아래 창 가운데의 명령 창(spec.client.combat-ui.design 4장).
##
## 내 차례면 명령 목록(공격 1, 아이템 4, 도주 3, 턴 넘기기 9), 아이템을 고르는 중이면 아이템
## 하위 메뉴, 남의 차례면 누구 차례인지 보인다. 항목 클릭은 신호로만 알린다.

signal command_pressed(index: int)
signal item_pressed(index: int)

const ROW_HEIGHT := 30.0
## 패드를 쓸 때 키 글자 자리에 보이는 버튼(게임패드 design 2.4). 도주와 차례 끝내기는 한 번 누름이 아니다
const PAD_KEYS := {
	CombatKeys.ATTACK: "X", CombatKeys.USE_ITEM: "Y", CombatKeys.FLEE: "LT+B", CombatKeys.END_TURN: "Menu",
}
const CURSOR_COLOUR := Color("f2c14e")
const HINT_COLOUR := Color("8f8068")

var _title: Label = null
var _list: VBoxContainer = null
var _hint: Label = null
## 패드를 쓰고 있다. 키 글자와 안내 줄을 패드 표기로 그린다(`CombatPad` 가 바꾼다)
var pad := false


func _ready() -> void:
	add_theme_constant_override("separation", 4)
	_title = Label.new()
	_title.add_theme_color_override("font_color", HINT_COLOUR)
	add_child(_title)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 2)
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_list)
	_hint = Label.new()
	_hint.add_theme_color_override("font_color", HINT_COLOUR)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_hint)
	# 제목, 명령 넷, 안내 한 줄이 늘 들어가는 높이. 남의 차례에 목록이 비어도 아래 창 높이가 그대로다
	var line := ceilf(get_theme_default_font().get_height(TextSize.base()))
	custom_minimum_size.y = CombatKeys.ORDER.size() * (TextSize.row(ROW_HEIGHT) + 2.0) + line * 2.0 + 8.0


## 상태 기계의 단계에 맞춰 그린다. `groups` 는 `Items.group` 결과, `turn_name` 은 지금 차례 이름이다.
func render(flow: CombatFlow, groups: Array[Dictionary], translator: TranslatorService, turn_name: String) -> void:
	var title := translator.t("ui.combat.commands")
	match flow.stage:
		CombatFlow.Stage.WAIT:
			# 전투가 끝나 차례가 없으면 비워 둔다
			if turn_name.is_empty():
				show_waiting(title, "", "")
			else:
				show_waiting(title, translator.t("ui.combat.turn_of", {"name": turn_name}), translator.t("ui.combat.hint.wait"))
			return
		CombatFlow.Stage.ITEMS:
			show_items(translator.t("ui.combat.items"), _item_rows(groups, translator), flow.item_index,
				_pad_text(translator.t("ui.combat.pad_hint.item" if pad else "ui.combat.hint.item"), pad))
			return
		CombatFlow.Stage.TARGET:
			if flow.verb == CombatKeys.USE_ITEM:
				show_items(translator.t("ui.combat.items"), _item_rows(groups, translator), flow.item_index,
					_pad_text(translator.t("ui.combat.pad_hint.target" if pad else "ui.combat.hint.target"), pad))
				return
	var rows: Array[Dictionary] = []
	for verb: String in CombatKeys.ORDER:
		rows.append({"text": translator.t("ui.combat.%s" % verb),
			"key": PadGlyphs.text(str(PAD_KEYS[verb])) if pad else str(CombatKeys.key_of(verb)),
			"disabled": verb == CombatKeys.USE_ITEM and not flow.has_items()})
	var locked := flow.stage == CombatFlow.Stage.LOCKED
	var hint_key := "ui.combat.hint.target" if flow.stage == CombatFlow.Stage.TARGET else "ui.combat.hint.command"
	if pad:
		hint_key = hint_key.replace(".hint.", ".pad_hint.")
	show_commands(title, rows, -1 if locked else flow.command_index, "" if locked else _pad_text(translator.t(hint_key), pad))


## 패드 안내 문구의 버튼 이름을 고른 그림 종류에 맞춘다.
static func _pad_text(text: String, pad: bool) -> String:
	return PadGlyphs.text(text) if pad else text


func _item_rows(groups: Array[Dictionary], translator: TranslatorService) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for group: Dictionary in groups:
		var item: Dictionary = Protocol.as_dict(group.get("item"))
		rows.append({"text": ItemQuality.display_name(item, translator),
			"count": translator.t("ui.combat.count", {"count": Protocol.as_int(group.get("count"), 1)})})
	return rows


## 명령 목록. `rows` 의 항목은 {"text", "key", "disabled"}. `cursor` 가 -1 이면 커서가 없다(잠금).
func show_commands(title: String, rows: Array[Dictionary], cursor: int, hint: String) -> void:
	_clear(title, hint)
	for i: int in rows.size():
		var row := rows[i]
		var button := _row(Protocol.as_string(row.get("text")), Protocol.as_string(row.get("key")), i == cursor)
		button.disabled = Protocol.as_bool(row.get("disabled"))
		button.pressed.connect(func() -> void: command_pressed.emit(i))
		_list.add_child(button)


## 아이템 하위 메뉴. `rows` 의 항목은 {"text", "count"}.
func show_items(title: String, rows: Array[Dictionary], cursor: int, hint: String) -> void:
	_clear(title, hint)
	for i: int in rows.size():
		var row := rows[i]
		var button := _row(Protocol.as_string(row.get("text")), Protocol.as_string(row.get("count")), i == cursor)
		button.pressed.connect(func() -> void: item_pressed.emit(i))
		_list.add_child(button)


## 남의 차례. 목록 자리에 한 줄만 둔다.
func show_waiting(title: String, text: String, hint: String) -> void:
	_clear(title, hint)
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_list.add_child(label)


## 안내 줄을 잠깐 바꾼다(Menu 를 누르고 있는 동안 남은 정도). 다음 `render` 가 되돌린다.
func set_hint(text: String) -> void:
	_hint.text = text


## 안내 줄과 키 글자. 시험이 쓴다.
func hint_text() -> String:
	return _hint.text if _hint != null else ""


func key_texts() -> Array[String]:
	var out: Array[String] = []
	for button: Node in _list.get_children():
		var labels := button.find_children("*", "Label", true, false)
		if labels.size() >= 3:
			out.append((labels[2] as Label).text)
	return out


## 목록 항목 수. 시험이 쓴다.
func row_count() -> int:
	return _list.get_child_count() if _list != null else 0


func _clear(title: String, hint: String) -> void:
	_title.text = title
	_hint.text = hint
	for child: Node in _list.get_children():
		_list.remove_child(child)
		child.queue_free()


func _row(text: String, key: String, cursor: bool) -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(0, TextSize.row(ROW_HEIGHT))
	button.focus_mode = Control.FOCUS_NONE
	button.flat = not cursor
	var line := HBoxContainer.new()
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line.offset_left = 6
	line.offset_right = -8
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(line)
	line.add_child(_cell("▶" if cursor else "", 18.0, CURSOR_COLOUR))
	var name_cell := _cell(text, 0.0, Color.TRANSPARENT)
	name_cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(name_cell)
	var key_cell := _cell(key, 30.0 if key.length() <= 2 else 48.0, HINT_COLOUR)
	key_cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	line.add_child(key_cell)
	return button


func _cell(text: String, width: float, colour: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.custom_minimum_size = Vector2(width, 0)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if colour.a > 0.0:
		label.add_theme_color_override("font_color", colour)
	return label
