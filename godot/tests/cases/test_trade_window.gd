extends TestCase

## 상인과의 거래 창(item 322). [거래] 로 열고, 사고팔고, 거절과 서버가 닫는 것을 다룬다.

const MAIN_SCENE := preload("res://scenes/main/main.tscn")
const ExploreCase := preload("res://tests/cases/test_explore_layout.gd")
const NPC := TradeFixtures.NPC

var _state: GameStateStore = null
var _translator: TranslatorService = null
var _sender: ActionSender = null
var _connection: ExploreCase.FakeConnection = null
var _dispatcher: Dispatcher = null
var _main: MainScreen = null
var _root: Node = null
var _modal: TradeScreen = null
var _pad: TradePad = null
var _notices: Array[String] = []


func before_each() -> void:
	_drop()
	KeyBindings.ensure()
	PadInput.using_pad = false
	_state = GameStateStore.new()
	_dispatcher = Dispatcher.new()
	_dispatcher.state = _state
	_translator = TranslatorService.new()
	_translator.load_translations()
	_translator.set_locale("en")
	_connection = ExploreCase.FakeConnection.new()
	_sender = ActionSender.new()
	_sender.connection = _connection
	_sender.set_dispatcher(_dispatcher)
	_main = MAIN_SCENE.instantiate()
	_ready_nodes(_main)
	_main.bind(_state, _translator, _sender)
	_root = Node.new()
	_modal = TradeEntry.create(_root)
	_ready_nodes(_modal)
	_notices = []
	var none: Array[Control] = []
	TradeEntry.wire(_modal, _main, _state, _translator, _sender, none,
		func(key: String, _params: Dictionary) -> void: _notices.append(key))
	_pad = _modal.get_node("TradePad")
	_modal.set_gate(true)
	_modal.opener.now_ms = func() -> int: return 100000
	_state.authenticated = true
	_receive({"type": "welcome", "features": ["trade"]})
	_state.entities[NPC] = {"id": NPC, "kind": "monster", "name": TradeFixtures.NAME, "merchant": true, "is_alive": true}
	_state.player = {"id": "me", "base_stats": {"strength": 5}}
	_receive(TradeFixtures.inventory())


func _drop() -> void:
	PadInput.using_pad = false
	for node: Node in [_root, _main, _sender, _connection, _state, _translator]:
		if node != null:
			node.free()
	_root = null


func _ready_nodes(node: Node) -> void:
	for child: Node in node.get_children():
		_ready_nodes(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)


func _receive(payload: Dictionary) -> void:
	_dispatcher.handle_frame(JSON.stringify(payload))


## 그 verb 로 마지막에 보낸 것
func _sent(verb: String) -> Dictionary:
	var found := {}
	for sent: Dictionary in _connection.sent:
		if sent.get("verb") == verb:
			found = sent
	return found


func _count(verb: String) -> int:
	var count := 0
	for sent: Dictionary in _connection.sent:
		count += 1 if sent.get("verb") == verb else 0
	return count


func _reply(verb: String, payload: Dictionary) -> void:
	_receive(payload.merged({"seq": _sent(verb).get("seq")}))


func _open(extra: Dictionary = {}) -> void:
	(_main.get_node("%ActionPopover") as ActionPopover).trade_requested.emit(NPC)
	_reply("trade_open", TradeFixtures.state(4, extra))


func _stock(row: String) -> Dictionary:
	for lot: Dictionary in _modal.stock().shown_lots():
		if lot["key"] == row:
			return lot
	return {}


func _bag(key: String) -> Dictionary:
	for lot: Dictionary in _modal.bag().shown_lots():
		if lot["key"] == key:
			return lot
	return {}


func _go() -> Button:
	return _modal.deal().go_button()


func _notice() -> String:
	return (_modal.get_node("%TradeNotice") as Label).text


func _key(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	return event


func _button(index: JoyButton) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = index
	event.pressed = true
	return event


# 여닫기 ------------------------------------------------------------------------

func test_opens_when_the_answer_comes() -> void:
	(_main.get_node("%ActionPopover") as ActionPopover).trade_requested.emit(NPC)
	assert_eq(_sent("trade_open").get("target"), NPC)
	assert_false(_modal.visible, "곁에 닿아 답이 와야 연다")
	_reply("trade_open", {"type": "approach", "verb": "trade_open", "target": NPC, "state": "started", "goal": [5, 5]})
	assert_false(_modal.visible)
	_reply("trade_open", TradeFixtures.state())
	assert_true(_modal.visible)
	assert_eq((_modal.get_node("%MerchantName") as Label).text, "Thorin")
	assert_eq(_modal.stock().shown_lots().size(), 3)
	assert_eq(_modal.bag().shown_lots().size(), 4)


func test_declares_the_feature_only_when_the_server_has_it() -> void:
	assert_true(_state.login_features().has("trade"))
	_receive({"type": "welcome", "features": ["market"]})
	assert_false(_state.login_features().has("trade"))
	assert_false(_modal.can_open())


func test_closing_tells_the_server_once() -> void:
	_open()
	_modal.close()
	assert_eq(_count("trade_close"), 1)
	_reply("trade_close", {"type": "trade_closed", "npc": NPC, "reason": "closed"})
	assert_eq(_count("trade_close"), 1)
	assert_eq(_notices, [] as Array[String])


func test_server_closes_with_a_notice() -> void:
	_open()
	_receive({"type": "trade_closed", "npc": NPC, "reason": "combat"})
	assert_false(_modal.visible)
	assert_eq(_notices, ["ui.trade.closed.combat"] as Array[String])
	assert_eq(_count("trade_close"), 0, "서버가 닫은 것은 알리지 않는다")
	for reason: String in ["npc_gone", "refused", "moved", "dialogue"]:
		_notices.clear()
		_open()
		_receive({"type": "trade_closed", "npc": NPC, "reason": reason})
		assert_false(_modal.visible, reason)
		assert_eq(_notices, ["ui.trade.closed." + reason] as Array[String])


func test_combat_closes_the_window() -> void:
	_open()
	_receive({"type": "combat_state", "combat_id": "c", "is_over": false, "combatants": []})
	assert_false(_modal.visible)
	_receive({"type": "trade_closed", "npc": NPC, "reason": "combat"})
	assert_eq(_notices, ["ui.trade.closed.combat"] as Array[String], "창이 먼저 닫혀도 까닭은 알린다")
	assert_eq(_count("trade_close"), 0, "서버가 까닭과 함께 닫게 둔다")


# 사고팔기 -----------------------------------------------------------------------

func test_buy_and_wait_for_the_new_state() -> void:
	_open()
	_modal.select(_stock("r2"))
	_modal.deal().set_quantity(2)
	assert_eq(_go().text, "Buy ×2 for 30")
	_go().pressed.emit()
	assert_eq(_sent("trade_buy").get("params"), {"quantity": 2, "unit_price": 15, "revision": 4, "row": "r2"})
	assert_eq(_sent("trade_buy").get("target"), NPC)
	assert_true(_go().disabled, "답이 올 때까지 끈다")
	_modal.quick(_stock("r2"), false)
	assert_eq(_count("trade_buy"), 1, "기다리는 동안 다시 보내지 않는다")
	_reply("trade_buy", TradeFixtures.result("buy", "Club", 2, 30))
	assert_true(_modal.is_busy(), "새 상태가 올 때까지 기다린다")
	_receive({"type": "event", "category": "item", "message": {"key": "shop.quality_revealed",
		"params": {"item": {"en": "Club", "ko": "곤봉"}, "quality": {"key": "item.quality.4"}}}})
	_receive(TradeFixtures.state(5, {"silver": 110}))
	assert_false(_modal.is_busy())
	assert_true(_notice().begins_with("Bought Club ×2 for 30 silver.  "), _notice())
	assert_eq((_modal.get_node("%MySilver") as Label).text, "Silver 110")
	assert_eq(_modal.key(), "r2", "같은 줄이 그대로 골라져 있다")


func test_sell_ten_from_a_stack() -> void:
	_open()
	_modal.select(_bag("goblin_claw"))
	_modal.deal().set_quantity(10)
	_go().pressed.emit()
	assert_eq(_sent("trade_sell").get("params"), {"quantity": 10, "unit_price": 1, "revision": 4, "ids": ["c1"]})


func test_right_click_trades_one_and_shift_all() -> void:
	_open()
	_modal.quick(_bag("health_potion"), true)
	assert_eq(Protocol.as_dict(_sent("trade_sell").get("params")).get("quantity"), 3)
	_reply("trade_sell", TradeFixtures.result("sell", "Health Potion", 3, 12))
	_receive(TradeFixtures.state(5))
	_modal.quick(_bag("health_potion"), false)
	assert_eq(Protocol.as_dict(_sent("trade_sell").get("params")).get("quantity"), 1)


func test_precious_item_asks_first() -> void:
	_open()
	_modal.quick(_bag("club#4"), false)
	assert_eq(_count("trade_sell"), 0, "오른쪽 단추로 팔 때도 묻는다")
	assert_true(_modal.confirm_dialog().dialog_text.contains("for 12 silver"), _modal.confirm_dialog().dialog_text)
	_modal.confirm_dialog().canceled.emit()
	_modal.confirm_dialog().confirmed.emit()
	assert_eq(_count("trade_sell"), 0, "취소한 것은 팔지 않는다")
	_modal.select(_bag("club#4"))
	_go().pressed.emit()
	_modal.confirm_dialog().confirmed.emit()
	assert_eq(_count("trade_sell"), 1)


func test_buying_never_asks() -> void:
	_open()
	_modal.quick(_stock("r1"), false)
	assert_eq(_count("trade_buy"), 1)


func test_blocked_trade_says_why() -> void:
	_open()
	_modal.select(_stock("r1"))
	assert_true(_modal.deal().message().contains("not strong enough"), _modal.deal().message())
	assert_false(_go().disabled, "힘이 모자라도 살 수 있다")
	_modal.deal().set_quantity(2)
	assert_eq(_modal.deal().message(), "You are 20 silver short.")
	assert_true(_go().disabled)
	_modal.quick(_stock("r3"), false)
	assert_eq(_notice(), "You can't carry that much more.")
	_modal.select(_bag("old_letter"))
	assert_eq(_go().text, "Can't sell")
	assert_eq(_count("trade_buy") + _count("trade_sell"), 0)


func test_worn_item_must_come_off_first() -> void:
	_open()
	_modal.select_worn("w1")
	assert_eq(_modal.deal().message(), "Unequip it first to sell it.")
	assert_false(_go().visible)
	_modal.deal().gear_button().pressed.emit()
	assert_eq(_sent("unequip").get("target"), "w1")
	var items := TradeFixtures.inventory()
	Protocol.as_dict(Protocol.as_array(items["items"])[0])["is_equipped"] = false
	items["equipped"] = {}
	_receive(items)
	_receive(TradeFixtures.state(4, {"offers": {"w1": {"price": 9}}}))
	assert_eq(_modal.side(), TradeRules.BAG, "벗은 것을 이어서 고르고 있다")
	assert_eq(_go().text, "Sell for 9")


func test_rejection_frees_the_button() -> void:
	_open()
	_modal.quick(_stock("r2"), false)
	_receive(TradeFixtures.state(5))
	assert_true(_modal.is_busy(), "거절 앞의 상태만으로는 풀지 않는다")
	_reply("trade_buy", TradeFixtures.rejected("trade_buy", "TRADE_STALE"))
	assert_false(_modal.is_busy())
	assert_true(_modal.visible)
	assert_eq(_notice(), "The list has changed. Look it over and try again.")


func test_wrong_state_closes() -> void:
	_open()
	_modal.quick(_stock("r2"), false)
	_reply("trade_buy", {"type": "action_rejected", "verb": "trade_buy", "reason_code": "WRONG_STATE"})
	assert_false(_modal.visible)
	assert_eq(_count("trade_close"), 0)
	assert_eq(_notices.size(), 1)


func test_error_frees_the_button() -> void:
	_open()
	_modal.quick(_stock("r2"), false)
	_reply("trade_buy", {"type": "error", "reason_code": "INTERNAL_ERROR", "detail": "x"})
	assert_false(_modal.is_busy())
	assert_eq(_notice(), "The trade did not go through.")


func test_buy_only_merchant_shows_the_total_sold() -> void:
	_open({"mode": "buy_only", "npc_silver": null, "stock": []})
	assert_eq((_modal.get_node("%MerchantSilver") as Label).text, "Silver: no limit")
	_modal.quick(_bag("health_potion"), true)
	_reply("trade_sell", TradeFixtures.result("sell", "Health Potion", 3, 12))
	_receive(TradeFixtures.state(5, {"mode": "buy_only", "npc_silver": null, "stock": []}))
	var texts := ""
	for label: Node in _modal.stock().find_children("*", "Label", true, false):
		texts += (label as Label).text + "\n"
	assert_true(texts.contains("Sold so far: 12 silver"), texts)


func test_touch_targets_are_44_pixels_at_ipad_width() -> void:
	for button: Node in _modal.deal().find_children("*", "Button", true, false):
		assert_true((button as Button).custom_minimum_size.y * 1024.0 / 1280.0 >= 44.0)
		assert_true((button as Button).custom_minimum_size.x * 1024.0 / 1280.0 >= 44.0)
	assert_true(_modal.confirm_dialog().get_theme_constant("buttons_min_height") * 1024.0 / 1280.0 >= 44.0)


# 키보드와 패드 -------------------------------------------------------------------

func test_keyboard_picks_and_switches_side() -> void:
	_open()
	_pad.handle(_key(KEY_DOWN))
	assert_eq(_modal.key(), "r1")
	_pad.handle(_key(KEY_DOWN))
	assert_eq(_modal.key(), "r2")
	_pad.handle(_key(KEY_TAB))
	assert_eq([_modal.side(), _modal.key()], [TradeRules.BAG, "goblin_claw"])
	_pad.handle(_key(KEY_RIGHT))
	assert_eq(_modal.key(), "health_potion")


func test_keyboard_escape_closes_even_on_the_button() -> void:
	_open()
	_modal.select(_bag("goblin_claw"))
	_pad.keeper.focus_to(_go())
	assert_false(_pad.handle(_key(KEY_ESCAPE)), "단추를 누른 뒤에도 Esc 한 번에 창이 닫히게 맡지 않는다")


func test_pad_a_goes_to_the_button_then_changes_quantity() -> void:
	_open()
	PadInput.using_pad = true
	var now := [1000]
	_pad.keeper.now_ms = func() -> int: return now[0]
	_pad.keeper.tick()
	assert_eq(str(_pad.keeper.current_focus().get_meta("pad_key")), "stock:r1")
	_pad.keeper.focus_to(_pad.keeper.find_key("bag:goblin_claw"))
	assert_false(_pad.handle(_button(JOY_BUTTON_A)), "옮긴 직후의 A 는 받지 않는다")
	now[0] = 2000
	assert_true(_pad.handle(_button(JOY_BUTTON_A)))
	assert_eq(_modal.key(), "goblin_claw")
	assert_eq(_pad.keeper.current_focus(), _go() as Control)
	_pad.handle(_button(JOY_BUTTON_DPAD_RIGHT))
	assert_eq(_modal.deal().quantity, 2)
	assert_true(_pad.handle(_button(JOY_BUTTON_B)), "B 는 고른 칸으로")
	assert_eq(str(_pad.keeper.current_focus().get_meta("pad_key")), "bag:goblin_claw")
	assert_true(_modal.visible)
	PadInput.using_pad = false


func test_pad_x_trades_one() -> void:
	_open()
	PadInput.using_pad = true
	_pad.keeper.focus_to(_pad.keeper.find_key("bag:health_potion"))
	_pad.keeper.handle_action(_button(JOY_BUTTON_X))
	assert_eq(Protocol.as_dict(_sent("trade_sell").get("params")).get("quantity"), 1)
	_pad.keeper.handle_action(_button(JOY_BUTTON_LEFT_SHOULDER))
	assert_true(str(_pad.keeper.current_focus().get_meta("pad_key")).begins_with("bag:"), "상인 쪽에서 내 쪽으로 넘긴다")
	PadInput.using_pad = false
