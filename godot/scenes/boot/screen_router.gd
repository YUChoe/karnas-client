class_name ScreenRouter
extends Node

## 화면 목록과 전환(UI/UX tasks 3.1). 한 번에 한 화면만 보인다.
##
## Esc 는 가장 위에 있는 것부터 닫는다. 화면이 안쪽 층(대화 모달, 팝오버, 목록
## 패널)을 먼저 닫고, 닫을 것이 없으면 그 화면의 "돌아가기" 를 부른다. 돌아가기가
## 없는 화면(로그인, 탐험, 전투)은 Esc 로 바뀌지 않는다. 문자 입력 중에는 받지 않는다.
## 패드 B 도 같은 액션이라(`PadInput`) 키 전용 콜백이 아니라 `_unhandled_input` 으로 받는다.

var _screens: Array[Control] = []
## 화면 → 돌아가기
var _back: Dictionary = {}
## 화면 → 안쪽 층을 닫는 함수. 닫은 것이 있으면 참을 돌려준다
var _inner: Dictionary = {}


## 화면을 등록한다. back 은 Esc 로 닫을 때 부를 함수, inner 는 그 전에 화면 안쪽을
## 닫는 함수다.
func add(screen: Control, back: Callable = Callable(), inner: Callable = Callable()) -> void:
	_screens.append(screen)
	if back.is_valid():
		_back[screen] = back
	if inner.is_valid():
		_inner[screen] = inner


func show_only(screen: Control) -> void:
	for candidate: Control in _screens:
		candidate.visible = candidate == screen


## 보이는 화면. 없으면 null.
func current() -> Control:
	for screen: Control in _screens:
		if screen.visible:
			return screen
	return null


## Esc 한 번. 무언가 닫았으면 참이다.
func escape() -> bool:
	var screen := current()
	if screen == null:
		return false
	var inner: Callable = _inner.get(screen, Callable())
	if inner.is_valid() and inner.call():
		return true
	var back: Callable = _back.get(screen, Callable())
	if not back.is_valid():
		return false
	back.call()
	return true


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(KeyBindings.CLOSE) or KeyBindings.is_typing(get_viewport()):
		return
	if escape():
		get_viewport().set_input_as_handled()
