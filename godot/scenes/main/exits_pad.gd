class_name ExitsPad
extends VBoxContainer

## 출구 네 방향과 들어가기 버튼(목록형 화면의 오른쪽 칸, 아이소에서는 목록 패널의
## "출구" 섹션).
##
## 이동 가능한 출구는 활성, 막힌 출구는 비활성, 그 밖의 방향은 자리만 지킨다.
## 버튼을 숨기면 GridContainer 가 칸을 당겨 다른 방향 자리에 그려진다(U2, 결함 D5).
## 숨기지 않고 투명하게 둔다.

## `move {direction}` 또는 `enter`
signal move_requested(verb: String, params: Dictionary)

const DIRECTIONS: Array[String] = ["north", "south", "east", "west"]
const VERB_MOVE := "move"
const VERB_ENTER := "enter"

@onready var _title: Label = %ExitsTitle
@onready var _enter: Button = %EnterButton

## 방향 → 버튼
var _buttons: Dictionary = {}


func _ready() -> void:
	_enter.pressed.connect(func() -> void: move_requested.emit(VERB_ENTER, {}))
	for direction: String in DIRECTIONS:
		var button: Button = get_node("%%%sButton" % direction.capitalize())
		_buttons[direction] = button
		button.pressed.connect(
			func() -> void: move_requested.emit(VERB_MOVE, {"direction": direction}))


func apply_texts(translator: TranslatorService) -> void:
	_title.text = translator.t("ui.room.exits")
	_enter.text = translator.t("ui.room.enter")
	for direction: String in DIRECTIONS:
		var button: Button = _buttons[direction]
		button.text = translator.t("ui.direction.%s" % direction)


## 방이 없으면 전부 감춘다. busy 면 이동 응답을 기다리는 중이라 막는다.
## 쓸 수 있는 출구(들어가기 포함) 수를 돌려준다.
func refresh(room: Dictionary, busy: bool) -> int:
	var exits := Protocol.as_array(room.get("exits"))
	var blocked := Protocol.as_array(room.get("blocked_exits"))
	var count := 0
	for direction: String in DIRECTIONS:
		var button: Button = _buttons[direction]
		if exits.has(direction):
			_set_slot(button, true, busy)
			count += 1
		else:
			_set_slot(button, blocked.has(direction), true)

	# `enter` 는 `room_connections` 기반이라 대상 엔티티가 없다
	var passage := Protocol.as_bool(room.get("has_passage"))
	_set_slot(_enter, passage, busy)
	return count + (1 if passage else 0)


## 격자 칸을 지키며 버튼을 보이거나 감춘다. 감춘 버튼은 누를 수 없다.
static func _set_slot(button: Button, shown: bool, disabled: bool) -> void:
	button.visible = true
	button.modulate.a = 1.0 if shown else 0.0
	button.disabled = disabled or not shown
	button.mouse_filter = (Control.MOUSE_FILTER_STOP if shown
		else Control.MOUSE_FILTER_IGNORE)
	button.focus_mode = Control.FOCUS_ALL if shown else Control.FOCUS_NONE
