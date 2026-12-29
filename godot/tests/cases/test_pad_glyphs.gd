extends TestCase

## 패드 설정 첫 판(게임패드 4단계, design 7절): 버튼 그림 종류, 확인·취소 바꾸기, 스틱 데드존, 설정 화면의 패드 칸.

const SETTINGS_SCENE := preload("res://scenes/settings/settings.tscn")

var _settings: SettingsScreen = null
var _translator: TranslatorService = null


func before_each() -> void:
	for node: Node in [_settings, _translator]:
		if node != null:
			node.free()
	_settings = null
	KeyBindings.ensure()
	_reset()


func _reset() -> void:
	PadInput.set_swapped(false)
	PadInput.set_deadzone(PadInput.STICK_DEADZONE)
	PadInput.rumble_on = true
	PadGlyphs.style = PadGlyphs.AUTO


func _has_button(action: String, button: JoyButton) -> bool:
	for event: InputEvent in InputMap.action_get_events(action):
		if event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index == button:
			return true
	return false


func _notify_ready(node: Node) -> void:
	for child: Node in node.get_children():
		_notify_ready(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)


func test_패드_이름으로_그림_종류를_정한다() -> void:
	assert_eq(PadGlyphs.detect("PS5 Controller"), PadGlyphs.PLAYSTATION)
	assert_eq(PadGlyphs.detect("Sony DualSense"), PadGlyphs.PLAYSTATION)
	assert_eq(PadGlyphs.detect("Nintendo Switch Pro Controller"), PadGlyphs.SWITCH)
	assert_eq(PadGlyphs.detect("Xbox Wireless Controller"), PadGlyphs.XBOX)
	assert_eq(PadGlyphs.detect("Generic USB Joystick"), PadGlyphs.XBOX)


func test_안내_문구의_버튼_이름만_바꾼다() -> void:
	assert_eq(PadGlyphs.text("A 고르기 · LB/RB 분류 · B 닫기", PadGlyphs.SWITCH), "B 고르기 · L/R 분류 · A 닫기")
	assert_eq(PadGlyphs.text("A press · LT/RT zoom · B Back", PadGlyphs.PLAYSTATION),
		"Cross press · L2/R2 zoom · Circle Back", "Back 같은 낱말은 그대로")
	assert_eq(PadGlyphs.text("A 고르기 · Menu", PadGlyphs.XBOX), "A 고르기 · Menu")


func test_확인_취소를_바꾸면_A_자리가_B_다() -> void:
	PadInput.set_swapped(true)
	assert_true(_has_button("ui_accept", JOY_BUTTON_B))
	assert_false(_has_button("ui_accept", JOY_BUTTON_A))
	assert_true(_has_button(PadInput.CONFIRM, JOY_BUTTON_B))
	assert_true(_has_button(KeyBindings.CLOSE, JOY_BUTTON_A))
	assert_false(_has_button(KeyBindings.CLOSE, JOY_BUTTON_B))
	assert_eq(PadGlyphs.label("A", PadGlyphs.XBOX), "B", "안내의 확인 버튼은 실제로 누를 버튼")
	assert_eq(PadGlyphs.text("A 확정 · B 뒤로", PadGlyphs.XBOX), "B 확정 · A 뒤로")
	PadInput.set_swapped(false)
	assert_true(_has_button("ui_accept", JOY_BUTTON_A))
	assert_false(_has_button("ui_accept", JOY_BUTTON_B))


func test_데드존은_범위_안으로_자른다() -> void:
	PadInput.set_deadzone(0.9)
	assert_eq(PadInput.stick_deadzone, PadInput.DEADZONE_MAX)
	assert_eq(snappedf(InputMap.action_get_deadzone(PadInput.STICK_LEFT), 0.01), PadInput.DEADZONE_MAX)
	PadInput.set_deadzone(0.2)
	assert_eq(snappedf(InputMap.action_get_deadzone(PadInput.STICK_UP), 0.01), 0.2)


func _open_settings(config: ClientConfig) -> PadSettings:
	_translator = TranslatorService.new()
	_translator.load_translations()
	_translator.set_locale("ko")
	_settings = SETTINGS_SCENE.instantiate()
	_notify_ready(_settings)
	_settings.bind(_translator, config)
	return _settings.get_node("PadSettings") as PadSettings


func test_설정에_저장된_패드_값을_건다() -> void:
	var config := ClientConfig.new()
	config.pad_swap = true
	config.pad_glyphs = PadGlyphs.SWITCH
	config.pad_deadzone = 0.45
	config.pad_rumble = false
	_open_settings(config)
	assert_true(PadInput.swapped)
	assert_eq(PadGlyphs.style, PadGlyphs.SWITCH)
	assert_eq(PadInput.stick_deadzone, 0.45)
	assert_false(PadInput.rumble_on)
	_reset()


func test_설정의_처음_포커스는_맨_위_항목이고_로그아웃_끝내기는_확인을_묻는다() -> void:
	var pad := _open_settings(ClientConfig.new())
	assert_eq(pad.keeper.first.call(), _settings.get_node("%MinimapPulseCheck"))
	assert_false(_settings.has_node("%LocaleSelector"), "언어 고르기는 없다")
	assert_eq(str(_settings.get_node("%LogoutButton").get_meta("pad_confirm")), "ui.pad.confirm.logout")
	assert_eq(str(_settings.get_node("%QuitButton").get_meta("pad_confirm")), "ui.pad.confirm.quit")
	var asked: Array[String] = []
	_settings.logout_requested.connect(func() -> void: asked.append("logout"))
	var dialog := pad.keeper.ask(_settings.get_node("%LogoutButton") as Button)
	assert_contains(dialog.dialog_text, "로그아웃")
	assert_eq(asked, [] as Array[String], "확인 창을 띄우기만 한다")
	dialog.confirmed.emit()
	assert_eq(asked, ["logout"] as Array[String])


func test_패드_칸은_패드가_있을_때만_보인다() -> void:
	var pad := _open_settings(ClientConfig.new())
	PadInput.using_pad = false
	pad.refresh_visible()
	assert_eq(pad.visible, not Input.get_connected_joypads().is_empty())
	PadInput.using_pad = true
	pad.refresh_visible()
	assert_true(pad.visible)
	PadInput.using_pad = false
