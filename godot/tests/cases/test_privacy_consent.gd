extends TestCase

## 개인정보 보관 약관의 동의 칸(item 316). 서버가 `welcome.privacy` 를 알릴 때만 묻는다.
## 가입은 나이 칸처럼 막고, 로그인은 서버가 `CONSENT_REQUIRED` 로 물을 때만 칸을 보인다.

const REGISTER_SCENE := preload("res://scenes/register/register.tscn")
const LOGIN_SCENE := preload("res://scenes/login/login.tscn")
const PRIVACY := {"version": 3, "url": "https://example.com/privacy/"}
const ASKED := {"success": false, "reason_code": "CONSENT_REQUIRED",
	"message": {"key": "account.privacy_required", "params": {}}}


class SentRequests extends ActionSender:
	var sent: Array[Dictionary] = []

	func send_request(_message_type: String, fields: Dictionary, _label: String) -> int:
		sent.append(fields)
		return 1


var _translator: TranslatorService = null
var _state: GameStateStore = null
var _register: RegisterScreen = null
var _login: LoginScreen = null
var _sender: SentRequests = null
var _register_flow: RegisterFlow = null
var _login_flow: LoginFlow = null
var _config: ClientConfig = null


func before_each() -> void:
	for node: Node in [_register, _login, _sender, _state, _translator]:
		if node != null:
			node.free()
	_translator = TranslatorService.new()
	_translator.load_translations()
	_translator.set_locale("ko")
	_state = GameStateStore.new()
	_register = REGISTER_SCENE.instantiate()
	_login = LOGIN_SCENE.instantiate()
	for node: Node in [_register, _login]:
		_notify_ready(node)
	_register.bind(_translator)
	_login.bind(_translator)
	_sender = SentRequests.new()
	_register_flow = RegisterFlow.new()
	_register_flow.bind(_sender, _register, _login, _state)
	_config = ClientConfig.new()
	_login_flow = LoginFlow.new()
	_login_flow.bind(_sender, _login, _config, _state)
	_register.reset()
	_type(_register, "UsernameEdit", "harness01")
	_type(_register, "PasswordEdit", "test1234")
	_type(_register, "ConfirmEdit", "test1234")
	(_register.get_node("%AgeCheck") as CheckBox).button_pressed = true
	_type(_login, "UsernameEdit", "harness01")
	_type(_login, "PasswordEdit", "test1234")


func _notify_ready(node: Node) -> void:
	for child: Node in node.get_children():
		_notify_ready(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)


func _type(screen: Node, edit_name: String, text: String) -> void:
	var edit := screen.get_node("%" + edit_name) as LineEdit
	edit.text = text
	edit.text_changed.emit(text)


func _row(screen: Node) -> PrivacyConsent:
	return screen.get_node("%PrivacyConsent") as PrivacyConsent


func _check(screen: Node) -> CheckBox:
	return _row(screen).get_node("%PrivacyCheck") as CheckBox


func _press(screen: Node) -> void:
	(screen.get_node("%SubmitButton") as Button).pressed.emit()


func _message(screen: Node) -> String:
	return (screen.get_node("%MessageLabel") as Label).text


func test_묻지_않는_서버에서는_칸이_없고_지금처럼_보낸다() -> void:
	_state.apply_welcome({"features": []})
	assert_false(_row(_register).visible)
	_press(_register)
	_press(_login)
	assert_eq(_sender.sent.size(), 2)
	for fields: Dictionary in _sender.sent:
		assert_false(fields.has("privacy_version"))


func test_가입은_동의를_켜야_보내고_글의_판을_싣는다() -> void:
	_state.apply_welcome({"privacy": PRIVACY})
	assert_true(_row(_register).visible)
	assert_false(_check(_register).button_pressed, "꺼진 채 시작한다")
	_press(_register)
	assert_eq(_sender.sent, [])
	assert_eq(_message(_register), _translator.t(AccountRules.PRIVACY_NOT_AGREED))
	_check(_register).button_pressed = true
	assert_eq(_message(_register), "", "켜면 까닭이 사라진다")
	_press(_register)
	assert_eq(_sender.sent[0]["privacy_version"], 3)


func test_나이와_동의를_모두_켜지_않으면_나이를_먼저_말한다() -> void:
	_state.apply_welcome({"privacy": PRIVACY})
	(_register.get_node("%AgeCheck") as CheckBox).button_pressed = false
	_press(_register)
	assert_eq(_message(_register), _translator.t(AccountRules.AGE_UNCONFIRMED))


func test_가입_화면을_다시_열면_꺼져_있다() -> void:
	_state.apply_welcome({"privacy": PRIVACY})
	_check(_register).button_pressed = true
	_register.reset()
	assert_false(_check(_register).button_pressed)
	assert_true(_row(_register).visible)


func test_서버가_동의로_거절하면_같은_까닭을_보인다() -> void:
	_state.apply_welcome({"privacy": PRIVACY})
	_register_flow.on_result({"success": false, "reason_code": "VALIDATION_FAILED",
		"message": {"key": "account.rule.privacy_not_agreed", "params": {}}})
	assert_eq(_message(_register), _translator.t(AccountRules.PRIVACY_NOT_AGREED))


func test_로그인은_서버가_물은_뒤에만_칸을_보인다() -> void:
	_state.apply_welcome({"privacy": PRIVACY})
	assert_false(_row(_login).visible, "누르기 전에는 묻지 않는다")
	_press(_login)
	assert_false(_sender.sent[0].has("privacy_version"))
	_login_flow.on_result(ASKED)
	assert_true(_row(_login).visible)
	assert_false(_check(_login).button_pressed)
	assert_eq(_message(_login), _translator.t(LoginScreen.PRIVACY_KEY))
	assert_eq((_login.get_node("%PasswordEdit") as LineEdit).text, "test1234", "다시 적지 않는다")
	_press(_login)
	assert_eq(_sender.sent.size(), 1, "켜지 않으면 보내지 않는다")
	_check(_login).button_pressed = true
	_press(_login)
	assert_eq(_sender.sent[1]["privacy_version"], 3)


func test_자동_로그인은_동의를_싣지_않고_저장한_자격을_지우지_않는다() -> void:
	_state.apply_welcome({"privacy": PRIVACY})
	_login_flow.submit("harness01", "test1234", true)
	_login_flow.on_result(ASKED)
	assert_true(_config.auto_login)
	assert_false(CredentialStore.load_credentials().is_empty())
	_check(_login).button_pressed = true
	_login_flow.submit("harness01", "test1234", true)
	assert_false(_sender.sent[1].has("privacy_version"), "사용자가 누른 것이 아니다")
	_login_flow.on_result({"success": false, "reason_code": "INVALID_CREDENTIALS"})
	assert_false(_config.auto_login, "틀린 자격은 지금처럼 버린다")


func test_아이디를_바꾸거나_로그인하면_칸을_거둔다() -> void:
	_state.apply_welcome({"privacy": PRIVACY})
	_login_flow.on_result(ASKED)
	_check(_login).button_pressed = true
	_type(_login, "UsernameEdit", "harness02")
	assert_false(_row(_login).visible)
	assert_false(_check(_login).button_pressed)
	assert_eq(_message(_login), "")
	_login_flow.on_result(ASKED)
	_login_flow.on_result({"success": true})
	assert_false(_row(_login).visible)


func test_다시_이어진_서버가_묻지_않으면_칸을_거둔다() -> void:
	_state.apply_welcome({"privacy": PRIVACY})
	_login_flow.on_result(ASKED)
	_state.apply_welcome({"privacy": PRIVACY})
	assert_true(_row(_login).visible, "아직 묻는 서버면 그대로다")
	_state.apply_welcome({})
	assert_false(_row(_login).visible)
	assert_false(_row(_register).visible)


func test_글의_판이_바뀌면_켜_둔_것을_끈다() -> void:
	_state.apply_welcome({"privacy": PRIVACY})
	_login_flow.on_result(ASKED)
	for screen: Node in [_register, _login]:
		_check(screen).button_pressed = true
	_state.apply_welcome({"privacy": PRIVACY})
	assert_true(_check(_register).button_pressed, "같은 글이면 그대로다")
	_state.apply_welcome({"privacy": {"version": 4, "url": PRIVACY["url"]}})
	assert_false(_check(_register).button_pressed)
	assert_false(_check(_login).button_pressed)


func test_보기는_서버가_알린_주소를_연다() -> void:
	_state.apply_welcome({"privacy": PRIVACY})
	for screen: Node in [_register, _login]:
		var opened: Array[String] = []
		_row(screen).url_opener = func(url: String) -> void: opened.append(url)
		var link := _row(screen).get_node("%PrivacyLink") as LinkButton
		link.pressed.emit()
		assert_eq(opened, ["https://example.com/privacy/"])
		assert_eq(link.focus_mode, Control.FOCUS_ALL)
		assert_eq(_check(screen).focus_mode, Control.FOCUS_ALL)


func test_글은_정한_것과_같다() -> void:
	var link := _row(_register).get_node("%PrivacyLink") as LinkButton
	assert_eq("%s %s" % [_check(_register).text, link.text], "개인정보 보관 약관에 동의합니다 [보기]")
	_translator.set_locale("en")
	assert_eq("%s %s" % [_check(_register).text, link.text], "I agree to the Privacy Policy [View]")
