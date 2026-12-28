extends TestCase

## 탐험 화면의 패드 조작(게임패드 1단계): 걷기 송신, 저절로 고르기와 A, 넘기기, 출구, 안내,
## 마우스·키보드 화면은 그대로.

const MAIN_SCENE := preload("res://scenes/main/main.tscn")
const ExploreCase := preload("res://tests/cases/test_explore_layout.gd")
const LayoutCase := preload("res://tests/cases/test_room_layout.gd")
const ROOM := "0a1b2c3d-0000-0000-0000-00000000aa01"
const ME := "bb000000-0000-0000-0000-000000000005"
const MARCUS := "11111111-0000-0000-0000-000000000001"
const RAT := "22222222-0000-0000-0000-000000000002"

var _state: GameStateStore = null
var _translator: TranslatorService = null
var _sender: ActionSender = null
var _connection: ExploreCase.FakeConnection = null
var _dispatcher: Dispatcher = null
var _main: MainScreen = null
var _router: ScreenRouter = null
var _pad: MainPad = null
var _now := 0


func before_each() -> void:
	for node: Node in [_pad, _router, _main, _sender, _connection, _state, _translator]:
		if node != null:
			node.free()
	KeyBindings.ensure()
	PadInput.using_pad = false
	_now = 100000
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
	_notify_ready(_main)
	_main.bind(_state, _translator, _sender)
	_router = ScreenRouter.new()
	_router.add(_main)
	_router.show_only(_main)
	_pad = MainPad.new()
	_pad.bind(_main, _state, _translator, _router, Callable(), Callable())
	var clock := func() -> int: return _now
	_pad.now_ms = clock
	_pad.walker.now_ms = clock
	(_main.get_node("%RoomView") as RoomView).walker().now_ms = clock
	_enter_room()


func _notify_ready(node: Node) -> void:
	for child: Node in node.get_children():
		_notify_ready(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)


func _receive(payload: Dictionary) -> void:
	_dispatcher.handle_frame(JSON.stringify(payload))


func _enter_room(room_id: String = ROOM, self_cell: Array = [4, 4]) -> void:
	_receive({"type": "welcome", "protocol_version": 1, "channel": "game",
		"features": ["room_cells"], "move_tick_ms": 300})
	_receive({"type": "room_info", "room": {"id": room_id, "x": 0, "y": 0, "room_type": "gate",
		"exits": ["north", "east", "south"], "layout": LayoutCase.sample()},
		"self_cell": self_cell, "time_of_day": "day",
		"entities": [
			{"id": MARCUS, "kind": "monster", "disposition": "friendly", "faction_id": "church",
				"name": {"en": "Brother Marcus", "ko": "마르쿠스 수도사"}, "cell": [4, 6]},
			{"id": RAT, "kind": "monster", "disposition": "neutral", "faction_id": "animals",
				"name": {"en": "Small Rat", "ko": "작은 쥐"}, "cell": [7, 7]},
		]})
	_receive({"type": "player_state", "player": {"id": ME, "display_name": "Dora", "cell": self_cell}})


func _actions() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for sent: Dictionary in _connection.sent:
		if Protocol.as_string(sent.get("type")) == "action":
			out.append(sent)
	return out


func _last_action() -> Dictionary:
	var actions := _actions()
	return {} if actions.is_empty() else actions[actions.size() - 1]


func _idle() -> void:
	_pad.tick([] as Array[Vector2i])


func test_멈추면_가까운_대상을_저절로_고른다() -> void:
	_idle()
	assert_eq(_pad.target(), MARCUS)
	assert_eq(_main._selected_id, MARCUS, "고리")
	assert_false((_main.get_node("%ActionPopover") as Control).visible, "팝오버는 열지 않는다")


func test_고른_대상_아래에_A_와_X_안내가_뜬다() -> void:
	_idle()
	var texts := _pad.hint().texts()
	assert_eq(texts, ["A " + _translator.t("ui.verb.talk"), "X " + _translator.t("ui.pad.more")] as Array[String])


func test_바뀐_직후의_A_는_받지_않는다() -> void:
	_idle()
	var before := _actions().size()
	_pad.confirm()
	assert_eq(_actions().size(), before, "바뀐 줄 모르고 누른 A")
	_now += MainPad.HOLD_MS
	_pad.confirm()
	var sent := _last_action()
	assert_eq(sent.get("verb"), "talk")
	assert_eq(sent.get("target"), MARCUS)


func test_동물에게_A_는_공격이다() -> void:
	_idle()
	_pad.cycle(1)
	while _pad.target() != RAT:
		_pad.cycle(1)
	assert_contains(str(_pad.hint().texts()), "A " + _translator.t("ui.verb.attack"), "안내 줄")
	_now += MainPad.HOLD_MS
	_pad.confirm()
	assert_eq(_last_action().get("verb"), "attack")


func test_동물을_저절로_고른_직후의_A_는_받지_않는다() -> void:
	_state.entities.erase(MARCUS)
	_idle()
	assert_eq(_pad.target(), RAT)
	var before := _actions().size()
	_pad.confirm()
	assert_eq(_actions().size(), before, "400ms 안")
	_now += MainPad.HOLD_MS
	_pad.confirm()
	assert_eq(_last_action().get("verb"), "attack")


func test_스틱을_밀면_이웃_칸으로_걷는다() -> void:
	_pad.tick(PadWalker.screen_steps(Vector2(0, -1)))
	var sent := _last_action()
	assert_eq(sent.get("verb"), "move_to")
	assert_eq(Protocol.as_dict(sent.get("params")).get("cell"), [3, 4], "위: 서부터")
	var count := _actions().size()
	_now += 100
	_pad.tick(PadWalker.screen_steps(Vector2(0, -1)))
	assert_eq(_actions().size(), count, "칸이 바뀌기 전에는 다시 보내지 않는다")
	_receive({"type": "entity_move", "room_id": ROOM, "tick": 1, "tick_ms": 300,
		"moves": [{"entity_id": ME, "from": [4, 4], "to": [3, 4]}]})
	_now += 200
	_pad.tick(PadWalker.screen_steps(Vector2(0, -1)))
	assert_eq(Protocol.as_dict(_last_action().get("params")).get("cell"), [3, 5], "다음은 북")


func test_방향_패드는_칸_기준이다() -> void:
	_pad.tick([] as Array[Vector2i], Vector2i(0, 1))
	assert_eq(Protocol.as_dict(_last_action().get("params")).get("cell"), [4, 5])


func test_걷는_동안은_고르지_않는다() -> void:
	_pad.tick(PadWalker.screen_steps(Vector2(0, -1)))
	assert_eq(_pad.target(), "")


func test_넘기기로_출구를_고르면_나가기_안내와_A_가_이동이다() -> void:
	_idle()
	var guard := 0
	while not _pad.target().begins_with(RoomTargets.EXIT_PREFIX) and guard < 10:
		_pad.cycle(1)
		guard += 1
	assert_true(_pad.target().begins_with(RoomTargets.EXIT_PREFIX), "출구는 넘기기 끝에 있다")
	var direction := _pad.target().trim_prefix(RoomTargets.EXIT_PREFIX)
	assert_contains(str(_pad.hint().texts()), _translator.t("ui.direction." + direction))
	assert_eq(_main._selected_id, "", "출구는 엔티티 고리가 없다")
	_pad.confirm()
	var sent := _last_action()
	assert_eq(sent.get("verb"), "move")
	assert_eq(Protocol.as_dict(sent.get("params")).get("direction"), direction)


func test_출구는_저절로_고른_대상에_안내가_없다() -> void:
	_idle()
	assert_false(str(_pad.hint().texts()).contains(_translator.t("ui.direction.north")))


func test_넘겨_고른_대상은_걸어도_남는다() -> void:
	_idle()
	_pad.cycle(1)
	var chosen := _pad.target()
	_pad.tick(PadWalker.screen_steps(Vector2(0, -1)))
	_idle()
	assert_eq(_pad.target(), chosen)


func test_새_방이면_고르기를_새로_한다() -> void:
	_idle()
	_pad.cycle(1)
	_enter_room("0a1b2c3d-0000-0000-0000-00000000aa02", [4, 1])
	_idle()
	assert_eq(_pad.target(), MARCUS, "넘겨 고른 것을 버리고 저절로")


func test_다른_화면에서_돌아오면_스틱을_놓을_때까지_걷지_않는다() -> void:
	var combat := Control.new()
	_router.add(combat)
	_pad.screen_check()
	_router.show_only(combat)
	_pad.screen_check()
	_router.show_only(_main)
	_pad.screen_check(true)
	var before := _actions().size()
	_pad.tick(PadWalker.screen_steps(Vector2(0, -1)))
	assert_eq(_actions().size(), before, "전투에서 밀고 있던 스틱")
	_idle()
	_pad.tick(PadWalker.screen_steps(Vector2(0, -1)))
	assert_eq(_last_action().get("verb"), "move_to", "한 번 놓은 뒤에는 걷는다")
	combat.free()


func test_스틱을_놓고_돌아왔으면_바로_걷는다() -> void:
	var combat := Control.new()
	_router.add(combat)
	_pad.screen_check(false)
	_router.show_only(combat)
	_pad.screen_check(false)
	_router.show_only(_main)
	_pad.screen_check(false)
	_pad.tick(PadWalker.screen_steps(Vector2(0, -1)))
	assert_eq(_last_action().get("verb"), "move_to")
	combat.free()


func test_다른_화면에서_돌아온_직후의_A_는_받지_않는다() -> void:
	_idle()
	_now += MainPad.HOLD_MS
	var combat := Control.new()
	_router.add(combat)
	_pad.screen_check()
	_router.show_only(combat)
	_pad.screen_check()
	_router.show_only(_main)
	_pad.screen_check()
	var before := _actions().size()
	_pad.confirm()
	assert_eq(_actions().size(), before, "전투 중 누르던 A")
	_now += MainPad.RETURN_MS
	_pad.confirm()
	assert_eq(_last_action().get("verb"), "talk")
	combat.free()


func test_패드가_끊기면_알리고_키보드로_이어_한다() -> void:
	var notices: Array[String] = []
	_main.notice_requested.connect(func(key: String, _p: Dictionary) -> void: notices.append(key))
	PadInput.using_pad = true
	_pad._on_joy_connection(0, false)
	assert_eq(notices, ["ui.pad.disconnected"] as Array[String])
	assert_false(PadInput.using_pad, "안내와 저절로 고르기를 거둔다")


func test_패드를_쓰지_않으면_화면이_그대로다() -> void:
	PadInput.using_pad = false
	_pad._process(0.0)
	assert_eq(_pad.target(), "", "저절로 고르지 않는다")
	assert_eq(_main._selected_id, "")
	assert_eq(_pad.hint().texts(), [] as Array[String], "안내 없음")
	assert_eq(_actions().size(), 0, "아무것도 보내지 않는다")
