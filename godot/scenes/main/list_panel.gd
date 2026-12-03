class_name ListPanel
extends PanelContainer

## 아이소 화면 위에 펼치는 목록 패널(아이소 design 9.6, tasks 1.8).
##
## MainArea 왼쪽 300px, 높이 전체, 불투명도 94%. 섹션은 생물, 물건, 방 설명, 출구다.
## 기본은 생물·물건이 펼침이고 나머지는 접힘이며 세션 동안 유지한다. 열림 상태는
## 저장하지 않는다. 내용 컴포넌트(엔티티 목록, 설명, 출구)는 목록형 화면과 같은
## 것을 MainArea 가 옮겨 담는다.

signal close_requested()

const WIDTH := 300.0
const OPACITY := 0.94

@onready var _title: Label = %ListTitle
@onready var _close: Button = %ListClose
@onready var _scroll: ScrollContainer = %ListScroll
@onready var _creatures: AccordionSection = %CreatureSection
@onready var _objects: AccordionSection = %ObjectSection
@onready var _description: AccordionSection = %DescriptionSection
@onready var _exits: AccordionSection = %ExitSection

var _translator: TranslatorService = null


func _ready() -> void:
	self_modulate.a = OPACITY
	mouse_filter = Control.MOUSE_FILTER_STOP
	_close.pressed.connect(func() -> void: close_requested.emit())
	_description.set_expanded(false)
	_exits.set_expanded(false)


func bind(translator: TranslatorService) -> void:
	_translator = translator
	apply_texts()


func apply_texts() -> void:
	if _translator == null:
		return
	_title.text = _translator.t("ui.list.title")
	_close.text = _translator.t("ui.list.close")
	_close.tooltip_text = _translator.t("ui.list.close_hint")
	_creatures.set_title(_translator.t("ui.list.creatures"), _translator)
	_objects.set_title(_translator.t("ui.list.objects"), _translator)
	_description.set_title(_translator.t("ui.list.description"), _translator)
	_exits.set_title(_translator.t("ui.list.exits"), _translator)


func creature_body() -> VBoxContainer:
	return _creatures.body()


func object_body() -> VBoxContainer:
	return _objects.body()


func description_body() -> VBoxContainer:
	return _description.body()


func exit_body() -> VBoxContainer:
	return _exits.body()


func set_counts(creatures: int, objects: int, exits: int) -> void:
	_creatures.set_count(creatures)
	_objects.set_count(objects)
	_exits.set_count(exits)


## 고른 행이 보이게 스크롤한다. 크기가 정해진 다음 프레임에 한다.
func reveal(control: Control) -> void:
	if not is_inside_tree():
		return
	await get_tree().process_frame
	if is_instance_valid(control) and control.is_visible_in_tree():
		_scroll.ensure_control_visible(control)
