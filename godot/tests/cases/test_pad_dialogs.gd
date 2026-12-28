extends TestCase

## 엔진 확인 창의 패드 조작(게임패드 2단계): B 는 취소, 첫 포커스는 [취소], 방향으로 [확인]에 가서 A,
## 창을 연 A 는 이어지지 않는다. 큰 지도 같은 다른 창은 B·View 로 닫는다.

var _dialogs: PadDialogs = null
var _confirm: ConfirmationDialog = null
var _now := 1000
var _log: Array[String] = []


func before_each() -> void:
	for node: Node in [_confirm, _dialogs]:
		if node != null:
			node.free()
	KeyBindings.ensure()
	PadInput.using_pad = true
	_now = 1000
	_log = []
	_dialogs = PadDialogs.new()
	_dialogs.now_ms = func() -> int: return _now
	_confirm = ConfirmationDialog.new()
	_confirm.confirmed.connect(func() -> void: _log.append("confirmed"))
	_confirm.canceled.connect(func() -> void: _log.append("canceled"))
	(Engine.get_main_loop() as SceneTree).root.add_child(_confirm)
	_dialogs.watch(_confirm)
	_confirm.visible = true
	_dialogs.opened(_confirm)
	_confirm.get_cancel_button().grab_focus()


func _button(index: JoyButton, pressed: bool = true) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = index
	event.pressed = pressed
	return event


func _tap(index: JoyButton) -> void:
	_dialogs.handle(_confirm, _button(index))
	_dialogs.handle(_confirm, _button(index, false))


func test_B_는_취소다() -> void:
	_tap(JOY_BUTTON_B)
	assert_eq(_log, ["canceled"] as Array[String])
	PadInput.using_pad = false


func test_첫_포커스는_취소이고_A_는_취소를_누른다() -> void:
	_now += PadDialogs.FRESH_MS
	assert_eq(_dialogs.focused(_confirm), _confirm.get_cancel_button())
	_tap(JOY_BUTTON_A)
	assert_eq(_log, ["canceled"] as Array[String])
	PadInput.using_pad = false


func test_방향으로_확인에_가서_A_로_확인한다() -> void:
	_now += PadDialogs.FRESH_MS
	_tap(JOY_BUTTON_DPAD_LEFT)
	assert_eq(_dialogs.focused(_confirm), _confirm.get_ok_button())
	_tap(JOY_BUTTON_A)
	assert_eq(_log, ["confirmed"] as Array[String])
	PadInput.using_pad = false


func test_창을_연_A_는_이어지지_않는다() -> void:
	_tap(JOY_BUTTON_DPAD_LEFT)
	_tap(JOY_BUTTON_A)
	assert_eq(_log, [] as Array[String], "연 직후 누른 A")
	_dialogs.handle(_confirm, _button(JOY_BUTTON_A, false))
	assert_eq(_log, [] as Array[String], "창을 연 A 를 뗀 것")
	assert_true(_confirm.visible)
	PadInput.using_pad = false


func test_다른_엔진_창은_B_와_View_로_닫는다() -> void:
	var map := AcceptDialog.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(map)
	map.visible = true
	_dialogs.handle(map, _button(JOY_BUTTON_A))
	assert_true(map.visible, "A 로는 닫지 않는다")
	_dialogs.handle(map, _button(JOY_BUTTON_BACK))
	assert_false(map.visible)
	map.visible = true
	_dialogs.handle(map, _button(JOY_BUTTON_B))
	assert_false(map.visible)
	map.free()
	PadInput.using_pad = false
