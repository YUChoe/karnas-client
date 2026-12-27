extends TestCase

## 서버 접근(`approach`)의 탐험 화면 몫(`ApproachEntry`): 목록 패널 행 표시, 아이소 목표 칸,
## 끝난 까닭 알림, Esc 취소와 그 우선순위. 규칙을 끈 서버(`approach` 없음)에서는 아무것도 바뀌지 않는다.

const MAIN_SCENE := preload("res://scenes/main/main.tscn")
const RoomCase := preload("res://tests/cases/test_room_view.gd")
const ExploreCase := preload("res://tests/cases/test_explore_layout.gd")
const RAIDER := RoomCase.RAIDER
const LOST := {"key": "approach.lost", "params": {"target": {"en": "Raider", "ko": "약탈자"}}}

var _state: GameStateStore = null
var _translator: TranslatorService = null
var _sender: ActionSender = null
var _connection: ExploreCase.FakeConnection = null
var _dispatcher: Dispatcher = null
var _main: MainScreen = null
var _entry: ApproachEntry = null
var _notices: Array = []


func before_each() -> void:
	for node: Node in [_main, _sender, _connection, _state, _translator]:
		if node != null:
			node.free()
	KeyBindings.ensure()
	_state = GameStateStore.new()
	_dispatcher = Dispatcher.new()
	_dispatcher.state = _state
	_translator = TranslatorService.new()
	_translator.load_translations()
	_translator.set_locale("ko")
	_connection = ExploreCase.FakeConnection.new()
	_sender = ActionSender.new()
	_sender.connection = _connection
	_sender.set_dispatcher(_dispatcher)
	_main = MAIN_SCENE.instantiate()
	ExploreCase.new()._notify_ready(_main)
	_main.bind(_state, _translator, _sender)
	_notices = []
	_entry = ApproachEntry.build(_main, _state, _sender,
		func(key: String, params: Dictionary) -> void: _notices.append([key, params]))
	var room := RoomCase.new()
	_send(room._welcome(["room_cells"]))
	_send(room._player_state([4, 1]))
	_send(room._room_info())


func _send(payload: Dictionary) -> void:
	_dispatcher.handle_frame(JSON.stringify(payload))


func _approach(state: String, extra: Dictionary = {}) -> void:
	var payload := {"type": "approach", "seq": 7, "verb": "attack", "target": RAIDER, "state": state}
	payload.merge(extra)
	_send(payload)


func _row_text(entity_id: String) -> String:
	var zone := _main.get_node("%CreatureZone") as EntityZone
	for node: Node in zone.find_children("*", "", true, false):
		var button := node as EntityButton
		if button != null and not button.is_queued_for_deletion() and button.entity_id == entity_id:
			return button.text
	return ""


func _walker() -> RoomWalker:
	return (_main.get_node("%RoomView") as RoomView).walker()


func _sent_move_to() -> Array:
	var cells: Array = []
	for payload: Dictionary in _connection.sent:
		if Protocol.as_string(payload.get("verb")) == RoomWalker.VERB_MOVE_TO:
			cells.append(Protocol.as_dict(payload.get("params")).get("cell"))
	return cells


func test_시작하면_목록_행과_목표_칸을_표시한다() -> void:
	_approach("started", {"goal": [2, 4]})
	assert_contains(_row_text(RAIDER), _translator.t("ui.entity.approaching"))
	assert_eq(_walker().destination, Vector2i(2, 4))


func test_목록을_다시_만들어도_행_표시가_남는다() -> void:
	_approach("started", {"goal": [2, 4]})
	_send({"type": "entity_update", "entity_id": RAIDER, "changes": {"hp": 3}})
	assert_contains(_row_text(RAIDER), _translator.t("ui.entity.approaching"))


func test_끝나면_표시를_지우고_까닭을_알린다() -> void:
	_approach("started", {"goal": [2, 4]})
	_approach("ended", {"reason": "target_lost", "message": LOST})
	assert_false(_row_text(RAIDER).contains(_translator.t("ui.entity.approaching")))
	assert_eq(_walker().destination, null)
	assert_eq(_notices.size(), 1)
	assert_eq(_notices[0][0], "approach.lost")


func test_알릴_까닭이_없으면_알리지_않는다() -> void:
	_approach("started", {"goal": [2, 4]})
	_approach("ended", {"reason": "cancelled"})
	assert_eq(_notices.size(), 0)


func test_다른_칸을_고른_뒤의_끝은_그_목표를_지우지_않는다() -> void:
	_approach("started", {"goal": [2, 4]})
	_walker().request(Vector2i(6, 2))
	_approach("ended", {"reason": "cancelled"})
	assert_eq(_walker().destination, Vector2i(6, 2))


func test_접근_중_Esc_는_제자리_move_to_를_보낸다() -> void:
	_approach("started", {"goal": [2, 4]})
	assert_true(_entry.handle_escape())
	assert_eq(_sent_move_to(), [[4, 1]])


## boot 의 Esc 사슬은 창·모달·팝오버·목록 패널(`MainScreen.handle_escape`)이 먼저다
func test_팝오버가_열려_있으면_Esc_가_먼저_닫는다() -> void:
	_approach("started", {"goal": [2, 4]})
	_main._on_entity_selected(RAIDER)
	assert_true(_main.handle_escape() or _entry.handle_escape())
	assert_eq(_sent_move_to().size(), 0, "팝오버만 닫았다")
	assert_true(_main.handle_escape() or _entry.handle_escape())
	assert_eq(_sent_move_to(), [[4, 1]])


func test_접근이_없으면_Esc_는_아무것도_하지_않는다() -> void:
	assert_false(_entry.handle_escape())
	assert_eq(_connection.sent.size(), 0)
	assert_false(_row_text(RAIDER).contains(_translator.t("ui.entity.approaching")))
	assert_eq(_walker().destination, null)
