extends TestCase

## 가입 화면의 만 14세 이상 확인 칸. 꺼진 채 시작하고, 켜야 보내며, 보낸 요청에 확인 값이 실린다.
## 숨긴 이메일 칸은 요청에 실리지 않고, 씬에서 보이게만 하면 다시 실린다.

const REGISTER_SCENE := preload("res://scenes/register/register.tscn")
const LOGIN_SCENE := preload("res://scenes/login/login.tscn")


class SentRequests extends ActionSender:
	var sent: Array[Dictionary] = []

	func send_request(message_type: String, fields: Dictionary, _label: String) -> int:
		sent.append({"type": message_type, "fields": fields})
		return 1


var _translator: TranslatorService = null
var _screen: RegisterScreen = null
var _login: LoginScreen = null
var _sender: SentRequests = null
var _flow: RegisterFlow = null


func before_each() -> void:
	for node: Node in [_screen, _login, _sender, _translator]:
		if node != null:
			node.free()
	_translator = TranslatorService.new()
	_translator.load_translations()
	_translator.set_locale("ko")
	_screen = REGISTER_SCENE.instantiate()
	_login = LOGIN_SCENE.instantiate()
	for node: Node in [_screen, _login]:
		_notify_ready(node)
	_screen.bind(_translator)
	_login.bind(_translator)
	_sender = SentRequests.new()
	_flow = RegisterFlow.new()
	_flow.bind(_sender, _screen, _login)
	_screen.reset()
	for pair: Array in [["%UsernameEdit", "harness01"], ["%PasswordEdit", "test1234"], ["%ConfirmEdit", "test1234"]]:
		var edit := _screen.get_node(str(pair[0])) as LineEdit
		edit.text = str(pair[1])
		edit.text_changed.emit(edit.text)


func _notify_ready(node: Node) -> void:
	for child: Node in node.get_children():
		_notify_ready(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)


func _age() -> CheckBox:
	return _screen.get_node("%AgeCheck") as CheckBox


func _submit() -> Button:
	return _screen.get_node("%SubmitButton") as Button


func _message() -> String:
	return (_screen.get_node("%MessageLabel") as Label).text


func test_꺼진_채_시작하고_켜지_않고_누르면_까닭을_보이고_보내지_않는다() -> void:
	assert_false(_age().button_pressed)
	assert_false(_submit().disabled, "비밀번호 확인이 다를 때처럼 누를 수 있다")
	_submit().pressed.emit()
	assert_eq(_sender.sent, [])
	assert_eq(_message(), _translator.t(AccountRules.AGE_UNCONFIRMED))
	_age().button_pressed = true
	assert_eq(_message(), "", "켜면 까닭이 사라진다")


func test_켜고_누르면_확인_값을_실어_보낸다() -> void:
	_age().button_pressed = true
	_submit().pressed.emit()
	assert_eq(_sender.sent.size(), 1)
	var fields: Dictionary = _sender.sent[0]["fields"]
	assert_eq(fields["age_confirmed"], true)
	assert_true(_age().disabled, "보내는 동안은 바꿀 수 없다")


func test_숨긴_이메일_칸은_글자가_있어도_싣지_않는다() -> void:
	var row := _screen.get_node("%EmailRow") as Control
	assert_false(row.visible)
	(_screen.get_node("%EmailEdit") as LineEdit).text = "a@b.co"
	_age().button_pressed = true
	_submit().pressed.emit()
	var fields: Dictionary = _sender.sent[0]["fields"]
	assert_false(fields.has("email"))


func test_이메일_칸을_보이게_하면_다시_싣는다() -> void:
	(_screen.get_node("%EmailRow") as Control).visible = true
	(_screen.get_node("%EmailEdit") as LineEdit).text = "a@b.co"
	_age().button_pressed = true
	_submit().pressed.emit()
	var fields: Dictionary = _sender.sent[0]["fields"]
	assert_eq(fields["email"], "a@b.co")


func test_서버가_나이로_거절하면_같은_까닭을_보인다() -> void:
	_age().button_pressed = true
	_submit().pressed.emit()
	_flow.on_result({"success": false, "reason_code": "VALIDATION_FAILED",
		"message": {"key": "account.rule.age_unconfirmed", "params": {}}})
	assert_eq(_message(), _translator.t(AccountRules.AGE_UNCONFIRMED))
	assert_false(_age().disabled)


func test_다시_열면_꺼져_있다() -> void:
	_age().button_pressed = true
	_screen.reset()
	assert_false(_age().button_pressed)


func test_글자가_두_언어로_있고_포커스를_받는다() -> void:
	assert_eq(_age().text, "만 14세 이상입니다")
	_translator.set_locale("en")
	assert_eq(_age().text, "I am 14 or older")
	assert_eq(_age().focus_mode, Control.FOCUS_ALL)
