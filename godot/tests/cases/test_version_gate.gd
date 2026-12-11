extends TestCase

## 클라이언트 버전 게이트 최소판(서버 client_gate, 배포 tasks 4.2·4.3·5.4).
##
## `client_info` 에 채널이 실리는지, 서버가 `CLIENT_VERSION_MISMATCH` 를 보내면 재연결을 멈추고 안내
## 화면만 보이는지, 웹과 Windows 의 안내 문구·버튼이 갈리는지, 로그인 화면의 버전 표시를 고정한다.

const GATE_SCENE := preload("res://scenes/version_gate/version_gate.tscn")
const LOGIN_SCENE := preload("res://scenes/login/login.tscn")
const REJECTION := {
	"type": "error", "reason_code": "CLIENT_VERSION_MISMATCH",
	"message": {"key": "error.client_version_mismatch",
		"params": {"client_version": "2-dev.202612111530.abc1234", "min_version": "2"}},
	"data": {"client_version": "2-dev.202612111530.abc1234", "channel": "web",
		"min_version": "2"},
}

var _translator: TranslatorService = null
var _nodes: Array[Node] = []


func before_each() -> void:
	for node: Node in _nodes:
		if is_instance_valid(node):
			node.free()
	_nodes = []
	_translator = TranslatorService.new()
	_translator.load_translations()
	_nodes.append(_translator)


func _keep(node: Node) -> Node:
	_nodes.append(node)
	return node


## 러너는 루트가 트리에 들어가기 전에 돈다. 엔진처럼 자식부터 READY 를 보낸다
func _notify_ready(node: Node) -> void:
	for child: Node in node.get_children():
		_notify_ready(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)


func _gate(is_web: bool) -> VersionGateScreen:
	var gate: VersionGateScreen = _keep(GATE_SCENE.instantiate())
	_notify_ready(gate)
	gate.bind(_translator, is_web)
	return gate


func _info(channel: String, from_file: bool) -> BuildInfo:
	var info := BuildInfo.new()
	info.client_version = "2"
	info.channel = channel
	info.from_file = from_file
	return info


func test_client_info_는_빌드_정보의_채널을_싣는다() -> void:
	var payload := Connection.client_info_payload(3, "ko", _info(BuildInfo.CHANNEL_WEB, true))
	assert_eq(payload.get("type"), Protocol.CLIENT_INFO)
	assert_eq(payload.get("seq"), 3)
	assert_eq(payload.get("client_version"), "2")
	assert_eq(payload.get("channel"), "web")
	assert_eq(payload.get("locale"), "ko")


func test_빌드_정보가_없으면_채널을_빼고_보낸다() -> void:
	var payload := Connection.client_info_payload(1, "en", _info(BuildInfo.CHANNEL_DEV, false))
	assert_false(payload.has("channel"), "편집기 실행은 채널을 밝히지 않는다(배포 tasks 4.2)")


func test_Windows_안내는_내려받기_페이지와_버전을_보인다() -> void:
	var gate := _gate(false)
	gate.show_rejection(REJECTION)
	assert_eq(gate.message_key(), "error.client_version_mismatch")
	var message: Label = gate.get_node("%MessageLabel")
	assert_contains(message.text, "2-dev.202612111530.abc1234")
	var link: Label = gate.get_node("%LinkLabel")
	assert_true(link.visible)
	assert_eq(link.text, VersionGateScreen.DOWNLOAD_URL)
	assert_true(VersionGateScreen.DOWNLOAD_URL.begins_with("https://"))
	var button: Button = gate.get_node("%ActionButton")
	assert_eq(button.text, "Open the download page")
	var version: Label = gate.get_node("%VersionLabel")
	assert_eq(version.text, "Required: 2 or later")


func test_웹_안내는_새로고침이고_주소를_보이지_않는다() -> void:
	var gate := _gate(true)
	gate.show_rejection(REJECTION)
	assert_eq(gate.message_key(), "error.client_version_mismatch.web")
	assert_false((gate.get_node("%LinkLabel") as Label).visible)
	assert_true(_translator.set_locale("ko"))
	assert_eq((gate.get_node("%MessageLabel") as Label).text, "새 버전이 나왔습니다. 페이지를 새로고침해 주세요.")
	assert_eq((gate.get_node("%ActionButton") as Button).text, "페이지 새로고침")


func test_거부를_받으면_재연결을_멈추고_안내_화면만_보인다() -> void:
	var connection: Connection = _keep(Connection.new())
	var dispatcher := Dispatcher.new()
	var router: ScreenRouter = _keep(ScreenRouter.new())
	var parent: Control = _keep(Control.new())
	var login: Control = Control.new()
	parent.add_child(login)
	router.add(login)
	router.show_only(login)
	var gate := VersionGateEntry.build(parent, _translator, connection, dispatcher, router)
	_notify_ready(gate)

	dispatcher.protocol_error.emit({"type": "error", "reason_code": "CLIENT_INFO_REQUIRED"})
	assert_true(login.visible, "다른 error 는 화면을 바꾸지 않는다")

	dispatcher.protocol_error.emit(REJECTION)
	assert_true(gate.visible)
	assert_false(login.visible)
	assert_eq(connection.get_state(), Connection.State.DISCONNECTED)
	assert_false(connection.is_reconnect_pending(), "사용자가 끊은 것처럼 재연결하지 않는다")


func test_로그인_화면_구석에_버전과_채널을_작게_보인다() -> void:
	var login: LoginScreen = _keep(LOGIN_SCENE.instantiate())
	_notify_ready(login)
	var label: Label = login.get_node("%VersionLabel")
	var info := BuildInfo.load_current()
	assert_eq(label.text, "v%s · %s" % [info.client_version, info.channel])
	assert_eq(label.get_theme_font_size("font_size"), 11)


func test_번역_키가_두_언어에_있다() -> void:
	for key: String in ["error.client_version_mismatch", "error.client_version_mismatch.web",
			"ui.version_gate.title", "ui.version_gate.open_download", "ui.version_gate.reload",
			"ui.version_gate.required"]:
		_translator.set_locale("en")
		assert_ne(_translator.t(key), key, "en " + key)
		_translator.set_locale("ko")
		assert_ne(_translator.t(key), key, "ko " + key)
