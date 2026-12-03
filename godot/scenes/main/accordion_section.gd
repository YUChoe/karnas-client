class_name AccordionSection
extends VBoxContainer

## 목록 패널의 접히는 섹션 하나(아이소 design 9.6). 머리 버튼을 누르면 몸통이 접히고
## 펼쳐진다. 접힌 머리에 개수 배지를 단다. 여러 섹션을 동시에 펼칠 수 있다.

const MARK_OPEN := "▾ "
const MARK_CLOSED := "▸ "

var _header := Button.new()
var _body := VBoxContainer.new()
var _expanded := true
var _title := ""
## 음수면 배지를 달지 않는다
var _count := -1
var _translator: TranslatorService = null


func _init() -> void:
	add_theme_constant_override("separation", 4)
	_header.flat = true
	_header.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_header.pressed.connect(func() -> void: set_expanded(not _expanded))
	add_child(_header)
	_body.add_theme_constant_override("separation", 4)
	add_child(_body)


func body() -> VBoxContainer:
	return _body


func is_expanded() -> bool:
	return _expanded


func set_expanded(value: bool) -> void:
	_expanded = value
	_body.visible = value
	_render()


func set_title(title: String, translator: TranslatorService) -> void:
	_title = title
	_translator = translator
	_render()


func set_count(count: int) -> void:
	_count = count
	_render()


func header_text() -> String:
	return _header.text


func _render() -> void:
	var label := _title
	if _count >= 0 and _translator != null:
		label = _translator.t("ui.list.section_count", {"title": _title, "count": _count})
	_header.text = (MARK_OPEN if _expanded else MARK_CLOSED) + label
