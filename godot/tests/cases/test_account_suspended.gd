extends TestCase

## 정지된 계정 안내(admin-console R4.4). 로그인 거절 문구와 접속 중 정지 알림.

var _translator: TranslatorService = null


func before_each() -> void:
	_translator = TranslatorService.new()
	_translator.load_translations()


func test_무기한_정지는_정지_끝_시각_없이_보인다() -> void:
	var message := LoginScreen.suspended_message(null)
	assert_eq(_translator.render(message), "This account is suspended.")
	assert_true(_translator.set_locale("ko"))
	assert_eq(_translator.render(message), "정지된 계정입니다.")


func test_기한이_있으면_정지_끝_시각을_UTC_로_보인다() -> void:
	var message := LoginScreen.suspended_message("2026-12-11T00:00:00Z")
	assert_eq(_translator.render(message),
		"This account is suspended until 2026-12-11 00:00 UTC.")
	assert_true(_translator.set_locale("ko"))
	assert_eq(_translator.render(message),
		"정지된 계정입니다(2026-12-11 00:00 UTC까지).")


func test_모르는_시각_형식은_그대로_보인다() -> void:
	var message := LoginScreen.suspended_message("tomorrow")
	assert_eq(Protocol.as_dict(message.get("params")).get("until"), "tomorrow")


func test_접속_중_정지_이벤트는_끊긴_뒤_알림_줄에_남는다() -> void:
	var state := GameStateStore.new()
	var screen := LoginScreen.new()
	var notices: Array = []
	var sender := ActionSender.new()
	var flow := LoginFlow.new()
	flow.bind(sender, screen, ClientConfig.new(), state,
		func(key: String, params: Dictionary) -> void: notices.append([key, params]))

	state.apply_event({"type": "event", "category": "system",
		"message": {"key": "account.suspended", "params": {}}})
	assert_eq(notices.size(), 0, "끊기기 전에는 남기지 않는다")
	state.set_connection_state(Connection.State.DISCONNECTED, 0)
	assert_eq(notices, [["account.suspended", {}]])
	state.set_connection_state(Connection.State.DISCONNECTED, 0)
	assert_eq(notices.size(), 1, "한 번만 남긴다")
	sender.free()
	screen.free()
	state.free()


func test_다른_이벤트로_끊기면_알림을_남기지_않는다() -> void:
	var state := GameStateStore.new()
	var screen := LoginScreen.new()
	var notices: Array = []
	var sender := ActionSender.new()
	var flow := LoginFlow.new()
	flow.bind(sender, screen, ClientConfig.new(), state,
		func(key: String, _params: Dictionary) -> void: notices.append(key))

	state.apply_event({"type": "event", "category": "system",
		"message": {"key": "account.password_changed", "params": {}}})
	state.set_connection_state(Connection.State.DISCONNECTED, 0)
	assert_eq(notices.size(), 0)
	sender.free()
	screen.free()
	state.free()
