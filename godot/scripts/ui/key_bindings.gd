class_name KeyBindings
extends RefCounted

## 탐험·대화 화면의 단축키(UI/UX design "키보드", tasks 3.6).
##
## project.godot 대신 코드에서 등록한다. 테스트가 같은 표를 쓴다. 물리 키로 묶어
## 한글 입력 상태에서도 같은 자리의 키가 동작한다. 문자 입력 칸에 초점이 있으면
## 쓰는 쪽이 `is_typing` 으로 걸러 받지 않는다.

## 대화 끝내기 확인 / 팝오버 / 목록 패널 / 하위 화면 닫기
const CLOSE := "karnas_close"
## 말하기(채팅 입력) 열기
const SPEAK := "karnas_speak"
## 목록 패널 열고 닫기(아이소 design 9.6)
const TOGGLE_LIST := "karnas_toggle_list"
## 소지품 모달 열고 닫기(item 114)
const TOGGLE_INVENTORY := "karnas_toggle_inventory"
## 기록 모달 열고 닫기(journal spec R8)
const TOGGLE_JOURNAL := "karnas_toggle_journal"
## 상태 모달 열고 닫기(item 203)
const TOGGLE_STATUS := "karnas_toggle_status"
## 횃불 켜고 끄기(어두운 방에서 버튼이 보일 때만)
const TOGGLE_TORCH := "karnas_toggle_torch"
## 대화에서 연 주제 닫기
const BACK := "karnas_back"
## 대화 선택지 1~9
const CHOICE_PREFIX := "karnas_choice_"
const CHOICE_COUNT := 9


## 없으면 등록한다. 여러 번 불러도 같다.
static func ensure() -> void:
	_add(CLOSE, [KEY_ESCAPE])
	_add(SPEAK, [KEY_ENTER, KEY_KP_ENTER])
	_add(TOGGLE_LIST, [KEY_V])
	_add(TOGGLE_INVENTORY, [KEY_I])
	_add(TOGGLE_JOURNAL, [KEY_J])
	_add(TOGGLE_STATUS, [KEY_C])
	_add(TOGGLE_TORCH, [KEY_L])
	_add(BACK, [KEY_0, KEY_KP_0, KEY_BACKSPACE])
	for number: int in range(1, CHOICE_COUNT + 1):
		_add(CHOICE_PREFIX + str(number), [KEY_0 + number, KEY_KP_0 + number])
	PadInput.ensure()


## 누른 숫자키의 선택지 순번(1~9). 숫자키가 아니면 0.
static func choice_number(event: InputEvent) -> int:
	for number: int in range(1, CHOICE_COUNT + 1):
		if event.is_action_pressed(CHOICE_PREFIX + str(number)):
			return number
	return 0


## 문자를 입력하는 중인가. 그동안 단축키를 받지 않는다. 입력 칸에 초점만 남고
## 편집을 마쳤으면(Enter·Esc) 다시 받는다.
static func is_typing(viewport: Viewport) -> bool:
	if viewport == null:
		return false
	var focus := viewport.gui_get_focus_owner()
	if focus is LineEdit:
		var line: LineEdit = focus
		return line.is_editing()
	return focus is TextEdit


static func _add(action: String, keys: Array[int]) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	for key: int in keys:
		var event := InputEventKey.new()
		event.physical_keycode = key as Key
		InputMap.action_add_event(action, event)
