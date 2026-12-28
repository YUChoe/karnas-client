class_name PadInput
extends RefCounted

## 게임패드 입력 표(게임패드 design 2.1, 12절 1단계).
##
## 키보드 액션(`KeyBindings`)에 패드 버튼을 더하고 패드 전용 액션을 등록한다. 버튼 이름은
## 위치 기준(`JOY_BUTTON_A` 가 아래 버튼)이다. Switch 각인과는 다르다.
##
## 마지막으로 쓴 장치를 기억한다(`using_pad`). 패드 버튼이나 데드존을 넘은 스틱이면 패드,
## 키 누름이나 마우스 누름이면 패드가 아니다. 마우스 움직임은 바꾸지 않는다. 패드 안내와
## 저절로 고르기는 패드를 쓰고 있을 때만 한다(마우스·키보드 화면은 그대로).

## 확인. 방 화면에서 고른 대상의 기본 동작
const CONFIRM := "karnas_pad_confirm"
## 고른 대상의 동작 목록
const MORE := "karnas_pad_more"
## 대상 넘기기
const NEXT := "karnas_pad_next"
const PREV := "karnas_pad_prev"
## 큰 지도
const MAP := "karnas_pad_map"
## Menu(Options / +). 전투에서 누르고 있으면 차례 끝내기
const MENU := "karnas_pad_menu"
## LT. 전투에서 누른 채 B 면 도주
const TRIGGER_LEFT := "karnas_pad_trigger_left"
## 왼쪽 스틱(화면 기준 걷기)
const STICK_LEFT := "karnas_pad_stick_left"
const STICK_RIGHT := "karnas_pad_stick_right"
const STICK_UP := "karnas_pad_stick_up"
const STICK_DOWN := "karnas_pad_stick_down"
## 방향 패드(칸 기준 걷기). 위가 북이다
const CELL_NORTH := "karnas_pad_cell_north"
const CELL_SOUTH := "karnas_pad_cell_south"
const CELL_EAST := "karnas_pad_cell_east"
const CELL_WEST := "karnas_pad_cell_west"
## RT. 지도 확대, 읽기 다음 쪽
const TRIGGER_RIGHT := "karnas_pad_trigger_right"
## 오른쪽 스틱 위아래(글만 있는 창 굴리기)
const SCROLL_UP := "karnas_pad_scroll_up"
const SCROLL_DOWN := "karnas_pad_scroll_down"
## 걷기 스틱 데드존 기본값. 엔진 기본 0.5 는 걷기에 둔하다
const STICK_DEADZONE := 0.3
const DEADZONE_MIN := 0.1
const DEADZONE_MAX := 0.6

## 마지막 입력이 패드였는가
static var using_pad := false
## 스틱 데드존(설정, design 7절). `set_deadzone` 으로 바꾼다
static var stick_deadzone := STICK_DEADZONE
## 확인·취소를 바꾸었는가(A↔B). `set_swapped` 로 바꾼다
static var swapped := false
## 진동(설정). 웹은 엔진이 패드 진동을 부르지 않는다
static var rumble_on := true


## 없으면 등록한다. 여러 번 불러도 같다. `KeyBindings.ensure` 가 부른다.
static func ensure() -> void:
	var ok := JOY_BUTTON_B if swapped else JOY_BUTTON_A
	var back := JOY_BUTTON_A if swapped else JOY_BUTTON_B
	_add_button("ui_accept", ok)
	_add_button("ui_cancel", back)
	_add_button(KeyBindings.CLOSE, back)
	_add_button(KeyBindings.TOGGLE_INVENTORY, JOY_BUTTON_Y)
	_add_button(CONFIRM, ok)
	_add_button(MORE, JOY_BUTTON_X)
	_add_button(NEXT, JOY_BUTTON_RIGHT_SHOULDER)
	_add_button(PREV, JOY_BUTTON_LEFT_SHOULDER)
	_add_button(MAP, JOY_BUTTON_BACK)
	_add_button(MENU, JOY_BUTTON_START)
	_add_axis(TRIGGER_LEFT, JOY_AXIS_TRIGGER_LEFT, 1.0)
	_add_axis(TRIGGER_RIGHT, JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_add_axis(SCROLL_UP, JOY_AXIS_RIGHT_Y, -1.0)
	_add_axis(SCROLL_DOWN, JOY_AXIS_RIGHT_Y, 1.0)
	_add_button(CELL_NORTH, JOY_BUTTON_DPAD_UP)
	_add_button(CELL_SOUTH, JOY_BUTTON_DPAD_DOWN)
	_add_button(CELL_EAST, JOY_BUTTON_DPAD_RIGHT)
	_add_button(CELL_WEST, JOY_BUTTON_DPAD_LEFT)
	_add_axis(STICK_LEFT, JOY_AXIS_LEFT_X, -1.0)
	_add_axis(STICK_RIGHT, JOY_AXIS_LEFT_X, 1.0)
	_add_axis(STICK_UP, JOY_AXIS_LEFT_Y, -1.0)
	_add_axis(STICK_DOWN, JOY_AXIS_LEFT_Y, 1.0)


static func is_pad_event(event: InputEvent) -> bool:
	return event is InputEventJoypadButton or event is InputEventJoypadMotion


## 마지막으로 쓴 장치를 고친다.
static func note(event: InputEvent) -> void:
	if event is InputEventJoypadButton:
		using_pad = true
	elif event is InputEventJoypadMotion:
		var motion: InputEventJoypadMotion = event
		if absf(motion.axis_value) > stick_deadzone:
			using_pad = true
	elif event is InputEventKey:
		var key: InputEventKey = event
		if key.pressed:
			using_pad = false
	elif event is InputEventMouseButton:
		var button: InputEventMouseButton = event
		if button.pressed:
			using_pad = false


## 왼쪽 스틱(화면 좌표, 아래가 +y). 데드존 안이면 ZERO.
static func stick() -> Vector2:
	return Input.get_vector(STICK_LEFT, STICK_RIGHT, STICK_UP, STICK_DOWN, stick_deadzone)


## 오른쪽 스틱 위아래(-1 위 .. 1 아래). 데드존 안이면 0.
static func scroll_axis() -> float:
	return Input.get_axis(SCROLL_UP, SCROLL_DOWN)


## 스틱 데드존을 바꾼다(0.1~0.6). 걷기 스틱 액션의 데드존도 맞춘다.
static func set_deadzone(value: float) -> void:
	stick_deadzone = clampf(value, DEADZONE_MIN, DEADZONE_MAX)
	for action: String in [STICK_LEFT, STICK_RIGHT, STICK_UP, STICK_DOWN, SCROLL_UP, SCROLL_DOWN]:
		if InputMap.has_action(action):
			InputMap.action_set_deadzone(action, stick_deadzone)


## 확인·취소 버튼을 바꾼다. 확인 액션은 아래 버튼과 오른쪽 버튼 가운데 하나만 갖는다.
static func set_swapped(on: bool) -> void:
	swapped = on
	for action: String in ["ui_accept", "ui_cancel", KeyBindings.CLOSE, CONFIRM]:
		if not InputMap.has_action(action):
			continue
		for existing: InputEvent in InputMap.action_get_events(action):
			if existing is InputEventJoypadButton and (existing as InputEventJoypadButton).button_index in [JOY_BUTTON_A, JOY_BUTTON_B]:
				InputMap.action_erase_event(action, existing)
	ensure()


## 짧은 진동(design 7절: 맞았을 때, 막힌 칸, 내 차례). 패드를 쓰고 있고 설정이 켜져 있을 때만.
static func rumble(strong: float = 0.6, seconds: float = 0.15) -> void:
	if not rumble_on or not using_pad or OS.has_feature("web"):
		return
	for device: int in Input.get_connected_joypads():
		Input.start_joy_vibration(device, strong * 0.5, strong, seconds)


## 누르고 있는 방향 패드의 칸 방향(북 +cy). 없으면 ZERO.
static func cell_direction() -> Vector2i:
	if Input.is_action_pressed(CELL_NORTH):
		return Vector2i(0, 1)
	if Input.is_action_pressed(CELL_SOUTH):
		return Vector2i(0, -1)
	if Input.is_action_pressed(CELL_EAST):
		return Vector2i(1, 0)
	if Input.is_action_pressed(CELL_WEST):
		return Vector2i(-1, 0)
	return Vector2i.ZERO


static func _ensure_action(action: String, deadzone: float = 0.5) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, deadzone)


static func _add_button(action: String, button: JoyButton) -> void:
	_ensure_action(action)
	for existing: InputEvent in InputMap.action_get_events(action):
		if existing is InputEventJoypadButton and (existing as InputEventJoypadButton).button_index == button:
			return
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.device = -1
	InputMap.action_add_event(action, event)


static func _add_axis(action: String, axis: JoyAxis, value: float) -> void:
	if InputMap.has_action(action):
		return
	_ensure_action(action, stick_deadzone)
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	event.device = -1
	InputMap.action_add_event(action, event)
