extends TestCase

## 로그인·가입·최저 버전 창·외형의 패드 포커스(게임패드 4단계 4-2).

const LOGIN_SCENE := preload("res://scenes/login/login.tscn")
const REGISTER_SCENE := preload("res://scenes/register/register.tscn")
const GATE_SCENE := preload("res://scenes/version_gate/version_gate.tscn")
const MAIN_SCENE := preload("res://scenes/main/main.tscn")
const STATUS_SCENE := preload("res://scenes/status/status.tscn")
const LooksCase := preload("res://tests/cases/test_looks.gd")

var _translator: TranslatorService = null
var _nodes: Array[Node] = []


func before_each() -> void:
	for node: Node in _nodes:
		if is_instance_valid(node):
			node.free()
	_nodes = []
	if _translator != null:
		_translator.free()
	KeyBindings.ensure()
	PadInput.using_pad = true
	_translator = TranslatorService.new()
	_translator.load_translations()
	_translator.set_locale("ko")


func _keep(node: Node) -> Node:
	_nodes.append(node)
	_notify_ready(node)
	return node


func _notify_ready(node: Node) -> void:
	for child: Node in node.get_children():
		_notify_ready(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)


func _login() -> LoginScreen:
	var login: LoginScreen = _keep(LOGIN_SCENE.instantiate())
	login.bind(_translator)
	return login


func _first(window: Node) -> Variant:
	return (window.get_node("FocusKeeper") as FocusKeeper).first.call()


func test_로그인_처음_포커스는_저장된_계정이면_로그인_없으면_아이디다() -> void:
	var login := _login()
	assert_eq(_first(login), login.get_node("%UsernameEdit"))
	login.prefill("cappad", "secret", true)
	assert_eq(_first(login), login.get_node("%SubmitButton"))
	PadInput.using_pad = false


func test_끊겨_있으면_다시_시도가_있는_설정으로_간다() -> void:
	var login := _login()
	login.set_connected(false)
	assert_eq(_first(login), login.get_node("%SettingsButton"))
	PadInput.using_pad = false


func test_가입에서_돌아오면_가입_단추로_간다() -> void:
	var login := _login()
	login.register_requested.emit()
	assert_eq(_first(login), login.get_node("%RegisterButton"))
	assert_eq(_first(login), login.get_node("%UsernameEdit"), "한 번만")
	PadInput.using_pad = false


func test_자동_로그인_체크와_글자_칸에_포커스가_간다() -> void:
	var login := _login()
	for node_name: String in ["%UsernameEdit", "%PasswordEdit", "%RememberCheck", "%SubmitButton"]:
		assert_ne((login.get_node(node_name) as Control).focus_mode, Control.FOCUS_NONE, node_name)
	PadInput.using_pad = false


func test_가입_처음_포커스는_아이디_최저_버전_창은_하나뿐인_단추다() -> void:
	var register: RegisterScreen = _keep(REGISTER_SCENE.instantiate())
	register.bind(_translator)
	assert_eq(_first(register), register.get_node("%UsernameEdit"))
	var gate: VersionGateScreen = _keep(GATE_SCENE.instantiate())
	gate.bind(_translator, false)
	assert_eq(_first(gate), gate.get_node("%ActionButton"))
	PadInput.using_pad = false


func _look() -> LookModal:
	var state: GameStateStore = _keep(GameStateStore.new())
	var main: MainScreen = _keep(MAIN_SCENE.instantiate())
	var sender: ActionSender = _keep(ActionSender.new())
	main.bind(state, _translator, sender)
	var status: StatusScreen = _keep(STATUS_SCENE.instantiate())
	status.bind(state, _translator)
	var root: Node = _keep(Node.new())
	var modal := LookEntry.build(root, main, status, state, _translator, sender, func() -> void: pass)
	modal.notification(Node.NOTIFICATION_READY)
	modal.set_gate(true)
	state.player = {"id": "me", "display_name": "Rowan", "look": LooksCase.LOOK, "look_confirmed": true}
	return modal


func test_외형_처음_포커스는_고르는_줄의_첫_단추이고_다시_그려도_남는다() -> void:
	var modal := _look()
	modal.open_create(LooksCase.LOOK)
	assert_true(modal.has_node("FocusKeeper"), "다시 그려도 포커스 노드는 남는다")
	var first := LookEntry.first_choice(modal)
	assert_true(first is Button)
	PadInput.using_pad = false


func test_외형_바꾸기는_LB_RB_로_탭을_넘긴다() -> void:
	var modal := _look()
	modal.open_change(LooksCase.LOOK, LookEdit.Mode.FREE)
	var keeper := modal.get_node("FocusKeeper") as FocusKeeper
	var tabs := modal.find_children("LookTab_*", "Button", true, false)
	assert_true(tabs.size() >= 2)
	var before := (tabs[0] as Button).button_pressed
	var event := InputEventJoypadButton.new()
	event.button_index = JOY_BUTTON_RIGHT_SHOULDER
	event.pressed = true
	assert_true(keeper.handle_action(event))
	assert_ne((tabs[0] as Button).button_pressed, before, "탭이 바뀐다")
	PadInput.using_pad = false
