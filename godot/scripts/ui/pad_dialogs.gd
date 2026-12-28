class_name PadDialogs
extends Node

## 떠 있는 엔진 창(큰 지도 `AcceptDialog`, 확인 창 `ConfirmationDialog`)의 게임패드 조작(게임패드 design
## 5.2, 2단계에서 당김).
##
## 삽입 창은 패드 입력을 자기가 받고 화면 라우터에는 오지 않는다. 창마다 `window_input` 을 받아 처리한다.
##   B·View: 닫는다. 확인 창이면 [취소]를 누른 것과 같다
##   확인 창: 패드로 열면 첫 포커스는 [취소]다. 방향 패드·스틱으로 [확인]·[취소] 사이를 옮기고 A 로 누른다
##   창을 연 A 가 이어져 확인까지 눌리지 않게, 연 뒤 `FRESH_MS` 가 지나 새로 누른 A 만 받는다
## 창이 떠 있는 동안 다른 패드 입력은 삼킨다. 마우스·키보드는 건드리지 않는다.

const FRESH_MS := 300

## 지금 시각(ms). 테스트가 바꾼다
var now_ms: Callable = Callable(Time, "get_ticks_msec")

## 창 → 연 시각
var _opened: Dictionary = {}
## 창 → 연 뒤 A 를 새로 눌렀는가(누름을 보았는가)
var _pressed: Dictionary = {}
var _stick_out := false
## 확인 창 → 패드가 고른 버튼이 [확인]인가. 포커스 주인이 두 버튼 밖일 때 쓴다
var _on_ok: Dictionary = {}


func _ready() -> void:
	for node: Node in get_tree().root.find_children("*", "AcceptDialog", true, false):
		watch(node)
	get_tree().node_added.connect(watch)


## 맨 위에 떠 있는 엔진 창. 없으면 null.
static func top(viewport: Viewport) -> AcceptDialog:
	var found: AcceptDialog = null
	if viewport == null:
		return found
	for window: Window in viewport.get_embedded_subwindows():
		if window is AcceptDialog and window.visible:
			found = window
	return found


func watch(node: Node) -> void:
	if not (node is AcceptDialog):
		return
	var dialog: AcceptDialog = node
	if dialog.window_input.is_connected(_on_window_input):
		return
	dialog.window_input.connect(_on_window_input.bind(dialog))
	dialog.visibility_changed.connect(_on_visibility.bind(dialog))


## 창이 떴다. 패드를 쓰고 있으면 확인 창의 첫 포커스를 [취소]에 둔다.
func opened(dialog: AcceptDialog) -> void:
	_opened[dialog] = _now()
	_pressed[dialog] = false
	_on_ok[dialog] = false
	if PadInput.using_pad and dialog is ConfirmationDialog:
		var confirm: ConfirmationDialog = dialog
		confirm.get_cancel_button().grab_focus.call_deferred()


func _on_visibility(dialog: AcceptDialog) -> void:
	if dialog.visible:
		opened(dialog)


func _on_window_input(event: InputEvent, dialog: AcceptDialog) -> void:
	PadInput.note(event)
	if PadInput.is_pad_event(event) and handle(dialog, event):
		dialog.set_input_as_handled()


## 루트 창에 온 패드 입력. 엔진 창이 떠 있으면 그 창의 것으로 처리한다.
func _input(event: InputEvent) -> void:
	if not PadInput.is_pad_event(event):
		return
	var dialog := top(get_viewport())
	if dialog != null and handle(dialog, event):
		get_viewport().set_input_as_handled()


## 패드 입력 하나. 삼켰으면 참이다. 테스트가 직접 부른다.
func handle(dialog: AcceptDialog, event: InputEvent) -> bool:
	if event.is_action_pressed(KeyBindings.CLOSE) or event.is_action_pressed(PadInput.MAP):
		if dialog is ConfirmationDialog:
			(dialog as ConfirmationDialog).get_cancel_button().pressed.emit()
		else:
			dialog.hide()
		return true
	if not (dialog is ConfirmationDialog):
		var map := (dialog as WorldMapWindow).pad if dialog is WorldMapWindow else null
		if map != null:
			map.handle(event)
		return true
	var confirm: ConfirmationDialog = dialog
	if event.is_action(PadInput.CONFIRM):
		if event.is_pressed():
			_pressed[dialog] = _now() - Protocol.as_int(_opened.get(dialog, 0)) >= FRESH_MS
		elif Protocol.as_bool(_pressed.get(dialog)):
			_pressed[dialog] = false
			focused(confirm).pressed.emit()
		return true
	if event is InputEventJoypadMotion:
		# 스틱은 기울일 때 한 번만 옮긴다(기울인 동안 오는 움직임마다 옮기지 않는다)
		var motion: InputEventJoypadMotion = event
		if motion.axis > JOY_AXIS_LEFT_Y:
			return true
		var out := absf(motion.axis_value) >= 0.5
		var was := _stick_out
		_stick_out = out
		if not out or was:
			return true
	elif not (event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right")
			or event.is_action_pressed("ui_up") or event.is_action_pressed("ui_down")):
		return true
	var to_ok := focused(confirm) == confirm.get_cancel_button()
	_on_ok[confirm] = to_ok
	(confirm.get_ok_button() if to_ok else confirm.get_cancel_button()).grab_focus()
	return true


## A 가 누를 버튼. 포커스가 두 버튼 가운데 하나에 있으면 그것, 아니면 패드로 고른 것(처음은 [취소]).
func focused(confirm: ConfirmationDialog) -> Button:
	var focus := confirm.gui_get_focus_owner()
	if focus == confirm.get_ok_button() or focus == confirm.get_cancel_button():
		return focus as Button
	return confirm.get_ok_button() if Protocol.as_bool(_on_ok.get(confirm)) else confirm.get_cancel_button()


func _now() -> int:
	return Protocol.as_int(now_ms.call())
