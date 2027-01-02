extends TestCase

## 경매인을 누르면 행동 창 없이 곁으로 가서 경매장이 바로 열린다(`MarketOpener`, owner 2027-01-02).
##
## 방 화면, 목록 행, 패드 A 가 같은 길이다. 우클릭과 패드 X 는 지금처럼 행동 창이다. 걷다가 다른 곳으로
## 가거나 다른 대상을 고르면 열지 않는다. 경매장 기능이 없으면 지금과 같다.

const MAIN_SCENE := preload("res://scenes/main/main.tscn")
const RoomCase := preload("res://tests/cases/test_room_view.gd")
const ExploreCase := preload("res://tests/cases/test_explore_layout.gd")
const NPC := MarketFixtures.NPC
const RAIDER := RoomCase.RAIDER
const NPC_CELL := Vector2i(6, 5)

var _state: GameStateStore = null
var _translator: TranslatorService = null
var _sender: ActionSender = null
var _connection: ExploreCase.FakeConnection = null
var _dispatcher: Dispatcher = null
var _main: MainScreen = null
var _view: RoomView = null
var _popover: ActionPopover = null
var _root: Node = null
var _modal: MarketScreen = null
var _router: ScreenRouter = null
var _pad: MainPad = null
var _notices: Array[String] = []
var _now := 100000


func before_each() -> void:
	for node: Node in [_pad, _router, _root, _main, _sender, _connection, _state, _translator]:
		if node != null:
			node.free()
	_pad = null
	_router = null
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
	_ready_nodes(_main)
	_main.bind(_state, _translator, _sender)
	_view = _main.get_node("%RoomView")
	_popover = _main.get_node("%ActionPopover")
	_root = Node.new()
	_modal = MarketEntry.create(_root)
	_ready_nodes(_modal)
	_notices = []
	var none: Array[Control] = []
	MarketEntry.wire(_modal, _main, _state, _translator, _sender, none,
		func(key: String, _params: Dictionary) -> void: _notices.append(key))
	_modal.set_gate(true)
	_now = 100000
	_modal.opener.now_ms = func() -> int: return _now
	_enter(["room_cells", "market"])


func _ready_nodes(node: Node) -> void:
	for child: Node in node.get_children():
		_ready_nodes(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)


## 경매인이 (6,5), 약탈자가 (2,5), 내가 (4,1) 인 방
func _enter(features: Array, auction_house := true) -> void:
	var room := RoomCase.new()
	_receive(room._welcome(features))
	var info: Dictionary = room._room_info()
	var npc := {"id": NPC, "kind": "monster", "disposition": "friendly", "is_alive": true, "can_talk": true,
		"name": {"en": "Osric the Auctioneer", "ko": "경매인 오스릭"}, "cell": [NPC_CELL.x, NPC_CELL.y]}
	if auction_house:
		npc["auction_house"] = true
	info["entities"] = Protocol.as_array(info.get("entities")) + [npc]
	_receive(info)
	_receive(room._player_state([4, 1]))
	_view.size = Vector2(800, 400)
	_view.show_room()


func _receive(payload: Dictionary) -> void:
	_dispatcher.handle_frame(JSON.stringify(payload))


## 마지막 `market_open` 의 seq 를 단 메시지를 받는다
func _reply(payload: Dictionary) -> void:
	var reply := payload.duplicate()
	for sent: Dictionary in _connection.sent:
		if sent.get("verb") == "market_open":
			reply["seq"] = sent.get("seq")
	_receive(reply)


func _walk_started() -> void:
	_reply({"type": "approach", "verb": "market_open", "target": NPC, "state": "started", "goal": [5, 5]})


func _walk_ended(reason: String) -> void:
	_reply({"type": "approach", "verb": "market_open", "target": NPC, "state": "ended", "reason": reason})


func _count(verb: String) -> int:
	var count := 0
	for sent: Dictionary in _connection.sent:
		count += 1 if sent.get("verb") == verb else 0
	return count


func _mouse(button: MouseButton, pressed: bool, at: Vector2, double := false) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	event.double_click = double
	event.position = at
	return event


func _click_at(at: Vector2, button := MOUSE_BUTTON_LEFT, double := false) -> void:
	_view._gui_input(_mouse(button, true, at, double))
	_view._gui_input(_mouse(button, false, at))


func _body(cell: Vector2i) -> Vector2:
	return _view.cell_position(cell) + Vector2(0, -20)


func _row(entity_id: String) -> EntityButton:
	for node: Node in (_main.get_node("%CreatureZone") as EntityZone).find_children("*", "", true, false):
		var row := node as EntityButton
		if row != null and not row.is_queued_for_deletion() and row.entity_id == entity_id:
			return row
	return null


## 행을 누른다. 엔진은 누른 입력을 `gui_input` 으로 알린 뒤 떼면 `pressed` 를 낸다
func _press_row(entity_id: String, button := MOUSE_BUTTON_LEFT, double := false) -> void:
	var row := _row(entity_id)
	# 트리 밖에서 새로 만든 행은 READY 를 받지 못했다
	if not row.pressed.is_connected(row._on_pressed):
		row.notification(Node.NOTIFICATION_READY)
	row.gui_input.emit(_mouse(button, true, Vector2.ZERO, double))
	row.pressed.emit()


func _attach_pad() -> void:
	_router = ScreenRouter.new()
	_router.add(_main)
	_router.show_only(_main)
	_pad = MainPad.new()
	_pad.bind(_main, _state, _translator, _router, Callable(), Callable())
	_pad.now_ms = func() -> int: return _now
	_pad._refresh_layout()
	while _pad.target() != NPC:
		_pad.cycle(1)


func test_방_화면에서_누르면_행동_창_없이_열기를_보낸다() -> void:
	_click_at(_body(NPC_CELL))
	assert_eq(_count("market_open"), 1)
	assert_eq(_connection.sent[0].get("target"), NPC)
	assert_false(_popover.visible, "행동 창이 없다")
	assert_false(_modal.visible, "답이 오기 전")
	# 이미 곁이면 걷지 않고 답이 바로 온다
	_reply(MarketFixtures.state())
	assert_true(_modal.visible)
	assert_eq((_modal.get_node("%NpcName") as Label).text, "경매인 오스릭")
	assert_eq(_count("market_open"), 1, "창이 다시 보내지 않는다")
	assert_eq(_count("market_search"), 1, "둘러보기를 채운다")
	assert_eq(_count("talk"), 0)


func test_곁이_아니면_걸어간_뒤에_연다() -> void:
	_click_at(_body(NPC_CELL))
	_walk_started()
	assert_false(_modal.visible, "걷는 동안은 방 화면이다")
	assert_true(_modal.opener.is_waiting())
	_walk_ended("arrived")
	_reply(MarketFixtures.state())
	assert_true(_modal.visible)


func test_목록_행도_바로_연다() -> void:
	_press_row(NPC)
	assert_eq(_count("market_open"), 1)
	assert_false(_popover.visible)
	_reply(MarketFixtures.state())
	assert_true(_modal.visible)


func test_패드_A_는_바로_열고_X_는_행동_창이다() -> void:
	_attach_pad()
	_pad._more()
	assert_true(_popover.visible)
	assert_eq(_count("market_open"), 0)
	_main._clear_selection()
	_pad.confirm()
	assert_eq(_count("market_open"), 1)
	assert_false(_popover.visible)
	_reply(MarketFixtures.state())
	assert_true(_modal.visible)


func test_우클릭은_살펴보기와_공격이_있는_행동_창이다() -> void:
	_click_at(_body(NPC_CELL), MOUSE_BUTTON_RIGHT)
	assert_true(_popover.visible)
	assert_eq(_popover._verb_list, ["market_open", "examine", "attack"] as Array[String], "대화는 경매장이 대신한다")
	_main._clear_selection()
	_press_row(NPC, MOUSE_BUTTON_RIGHT)
	assert_true(_popover.visible, "목록 행의 우클릭")
	assert_eq(_count("market_open"), 0)
	_popover.activate("market_open")
	assert_false(_popover.visible, "누르면 닫고 걷는다")
	assert_eq(_count("market_open"), 1)


func test_더블클릭은_한_번만_보낸다() -> void:
	_click_at(_body(NPC_CELL))
	_click_at(_body(NPC_CELL), MOUSE_BUTTON_LEFT, true)
	assert_eq(_count("market_open"), 1)
	_reply(MarketFixtures.state())
	assert_true(_modal.visible)
	assert_false(_popover.visible)


func test_걷는_도중_빈_칸을_누르면_열지_않는다() -> void:
	_click_at(_body(NPC_CELL))
	_walk_started()
	_click_at(_view.cell_position(Vector2i(6, 2)))
	assert_eq(_count("move_to"), 1)
	# 서버가 누르기를 받기 전에 닿아 보낸 답
	_walk_ended("arrived")
	_reply(MarketFixtures.state())
	assert_false(_modal.visible)


func test_걷는_도중_다른_대상을_누르면_열지_않는다() -> void:
	_click_at(_body(NPC_CELL))
	_walk_started()
	_click_at(_body(Vector2i(2, 5)))
	assert_eq(_popover.target_id(), RAIDER)
	_reply(MarketFixtures.state())
	assert_false(_modal.visible)
	assert_true(_popover.visible, "고른 행동 창이 남는다")


func test_서버가_접근을_끝내면_열지_않고_다시_누를_수_있다() -> void:
	for reason: String in ["cancelled", "blocked", "target_lost", "timeout", "combat"]:
		_click_at(_body(NPC_CELL))
		_walk_started()
		_walk_ended(reason)
		assert_false(_modal.opener.is_waiting(), reason)
	assert_eq(_count("market_open"), 5)
	_reply(MarketFixtures.state())
	assert_false(_modal.visible)


func test_다른_요청의_답으로는_열지_않는다() -> void:
	_click_at(_body(NPC_CELL))
	var other := MarketFixtures.state()
	other["seq"] = 9999
	_receive(other)
	assert_false(_modal.visible)
	assert_true(_modal.opener.is_waiting())


func test_탐험_화면이_가려지면_열지_않는다() -> void:
	_click_at(_body(NPC_CELL))
	_modal.set_gate(false)
	_reply(MarketFixtures.state())
	assert_false(_modal.visible)


func test_거절은_한_번_안내하고_시간이_지나도_알린다() -> void:
	_click_at(_body(NPC_CELL))
	_reply(MarketFixtures.rejection("market_open", 0, "SERVICE_UNAVAILABLE"))
	assert_false(_modal.visible)
	assert_eq(_notices, ["market.reject.service_unavailable"] as Array[String])
	assert_true(RejectionPolicy.handled_by_market("market_open", false), "공통 안내가 겹치지 않는다")
	_click_at(_body(NPC_CELL))
	_sender._process(ActionSender.RESPONSE_TIMEOUT)
	assert_false(_modal.opener.is_waiting())
	assert_eq(_notices.back(), MarketFlow.TIMEOUT_KEY)


func test_닫은_누르기가_이어져_다시_열리지_않는다() -> void:
	_click_at(_body(NPC_CELL))
	_reply(MarketFixtures.state())
	_modal.close()
	assert_true(_view.keys_enabled, "방 화면으로 돌아왔다")
	_click_at(_body(NPC_CELL), MOUSE_BUTTON_LEFT, true)
	assert_eq(_count("market_open"), 1, "닫기에 이어진 누르기")
	_now += MarketOpener.REOPEN_GUARD_MS
	_click_at(_body(NPC_CELL))
	assert_eq(_count("market_open"), 2, "다시 누르면 연다")


func test_기능이_없거나_경매인이_아니면_지금과_같다() -> void:
	var setups: Array[Dictionary] = [{"features": ["room_cells"], "auction_house": true},
		{"features": ["room_cells", "market"], "auction_house": false}]
	for setup: Dictionary in setups:
		_enter(Protocol.as_array(setup["features"]), Protocol.as_bool(setup["auction_house"]))
		_click_at(_body(NPC_CELL))
		assert_true(_popover.visible, str(setup))
		assert_eq(_popover._verb_list, ["talk", "examine", "attack"] as Array[String])
		_main._clear_selection()
		_press_row(NPC)
		assert_true(_popover.visible, "목록 행")
		_main._clear_selection()
	assert_eq(_count("market_open"), 0)
	assert_eq(_count("talk"), 0)


func test_다른_대상의_누르기는_그대로다() -> void:
	_click_at(_body(Vector2i(2, 5)))
	assert_eq(_popover.target_id(), RAIDER)
	assert_true(_popover.visible)
	_main._clear_selection()
	_press_row(RAIDER)
	assert_true(_popover.visible)
	assert_eq(_connection.sent.size(), 0)
