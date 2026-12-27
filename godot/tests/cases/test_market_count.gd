extends TestCase

## 경매장 둘러보기의 결과 수. 서버 `total` 은 등록 수이고 화면은 남의 개당 가격 등록을 종류마다 한 줄로
## 묶는다(itch v21: "10 results" 에 줄 9개). 한 쪽이면 보이는 줄 수를, 여러 쪽이면 등록 수라고 적는다.

const MAIN_SCENE := preload("res://scenes/main/main.tscn")
const WowCase := preload("res://tests/cases/test_market_wow.gd")

var _state: GameStateStore = null
var _translator: TranslatorService = null
var _dispatcher: Dispatcher = null
var _sender: ActionSender = null
var _connection: WowCase.FakeConnection = null
var _main: MainScreen = null
var _root: Node = null
var _modal: MarketScreen = null


func before_each() -> void:
	for node: Node in [_root, _main, _sender, _connection, _state, _translator]:
		if node != null:
			node.free()
	KeyBindings.ensure()
	_state = GameStateStore.new()
	_translator = TranslatorService.new()
	_translator.load_translations()
	_translator.set_locale("ko")
	_dispatcher = Dispatcher.new()
	_dispatcher.state = _state
	_connection = WowCase.FakeConnection.new()
	_sender = ActionSender.new()
	_sender.connection = _connection
	_sender.set_dispatcher(_dispatcher)
	_main = MAIN_SCENE.instantiate()
	_notify_ready(_main)
	_main.bind(_state, _translator, _sender)
	_root = Node.new()
	_modal = MarketEntry.create(_root)
	_notify_ready(_modal)
	var none: Array[Control] = []
	MarketEntry.wire(_modal, _main, _state, _translator, _sender, none, func(_k: String, _p: Dictionary) -> void: pass)
	_modal.set_gate(true)
	_feed({"type": "welcome", "protocol_version": 1, "channel": "game", "features": ["room_cells", "market"]})
	_state.apply_inventory(MarketFixtures.inventory())
	_modal.open(MarketFixtures.NPC, "")
	_answer(MarketFixtures.state(true, true, true, null, WowCase.ALL))


func _notify_ready(node: Node) -> void:
	for child: Node in node.get_children():
		_notify_ready(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)


func _feed(payload: Dictionary) -> void:
	_dispatcher.handle_frame(JSON.stringify(payload))


func _answer(payload: Dictionary) -> void:
	var reply := payload.duplicate()
	reply["seq"] = int(_connection.sent[_connection.sent.size() - 1].get("seq"))
	_feed(reply)


func _browse() -> MarketBrowse:
	return _modal.get_node("%BrowsePage")


func _count_text() -> String:
	var label: Label = _browse().get("_count")
	return label.text


func _row_count() -> int:
	var list: Control = _browse().get("_list")
	return list.get_child_count()


func test_한_쪽이면_묶은_뒤_보이는_줄_수를_적는다() -> void:
	# 발톱 개당 가격 등록 둘이 한 줄, 검 한 줄. 등록은 셋이다
	_answer(MarketFixtures.unit_results())
	assert_eq(_row_count(), 2)
	assert_eq(_count_text(), "검색 결과 2건")
	_translator.set_locale("en")
	assert_eq(_count_text(), "2 results")


func test_묶을_것이_없으면_등록_수와_줄_수가_같다() -> void:
	var results := MarketFixtures.results()
	_answer(results)
	var shown := _row_count()
	assert_eq(shown, Protocol.as_array(results.get("listings")).size())
	assert_eq(_count_text(), "검색 결과 %d건" % shown)


func test_여러_쪽이면_서버의_등록_수라고_적는다() -> void:
	var results := MarketFixtures.unit_results()
	results["total"] = 45
	_answer(results)
	assert_eq(_row_count(), 2, "이 쪽의 줄")
	assert_eq(_count_text(), "등록 45건")
	_translator.set_locale("en")
	assert_eq(_count_text(), "45 listings")
