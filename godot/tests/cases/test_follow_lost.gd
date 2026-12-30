extends TestCase

## 따라가던 플레이어를 놓쳤다는 알림(`follow.lost`). 기능 선언, 두 언어 문구, 이벤트 기록에 드는 길.

const PARAMS := {"username": "Dora"}

var _translator: TranslatorService = null
var _state: GameStateStore = null
var _dispatcher: Dispatcher = null


func before_each() -> void:
	for node: Node in [_state, _translator]:
		if node != null:
			node.free()
	_translator = TranslatorService.new()
	_translator.load_translations()
	_state = GameStateStore.new()
	_dispatcher = Dispatcher.new()
	_dispatcher.state = _state


func test_서버가_알리면_follow_lost_를_선언한다() -> void:
	_state.apply_welcome({"features": ["room_cells", "journal", "follow_lost"]})
	assert_eq(_state.login_features(), ["room_cells", "follow_lost"] as Array[String])
	var fields := LoginFlow.login_fields("u", "p", _state)
	assert_true(Protocol.as_array(fields.get("features")).has("follow_lost"))


func test_알리지_않는_서버에는_전과_같이_보낸다() -> void:
	_state.apply_welcome({"features": ["room_cells", "journal", "monster_holds_back"]})
	assert_eq(_state.login_features(), ["room_cells", "monster_holds_back"] as Array[String])
	_state.apply_welcome({})
	assert_false(LoginFlow.login_fields("u", "p", _state).has("features"), "옛 서버에는 features 가 없다")


func test_두_언어_문구() -> void:
	assert_eq(_translator.t("follow.lost", PARAMS), "You lost sight of Dora and stop following.")
	_translator.set_locale("ko")
	assert_eq(_translator.t("follow.lost", PARAMS), "Dora님을 놓쳐 따라가기를 멈춥니다.")


func test_다른_시스템_알림처럼_이벤트_기록에_들어간다() -> void:
	_dispatcher.handle_frame(JSON.stringify({"type": "event", "category": "system",
		"message": {"key": "follow.lost", "params": PARAMS}}))
	assert_eq(_state.event_log.size(), 1)
	assert_eq(_translator.render(Protocol.as_dict(Protocol.as_dict(_state.event_log[0]).get("message"))),
		"You lost sight of Dora and stop following.")
