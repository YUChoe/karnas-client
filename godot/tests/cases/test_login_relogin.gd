extends TestCase

## 로그인 성공 뒤 `set_busy(true)` 로 잠긴 화면이 로그아웃·재연결 뒤 다시 풀리는지 본다.
## 이전에는 잠금이 풀리지 않아 로그인 버튼이 영영 비활성이었다(웹 /play 제보).
##
## 러너는 씬 트리 밖에서 돌므로 `@onready` 가 채워지지 않는다. 화면이 쓰는 노드만
## 직접 만들어 끼운다.

var _screen: LoginScreen = null
var _submit: Button = null
var _username: LineEdit = null
var _password: LineEdit = null
var _message: Label = null


func before_each() -> void:
	_screen = LoginScreen.new()
	_submit = Button.new()
	_username = LineEdit.new()
	_password = LineEdit.new()
	_message = Label.new()
	_screen._submit = _submit
	_screen._username = _username
	_screen._password = _password
	_screen._message = _message
	_screen.set_connected(true)


func test_로그인_성공_뒤_busy_해제하면_버튼이_살아난다() -> void:
	_screen.set_busy(true)
	assert_true(_submit.disabled)
	assert_false(_username.editable)
	_screen.set_busy(false)
	assert_false(_submit.disabled)
	assert_true(_username.editable)
	assert_true(_password.editable)


func test_busy_해제는_끊긴_연결에서_버튼을_켜지_않는다() -> void:
	_screen.set_connected(false)
	_screen.set_busy(false)
	assert_true(_submit.disabled)


func test_재연결되면_입력과_버튼이_모두_풀린다() -> void:
	_screen.set_busy(true)
	_screen.set_connected(false)
	_screen.set_connected(true)
	assert_false(_submit.disabled)
	assert_true(_username.editable)


func test_busy_해제는_로그인_중_안내를_지운다() -> void:
	_screen.set_busy(true)
	_screen.set_busy(false)
	assert_eq(_screen._message_key, "")
