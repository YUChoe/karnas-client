extends TestCase

## 같은 종류를 따로 가진 것을 모아 개당 가격으로 올리기와 수령함 묶음 받기. 계약 예시 모양의 가짜 메시지를 쓴다.
## 실서버 확인은 따로 한다(PR 설명).

const MAIN_SCENE := preload("res://scenes/main/main.tscn")
const CAPS: Array = ["units", "price", "favorites", "filters"]


class FakeConnection extends Connection:
	var sent: Array[Dictionary] = []
	var counter := 0

	func next_seq() -> int:
		counter += 1
		return counter

	func send(payload: Dictionary) -> bool:
		sent.append(payload)
		return true


var _state: GameStateStore = null
var _translator: TranslatorService = null
var _dispatcher: Dispatcher = null
var _sender: ActionSender = null
var _connection: FakeConnection = null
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
	_connection = FakeConnection.new()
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


func _notify_ready(node: Node) -> void:
	for child: Node in node.get_children():
		_notify_ready(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)


func _feed(payload: Dictionary) -> void:
	_dispatcher.handle_frame(JSON.stringify(payload))


func _last() -> Dictionary:
	return _connection.sent[_connection.sent.size() - 1]


func _params() -> Dictionary:
	return Protocol.as_dict(_last().get("params"))


func _answer(payload: Dictionary) -> void:
	var reply := payload.duplicate()
	reply["seq"] = int(_last().get("seq"))
	_feed(reply)


func _verbs() -> Array[String]:
	var verbs: Array[String] = []
	for frame: Dictionary in _connection.sent:
		verbs.append(Protocol.as_string(frame.get("verb")))
	return verbs


func _potion(id: String) -> Dictionary:
	return {"id": id, "template_id": "health_potion", "sprite": "object/health_potion",
		"name": {"en": "Health Potion", "ko": "체력 물약"}, "quality": 3, "stack_count": 1}


func _inventory(potions: int) -> void:
	var items: Array = []
	for index: int in range(potions):
		items.append(_potion("potion-%d" % (index + 1)))
	items.append({"id": "sword-1", "template_id": "guard_sword", "sprite": "object/guard_sword",
		"name": {"en": "Guard's Sword", "ko": "경비병의 검"}, "quality": 4, "stack_count": 1})
	_state.apply_inventory({"type": "inventory", "items": items})


func _sellable(potions: int, unit_max: Variant) -> Array:
	var rows: Array = []
	for index: int in range(potions):
		rows.append({"object_id": "potion-%d" % (index + 1), "reject": null, "unit_max": unit_max})
	rows.append({"object_id": "sword-1", "reject": null, "unit_max": null})
	return rows


## 물약 `potions` 개를 따로 가진 채 팔기 탭을 연다
func _sell_ready(potions: int = 4, caps: Array = CAPS) -> MarketSell:
	_inventory(potions)
	_modal.open(MarketFixtures.NPC, "")
	_answer(MarketFixtures.state(true, true, true, null, caps, []))
	_answer(MarketFixtures.results())
	_modal.show_tab(MarketScreen.Tab.SELL)
	var mine := MarketFixtures.mine()
	mine["sellable"] = _sellable(potions, potions)
	_answer(mine)
	return _modal.get_node("%SellPage")


func _mode_button(sell: Node, mode: String) -> Button:
	var buttons := Protocol.as_dict(sell.get("_mode_buttons"))
	var button: Button = buttons[mode]
	return button


func _choose_mode(sell: Node, mode: String) -> void:
	var button := _mode_button(sell, mode)
	button.button_pressed = true
	button.pressed.emit()


func _spin_of(node: Node, field: String) -> SpinBox:
	var spin: SpinBox = node.get(field)
	return spin


func _row_visible(spin: SpinBox) -> bool:
	var row: Control = spin.get_parent()
	return row.visible


func _label_of(node: Node, field: String) -> Label:
	var label: Label = node.get(field)
	return label


# 개당 가격 팔기

func test_unit_max_가_정수면_개당_가격을_내놓고_수량_상한은_방식마다_다르다() -> void:
	var sell := _sell_ready()
	sell.select("potion-1")
	var quantity := _spin_of(sell, "_quantity")
	assert_true(_mode_button(sell, "unit").visible, "한 행이 하나여도 모아 올릴 수 있으면 보인다")
	assert_eq(int(quantity.value), 1, "처음 값은 고른 행의 수량")
	assert_eq(int(quantity.max_value), 1, "고정가는 고른 행까지")
	assert_false(_row_visible(quantity), "올릴 수가 하나뿐이면 수량 칸이 없다")
	_choose_mode(sell, "unit")
	assert_eq(int(quantity.max_value), 4, "개당 가격은 모두 올릴 수 있는 수까지")
	assert_eq(int(quantity.value), 1)
	assert_true(_row_visible(quantity))
	assert_contains(_label_of(sell, "_quantity_hint").text, "4개")
	_choose_mode(sell, "fixed")
	assert_eq(int(quantity.max_value), 1, "방식을 바꾸면 상한이 돌아온다")
	assert_false(_label_of(sell, "_quantity_hint").visible)


func test_모아서_개당_가격으로_올리면_수량과_행을_보낸다() -> void:
	var sell := _sell_ready()
	sell.select("potion-1")
	_choose_mode(sell, "unit")
	_spin_of(sell, "_quantity").value = 4
	_spin_of(sell, "_price").value = 3
	var post: Button = sell.get("_post")
	post.pressed.emit()
	var ok: Button = _modal.get_node("%OverlayOk")
	ok.pressed.emit()
	assert_eq(_last().get("verb"), "market_post")
	assert_eq(_params(), {"object_id": "potion-1", "mode": "unit", "unit_price": 3, "quantity": 4})


func test_unit_max_가_없으면_개당_가격을_내놓지_않는다() -> void:
	var sell := _sell_ready()
	sell.select("sword-1")
	assert_false(_mode_button(sell, "unit").visible, "장비는 null")


func test_unit_max_필드가_없는_서버는_행_수량만_본다() -> void:
	_inventory(0)
	_state.apply_inventory({"type": "inventory", "items": [
		{"id": "claw-1", "template_id": "goblin_claw", "sprite": "object/goblin_claw",
			"name": {"en": "Goblin Claw", "ko": "고블린 발톱"}, "quality": 3, "stack_count": 12},
		_potion("potion-1")]})
	_modal.open(MarketFixtures.NPC, "")
	_answer(MarketFixtures.state(true, true, true, null, CAPS, []))
	_answer(MarketFixtures.results())
	_modal.show_tab(MarketScreen.Tab.SELL)
	var mine := MarketFixtures.mine()
	mine["sellable"] = [{"object_id": "claw-1", "reject": null}, {"object_id": "potion-1", "reject": null}]
	_answer(mine)
	var sell: MarketSell = _modal.get_node("%SellPage")
	sell.select("claw-1")
	assert_true(_mode_button(sell, "unit").visible)
	_choose_mode(sell, "unit")
	assert_eq(int(_spin_of(sell, "_quantity").max_value), 12)
	sell.select("potion-1")
	assert_false(_mode_button(sell, "unit").visible, "하나뿐인 행은 이전처럼 숨는다")


func test_소지품이_바뀌면_내_목록을_다시_받아_상한을_맞춘다() -> void:
	var sell := _sell_ready()
	sell.select("potion-1")
	_choose_mode(sell, "unit")
	assert_eq(int(_spin_of(sell, "_quantity").max_value), 4)
	_inventory(3)
	assert_eq(_last().get("verb"), "market_mine", "물약을 쓰면 unit_max 를 새로 받는다")
	var mine := MarketFixtures.mine()
	mine["sellable"] = _sellable(3, 3)
	_answer(mine)
	assert_eq(int(_spin_of(sell, "_quantity").max_value), 3)


func test_모을_수_없다는_거절은_모을_수_있는_수를_안내한다() -> void:
	var sell := _sell_ready()
	sell.select("potion-1")
	_choose_mode(sell, "unit")
	var post: Button = sell.get("_post")
	post.pressed.emit()
	var ok: Button = _modal.get_node("%OverlayOk")
	ok.pressed.emit()
	_answer(MarketFixtures.rejection("market_post", 0, "INSUFFICIENT_QUANTITY", {"available": 3}))
	assert_contains(_modal.notice_text(), "3개")
	assert_eq(_last().get("verb"), "market_mine", "남은 수를 다시 받는다")


func test_장비는_개당_가격으로_올릴_수_없다는_안내를_한다() -> void:
	var sell := _sell_ready()
	sell.select("potion-1")
	_choose_mode(sell, "unit")
	var post: Button = sell.get("_post")
	post.pressed.emit()
	var ok: Button = _modal.get_node("%OverlayOk")
	ok.pressed.emit()
	_answer(MarketFixtures.rejection("market_post", 0, "WRONG_MODE", {"reason": "not_stackable"}))
	assert_contains(_modal.notice_text(), "장비는 개당 가격으로 올릴 수 없습니다")


# 수령함 묶음

func _claims_mine(count: int) -> Dictionary:
	var mine := MarketFixtures.mine()
	var claims: Array = []
	for index: int in range(count):
		claims.append({"object_id": "claim-%d" % (index + 1), "name": {"en": "Health Potion", "ko": "체력 물약"},
			"template_id": "health_potion", "quality": 3, "quantity": 1, "weight": 0.5})
	claims.append({"object_id": "cap-1", "name": {"en": "Iron Cap", "ko": "철 모자"}, "template_id": "iron_cap",
		"quality": 2, "quantity": 1, "weight": 1.0})
	mine["claims"] = claims
	return mine


func _mine_ready(count: int) -> MarketMine:
	_inventory(0)
	_modal.open(MarketFixtures.NPC, "")
	_answer(MarketFixtures.state(true, true, true, null, CAPS, []))
	_answer(MarketFixtures.results())
	_modal.show_tab(MarketScreen.Tab.MINE)
	_answer(_claims_mine(count))
	return _modal.get_node("%MinePage")


func _claim_buttons(mine: MarketMine) -> Array[Button]:
	var buttons: Array[Button] = []
	buttons.assign(mine.get("_buttons"))
	# 취소 둘 뒤가 수령이다
	return buttons.slice(2)


func test_같은_물건의_수령_행은_한_줄로_묶어_수량을_보인다() -> void:
	var mine := _mine_ready(3)
	assert_eq(_claim_buttons(mine).size(), 2, "물약 한 줄과 철 모자 한 줄")
	assert_true(_texts(mine).has("체력 물약 ×3"))


func test_묶음_받기는_행마다_차례로_보내고_끝에서_한_번_다시_받는다() -> void:
	var mine := _mine_ready(3)
	var before := _connection.sent.size()
	_claim_buttons(mine)[0].pressed.emit()
	assert_eq(_connection.sent.size(), before + 1, "첫 행만 보낸다")
	assert_eq(_params(), {"object_id": "claim-1"})
	_answer({"type": "market_result", "verb": "market_claim", "claimed": {"object_id": "claim-1", "quantity": 1}})
	assert_eq(_params(), {"object_id": "claim-2"}, "응답이 오면 다음 행")
	_answer({"type": "market_result", "verb": "market_claim", "claimed": {"object_id": "claim-2", "quantity": 1}})
	assert_eq(_params(), {"object_id": "claim-3"})
	var claims_sent := _verbs().filter(func(verb: String) -> bool: return verb == "market_claim").size()
	assert_eq(claims_sent, 3)
	_answer({"type": "market_result", "verb": "market_claim", "claimed": {"object_id": "claim-3", "quantity": 1}})
	assert_eq(_last().get("verb"), "market_mine", "다 받은 뒤 한 번 다시 받는다")
	var refreshes := _verbs().slice(before).filter(func(verb: String) -> bool: return verb == "market_mine").size()
	assert_eq(refreshes, 1)


func test_중간에_거절되면_나머지는_보내지_않고_수령함에_남는다() -> void:
	var mine := _mine_ready(3)
	_claim_buttons(mine)[0].pressed.emit()
	_answer({"type": "market_result", "verb": "market_claim", "claimed": {"object_id": "claim-1", "quantity": 1}})
	_answer(MarketFixtures.rejection("market_claim", 0, "INVENTORY_FULL"))
	var claims_sent := _verbs().filter(func(verb: String) -> bool: return verb == "market_claim").size()
	assert_eq(claims_sent, 2, "거절 뒤에는 더 보내지 않는다")
	assert_false(_modal.flow().has_queued_claims())
	var rest := _claims_mine(3)
	rest["claims"] = Protocol.as_array(rest.get("claims")).slice(1)
	_answer(rest)
	assert_true(_texts(mine).has("체력 물약 ×2"), "남은 것이 그대로 보인다")


func _claimed(id: String) -> Dictionary:
	return {"type": "market_result", "verb": "market_claim", "claimed": {"object_id": id, "quantity": 1}}


func _claims_sent() -> Array[String]:
	var ids: Array[String] = []
	for frame: Dictionary in _connection.sent:
		if frame.get("verb") == "market_claim":
			ids.append(Protocol.as_string(Protocol.as_dict(frame.get("params")).get("object_id")))
	return ids


## 열두 개 중 열 개를 받고 요청 제한에 걸린 모습까지 만든다
func _stopped_at_eleventh() -> MarketMine:
	var mine := _mine_ready(12)
	_claim_buttons(mine)[0].pressed.emit()
	for index: int in range(10):
		_answer(_claimed("claim-%d" % (index + 1)))
	_answer(MarketFixtures.rejection("market_claim", 0, "RATE_LIMITED", {"retry_after": 6}))
	return mine


func _rest_mine(first: int) -> Dictionary:
	var rest := _claims_mine(12)
	rest["claims"] = Protocol.as_array(rest.get("claims")).slice(first)
	return rest


func test_제한에_걸려_멈추면_목록을_다시_받고_받은_수와_남은_수를_안내한다() -> void:
	var mine := _stopped_at_eleventh()
	assert_eq(_last().get("verb"), "market_mine", "일부라도 받고 멈추면 목록을 다시 받는다")
	assert_contains(_modal.notice_text(), "10개를 받았고 2개가 남았습니다")
	assert_contains(_modal.notice_text(), "잠시 뒤")
	_answer(_rest_mine(10))
	assert_true(_texts(mine).has("체력 물약 ×2"), "받은 것은 사라지고 남은 것만 보인다")


func test_멈춘_뒤_다시_누르면_나머지만_받는다() -> void:
	var mine := _stopped_at_eleventh()
	_answer(_rest_mine(10))
	_claim_buttons(mine)[0].pressed.emit()
	assert_eq(_params(), {"object_id": "claim-11"}, "이미 받은 첫 행부터 다시 보내지 않는다")
	_answer(_claimed("claim-11"))
	_answer(_claimed("claim-12"))
	var sent := _claims_sent()
	# 열한째는 제한에 걸린 한 번과 다시 누른 한 번이다. 받은 열 행은 다시 보내지 않는다
	assert_eq(sent.size(), 13)
	assert_eq(sent.slice(10), ["claim-11", "claim-11", "claim-12"])
	assert_eq(_last().get("verb"), "market_mine")


func test_이유와_관계없이_일부를_받고_멈추면_목록을_다시_받는다() -> void:
	for code: String in ["INVENTORY_FULL", "OVERWEIGHT", "NOT_FOUND"]:
		before_each()
		var mine := _mine_ready(3)
		_claim_buttons(mine)[0].pressed.emit()
		_answer(_claimed("claim-1"))
		_answer(MarketFixtures.rejection("market_claim", 0, code))
		assert_eq(_last().get("verb"), "market_mine", code)
		assert_contains(_modal.notice_text(), "1개를 받았고 2개가 남았습니다")


func test_시간이_지나_멈춰도_목록을_다시_받는다() -> void:
	var mine := _mine_ready(3)
	_claim_buttons(mine)[0].pressed.emit()
	_answer(_claimed("claim-1"))
	_modal.flow().on_timed_out(int(_last().get("seq")))
	assert_eq(_last().get("verb"), "market_mine")
	assert_contains(_modal.notice_text(), "1개를 받았고 2개가 남았습니다")


# 내 등록: 끝난 개당 가격 등록의 팔린 수

func _mine_with_unit(status: String, remaining: Variant, quantity: int = 4) -> MarketMine:
	_inventory(0)
	_modal.open(MarketFixtures.NPC, "")
	_answer(MarketFixtures.state(true, true, true, null, CAPS, []))
	_answer(MarketFixtures.results())
	_modal.show_tab(MarketScreen.Tab.MINE)
	var mine := MarketFixtures.mine()
	var row := MarketFixtures.unit_listing("u1", 5, 0, quantity, true)
	row["status"] = status
	if remaining == null:
		row.erase("remaining")
	else:
		row["remaining"] = remaining
	mine["listings"] = [row]
	_answer(mine)
	return _modal.get_node("%MinePage")


func test_취소된_개당_가격_등록은_팔린_수를_적는다() -> void:
	var mine := _mine_with_unit("cancelled", 2)
	assert_true(_texts(mine).has("취소됨 · 2/4개 팔림"), str(_texts(mine)))


func test_다_팔린_개당_가격_등록은_처음_수를_적는다() -> void:
	var mine := _mine_with_unit("sold", 0)
	assert_true(_texts(mine).has("팔림 ×4"), str(_texts(mine)))


func test_하나도_안_팔리고_취소되면_0개_팔림으로_보인다() -> void:
	var mine := _mine_with_unit("cancelled", 4)
	assert_true(_texts(mine).has("취소됨 · 0/4개 팔림"), str(_texts(mine)))


func test_남은_수를_모르는_서버는_이전처럼_처음_수를_적는다() -> void:
	var mine := _mine_with_unit("cancelled", null)
	assert_true(_texts(mine).has("취소됨 ×4"), str(_texts(mine)))


func _all_labels(node: Node, out: Array[String]) -> void:
	var label := node as Label
	if label != null:
		out.append(label.text)
	for child: Node in node.get_children():
		_all_labels(child, out)


func _texts(node: Node) -> Array[String]:
	var out: Array[String] = []
	_all_labels(node, out)
	return out
