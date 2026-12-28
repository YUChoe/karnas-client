extends TestCase

## 경매장의 패드 조작(게임패드 5단계): 탭, 줄·상세, 쪽, 거르기·검색 칸, 확인 창의 처음 포커스,
## 다시 그려도 같은 경매에 남기, 사라진 경매 뒤 A 막기, 전투·대화로 닫힘. 치장 상점 확인 창 문구.

const MAIN_SCENE := preload("res://scenes/main/main.tscn")
const SHOP_SCENE := preload("res://scenes/shop/shop.tscn")
const ScreenCase := preload("res://tests/cases/test_market_screen.gd")
const COMBAT_START := {"combat_id": "c-test", "is_over": false, "round": 1, "combatants": []}

var _state: GameStateStore = null
var _translator: TranslatorService = null
var _dispatcher: Dispatcher = null
var _sender: ActionSender = null
var _connection: ScreenCase.FakeConnection = null
var _main: MainScreen = null
var _root: Node = null
var _modal: MarketScreen = null
var _pad: MarketPad = null
var _now := 1000


func before_each() -> void:
	for node: Node in [_root, _main, _sender, _connection, _state, _translator]:
		if node != null:
			node.free()
	KeyBindings.ensure()
	PadInput.using_pad = true
	_now = 1000
	_state = GameStateStore.new()
	_translator = TranslatorService.new()
	_translator.load_translations()
	_translator.set_locale("ko")
	_dispatcher = Dispatcher.new()
	_dispatcher.state = _state
	_connection = ScreenCase.FakeConnection.new()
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
	_pad = _modal.get_node("MarketPad") as MarketPad
	_pad.keeper.now_ms = func() -> int: return _now
	_feed({"type": "welcome", "protocol_version": 1, "channel": "game", "features": ["room_cells", "market"]})
	_state.apply_inventory(MarketFixtures.inventory())


func _notify_ready(node: Node) -> void:
	for child: Node in node.get_children():
		_notify_ready(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)


func _feed(payload: Dictionary) -> void:
	_dispatcher.handle_frame(JSON.stringify(payload))


func _answer(payload: Dictionary) -> void:
	var reply := payload.duplicate()
	reply["seq"] = Protocol.as_int(_connection.sent[_connection.sent.size() - 1].get("seq"))
	_feed(reply)


func _opened() -> void:
	(_main.get_node("%ActionPopover") as ActionPopover).market_requested.emit(MarketFixtures.NPC)
	_answer(MarketFixtures.state(true))
	_answer(MarketFixtures.results())
	_pad.keeper.tick()


func _verbs() -> Array[String]:
	var verbs: Array[String] = []
	for frame: Dictionary in _connection.sent:
		verbs.append(Protocol.as_string(frame.get("verb")))
	return verbs


func _button(index: JoyButton) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = index
	event.pressed = true
	return event


func _trigger(axis: JoyAxis) -> InputEventJoypadMotion:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = 1.0
	return event


func _key() -> String:
	var focus := _pad.keeper.current_focus()
	return "" if focus == null else str(focus.get_meta("pad_key", ""))


## 줄에서 A: 단추가 눌린 것처럼 고르고 상세가 오면 상세의 첫 칸으로.
func _press_row(id: String) -> void:
	_pad.keeper.focus_to(_pad.keeper.find_key(MarketPad.ROW + id))
	_now += FocusKeeper.GUARD_MS
	assert_false(_pad.handle(_button(JOY_BUTTON_A)), "줄의 A 는 단추가 받는다")
	(_pad.keeper.find_key(MarketPad.ROW + id) as Button).pressed.emit()
	_answer(MarketFixtures.detail())
	_pad.tick()


func test_처음_포커스는_둘러보기_첫_줄이다() -> void:
	_opened()
	assert_eq(_key(), MarketPad.ROW + MarketFixtures.SWORD)
	PadInput.using_pad = false


func test_LB_RB_는_탭을_넘긴다() -> void:
	_opened()
	assert_true(_pad.keeper.handle_action(_button(JOY_BUTTON_RIGHT_SHOULDER)))
	assert_eq(_modal.current_tab(), MarketScreen.Tab.SELL)
	assert_true(_key().begins_with(MarketPad.SELL), "팔기의 첫 물건")
	_pad.keeper.handle_action(_button(JOY_BUTTON_RIGHT_SHOULDER))
	assert_eq(_modal.current_tab(), MarketScreen.Tab.MINE)
	_pad.keeper.handle_action(_button(JOY_BUTTON_RIGHT_SHOULDER))
	assert_eq(_modal.current_tab(), MarketScreen.Tab.BROWSE)
	_pad.keeper.handle_action(_button(JOY_BUTTON_LEFT_SHOULDER))
	assert_eq(_modal.current_tab(), MarketScreen.Tab.MINE)
	PadInput.using_pad = false


func test_줄에서_A_는_상세를_열고_첫_칸으로_B_는_줄로() -> void:
	_opened()
	_press_row(MarketFixtures.SWORD)
	assert_eq(_verbs().back(), "market_detail")
	assert_true(_key().begins_with(MarketPad.action_key(MarketFixtures.SWORD, "")), "상세의 구매 단추")
	assert_true(_pad.handle(_button(JOY_BUTTON_B)))
	assert_eq(_key(), MarketPad.ROW + MarketFixtures.SWORD)
	PadInput.using_pad = false


func test_구매는_확인_창을_거치고_처음_포커스는_취소다() -> void:
	_opened()
	_press_row(MarketFixtures.SWORD)
	var buy := _pad.keeper.current_focus() as Button
	buy.pressed.emit()
	assert_eq(_modal.overlay().mode(), MarketOverlay.Mode.CONFIRM)
	assert_false(_verbs().has("market_buy"), "확인 전에는 보내지 않는다")
	assert_eq(_pad.first_control(), _modal.get_node("%OverlayCancel"), "패드는 [취소]가 처음")
	(_modal.get_node("%OverlayCancel") as Button).pressed.emit()
	assert_false(_verbs().has("market_buy"))
	PadInput.using_pad = false


func test_X_는_거르기_Y_는_검색_칸_LT_RT_는_쪽이다() -> void:
	_opened()
	_pad.keeper.handle_action(_button(JOY_BUTTON_X))
	assert_eq(_pad.keeper.current_focus(), (_modal.get_node("%BrowsePage") as MarketBrowse).pad_filters())
	_pad.keeper.handle_action(_button(JOY_BUTTON_Y))
	assert_eq(_pad.keeper.current_focus(), _modal.get_node("%SearchEdit"))
	var before := _verbs().size()
	_pad.keeper.handle_action(_trigger(JOY_AXIS_TRIGGER_RIGHT))
	assert_eq(_verbs().size(), before, "한 쪽뿐이면 넘기지 않는다")
	var many := MarketFixtures.results()
	many["total"] = 45
	_answer(many)
	_pad.keeper.handle_action(_trigger(JOY_AXIS_TRIGGER_RIGHT))
	assert_eq(_verbs().back(), "market_search")
	assert_eq(Protocol.as_int(Protocol.as_dict(_connection.sent[_connection.sent.size() - 1].get("params")).get("page")), 2)
	PadInput.using_pad = false


func test_목록을_다시_받아도_같은_경매에_남는다() -> void:
	_opened()
	_pad.keeper.focus_to(_pad.keeper.find_key(MarketPad.ROW + MarketFixtures.CAP))
	_now += FocusKeeper.GUARD_MS
	_answer(MarketFixtures.results())
	_pad.keeper.tick()
	assert_eq(_key(), MarketPad.ROW + MarketFixtures.CAP)
	PadInput.using_pad = false


func test_경매가_사라지면_가까운_줄로_가고_A_를_잠시_막는다() -> void:
	_opened()
	_press_row(MarketFixtures.SWORD)
	_now += FocusKeeper.GUARD_MS
	var fewer := MarketFixtures.results()
	var listings := Protocol.as_array(fewer.get("listings"))
	listings.remove_at(0)
	fewer["listings"] = listings
	fewer["total"] = 2
	_answer(fewer)
	_pad.keeper.tick()
	assert_true(_key().begins_with(MarketPad.ROW), "사라진 경매의 구매 단추 대신 줄로")
	assert_false(_key().begins_with("act"), "다른 경매의 구매로 가지 않는다")
	assert_true(_pad.keeper.guarded(), "연달아 누른 A 가 다른 경매를 고르지 않는다")
	PadInput.using_pad = false


func test_전투가_시작되면_확인_창을_누르지_않고_닫는다() -> void:
	_opened()
	_press_row(MarketFixtures.SWORD)
	(_pad.keeper.current_focus() as Button).pressed.emit()
	assert_true(_modal.overlay().is_active())
	_state.apply_combat_state(COMBAT_START)
	assert_false(_modal.visible)
	assert_false(_modal.overlay().is_active())
	assert_false(_verbs().has("market_buy"))
	PadInput.using_pad = false


func test_치장_상점_확인_창_단추는_번역된다() -> void:
	var shop: ShopScreen = SHOP_SCENE.instantiate()
	_root.add_child(shop)
	_notify_ready(shop)
	shop.bind(_state, _translator, ClientConfig.new())
	shop._ask_buy({"id": "s1", "name": {"en": "Ember", "ko": "잉걸불"}, "price": 300})
	var confirm: ConfirmationDialog = null
	for node: Node in shop.find_children("*", "ConfirmationDialog", true, false):
		confirm = node as ConfirmationDialog
	assert_eq(confirm.ok_button_text, "확인")
	assert_eq(confirm.cancel_button_text, "취소")
	PadInput.using_pad = false
