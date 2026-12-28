extends TestCase

## 패드 입력 표와 장치 판정(게임패드 1단계).


func before_each() -> void:
	KeyBindings.ensure()
	PadInput.using_pad = false


func _button(index: JoyButton, pressed: bool = true) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = index
	event.pressed = pressed
	return event


func _joy_buttons(action: String) -> Array[int]:
	var out: Array[int] = []
	for event: InputEvent in InputMap.action_get_events(action):
		if event is InputEventJoypadButton:
			var button: InputEventJoypadButton = event
			out.append(button.button_index)
	return out


func test_확인과_취소에_A_B_가_묶인다() -> void:
	assert_eq(_joy_buttons("ui_accept"), [JOY_BUTTON_A] as Array[int])
	assert_eq(_joy_buttons("ui_cancel"), [JOY_BUTTON_B] as Array[int])
	assert_true(_button(JOY_BUTTON_A).is_action_pressed("ui_accept"))
	assert_true(_button(JOY_BUTTON_B).is_action_pressed("ui_cancel"))


func test_B_는_Esc_와_같은_닫기다() -> void:
	assert_true(_button(JOY_BUTTON_B).is_action_pressed(KeyBindings.CLOSE))
	var escape := InputEventKey.new()
	escape.physical_keycode = KEY_ESCAPE
	escape.pressed = true
	assert_true(escape.is_action_pressed(KeyBindings.CLOSE), "키보드 Esc 는 그대로")


func test_Y_는_소지품이다() -> void:
	assert_true(_button(JOY_BUTTON_Y).is_action_pressed(KeyBindings.TOGGLE_INVENTORY))


func test_여러_번_등록해도_겹치지_않는다() -> void:
	KeyBindings.ensure()
	PadInput.ensure()
	assert_eq(_joy_buttons(KeyBindings.CLOSE), [JOY_BUTTON_B] as Array[int])
	assert_eq(InputMap.action_get_events(PadInput.STICK_UP).size(), 1)


func test_스틱_데드존은_걷기용이다() -> void:
	assert_eq(snappedf(InputMap.action_get_deadzone(PadInput.STICK_LEFT), 0.01), PadInput.STICK_DEADZONE)


func test_마지막_장치를_기억한다() -> void:
	PadInput.note(_button(JOY_BUTTON_A))
	assert_true(PadInput.using_pad, "패드 버튼")
	PadInput.note(InputEventMouseMotion.new())
	assert_true(PadInput.using_pad, "마우스 움직임은 바꾸지 않는다")
	var key := InputEventKey.new()
	key.pressed = true
	PadInput.note(key)
	assert_false(PadInput.using_pad, "키 누름")
	var small := InputEventJoypadMotion.new()
	small.axis = JOY_AXIS_LEFT_X
	small.axis_value = 0.1
	PadInput.note(small)
	assert_false(PadInput.using_pad, "데드존 안 스틱")
	small.axis_value = 0.9
	PadInput.note(small)
	assert_true(PadInput.using_pad, "기울인 스틱")
	var click := InputEventMouseButton.new()
	click.pressed = true
	PadInput.note(click)
	assert_false(PadInput.using_pad, "마우스 누름")


func test_라우터는_키_전용_콜백이_아니다() -> void:
	var router := ScreenRouter.new()
	var names: Array[String] = []
	var script: Script = router.get_script()
	for method: Dictionary in script.get_script_method_list():
		names.append(str(method.get("name")))
	assert_true(names.has("_unhandled_input"), "패드 B 도 받는다")
	assert_false(names.has("_unhandled_key_input"))
	var screen := Control.new()
	var closed: Array[bool] = []
	router.add(screen, func() -> void: closed.append(true))
	router.show_only(screen)
	assert_true(router.escape(), "B 와 Esc 가 같은 escape 를 부른다")
	assert_eq(closed, [true] as Array[bool])
	screen.free()
	router.free()
