extends TestCase

## 탈퇴를 신청한 계정. 로그인 거절과 접속 중 끊길 때의 문구, 설정 화면의 [계정 관리].

const LOGIN_SCENE := preload("res://scenes/login/login.tscn")
const SETTINGS_SCENE := preload("res://scenes/settings/settings.tscn")
const LEAVING_EN := "This account is waiting to be deleted. To cancel, log in to the account page on our website."
const LEAVING_KO := "탈퇴를 신청한 계정입니다. 취소하려면 웹사이트의 계정 화면에 로그인해 주세요."

var _translator: TranslatorService = null


func before_each() -> void:
	_translator = TranslatorService.new()
	_translator.load_translations()


func after_each() -> void:
	_translator.free()


func test_로그인_거절에_취소하는_길을_알린다() -> void:
	var screen: LoginScreen = LOGIN_SCENE.instantiate()
	_notify_ready(screen)
	screen.bind(_translator)
	screen.show_rejection("ACCOUNT_LEAVING")
	var label := screen.get_node("%MessageLabel") as Label
	assert_eq(label.text, LEAVING_EN)
	_translator.set_locale("ko")
	assert_eq(label.text, LEAVING_KO)
	screen.free()


func test_접속_중_탈퇴_신청은_끊긴_뒤_알림_줄에_남는다() -> void:
	var state := GameStateStore.new()
	var screen := LoginScreen.new()
	var notices: Array = []
	var sender := ActionSender.new()
	var flow := LoginFlow.new()
	flow.bind(sender, screen, ClientConfig.new(), state,
		func(key: String, params: Dictionary) -> void: notices.append([key, params]))

	state.apply_event({"type": "event", "category": "system",
		"message": {"key": "account.leaving", "params": {}}})
	state.set_connection_state(Connection.State.DISCONNECTED, 0)
	assert_eq(notices, [["account.leaving", {}]])
	sender.free()
	screen.free()
	state.free()


func test_계정_관리는_웹_계정_화면을_연다() -> void:
	var settings := _settings()
	var opened: Array = []
	settings.url_opener = func(url: String) -> int:
		opened.append(url)
		return OK
	(settings.get_node("%AccountButton") as Button).pressed.emit()
	assert_eq(opened, ["https://karnas.noizze.net/account/"])
	settings.free()


func test_설명은_서버가_탈퇴를_알릴_때만_탈퇴를_말한다() -> void:
	var settings := _settings()
	var hint := settings.get_node("%AccountHint") as Label
	assert_false(hint.text.contains("delete"), "옛 서버에서는 탈퇴를 말하지 않는다")
	settings.set_leave_available(true)
	assert_true(hint.text.contains("delete your account"))
	_translator.set_locale("ko")
	assert_eq(hint.text, "웹 브라우저에서 비밀번호 바꾸기, 2단계 인증, 탈퇴를 할 수 있습니다.")
	settings.set_leave_available(false)
	assert_eq(hint.text, "웹 브라우저에서 비밀번호 바꾸기, 2단계 인증을 할 수 있습니다.")
	settings.free()


func _settings() -> SettingsScreen:
	var settings: SettingsScreen = SETTINGS_SCENE.instantiate()
	_notify_ready(settings)
	settings.bind(_translator, ClientConfig.new())
	return settings


func _notify_ready(node: Node) -> void:
	for child: Node in node.get_children():
		_notify_ready(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)
