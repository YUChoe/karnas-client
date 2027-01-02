extends TestCase

## 경매장 2차 기능 화면(개당 가격, 시세, 즐겨찾기, 거르기). 계약 예시 모양의 가짜 메시지를 디스패처에 넣어 본다.
## 실서버 확인은 따로 한다(PR 설명). 기능은 `capabilities` 에 있는 것만 보이고 하나씩 따로 켜도 깨지지 않아야 한다.

const MAIN_SCENE := preload("res://scenes/main/main.tscn")
const ALL: Array = ["units", "price", "favorites", "filters"]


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
	_state.apply_inventory(MarketFixtures.inventory())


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


## 창을 열고 서버가 `caps` 를 알린 상태로 만든다
func _opened(caps: Array, results: Dictionary, favorites: Array = []) -> void:
	_modal.open(MarketFixtures.NPC, "")
	_answer(MarketFixtures.state(true, true, true, null, caps, favorites))
	_answer(results)


func _browse() -> MarketBrowse:
	return _modal.get_node("%BrowsePage")


func _press(path: String) -> void:
	var button: Button = _modal.get_node(path)
	button.pressed.emit()


func _all_labels(node: Node, out: Array[String]) -> void:
	var label := node as Label
	if label != null:
		out.append(label.text)
	var button := node as Button
	if button != null:
		out.append(button.text)
	for child: Node in node.get_children():
		_all_labels(child, out)


func _texts(node: Node) -> Array[String]:
	var out: Array[String] = []
	_all_labels(node, out)
	return out


func _ctl(node: Node, field: String) -> Control:
	var control: Control = node.get(field)
	return control


func _btn(node: Node, field: String) -> Button:
	var button: Button = node.get(field)
	return button


func _check(node: Node, field: String) -> CheckBox:
	var box: CheckBox = node.get(field)
	return box


func _mode_button(sell: Node, mode: String) -> Button:
	var buttons := Protocol.as_dict(sell.get("_mode_buttons"))
	var button: Button = buttons[mode]
	return button


func _spin_of(node: Node, field: String) -> SpinBox:
	var spin: SpinBox = node.get(field)
	return spin


# 순수 계산

func test_같은_종류의_개당_가격_등록은_한_줄로_묶는다() -> void:
	var rows := MarketUnits.group_rows(Protocol.as_array(MarketFixtures.unit_results().get("listings")))
	assert_eq(rows.size(), 2, "발톱 둘이 한 줄, 검 한 줄")
	var group := rows[0]
	assert_eq(group.get("id"), "unit:goblin_claw")
	assert_eq(group.get("mode"), "unit_group")
	assert_eq(group.get("unit_price"), 2, "가장 싼 개당 가격")
	assert_eq(group.get("remaining"), 10)
	assert_eq(rows[1].get("id"), MarketFixtures.SWORD)


func test_내_개당_가격_등록은_묶지_않는다() -> void:
	var rows := MarketUnits.group_rows([MarketFixtures.unit_listing("m1", 3, 2, 5, true),
		MarketFixtures.unit_listing("m2", 2, 6, 6)])
	assert_eq(rows.size(), 2)
	assert_eq(rows[0].get("id"), "m1")
	assert_eq(rows[1].get("id"), "unit:goblin_claw")


func test_싼_것부터_채운_합계() -> void:
	var ladder: Array = Protocol.as_array(MarketFixtures.ladder_detail().get("ladder"))
	var filled := MarketUnits.fill(ladder, 8)
	assert_eq(filled.get("total"), 6 * 2 + 2 * 3)
	assert_eq(filled.get("short"), 0)
	assert_eq(Protocol.as_array(filled.get("lines")).size(), 2)
	assert_eq(MarketUnits.fill(ladder, 12).get("short"), 2, "모자란 수")
	assert_eq(MarketUnits.fill(ladder, 0).get("total"), 0)
	assert_eq(MarketUnits.cumulative(ladder), [6, 10] as Array[int])


func test_시세_값() -> void:
	var stats := MarketUnits.price_stats(MarketFixtures.price(12, 2.5, 3))
	assert_eq(stats.get("trades"), 12)
	assert_eq(MarketUnits.number_text(Protocol.as_float(stats.get("median"))), "2.50")
	assert_eq(MarketUnits.number_text(3.0), "3")
	assert_eq(MarketUnits.price_stats(MarketFixtures.price(0)).get("trades"), 0, "거래 없음")
	var by_quality := MarketFixtures.price()
	by_quality["by_quality"] = [{"quality": 4, "median_unit": 52, "last_unit": 55, "trades": 4}]
	assert_eq(MarketUnits.price_stats(by_quality, 4).get("median"), 52.0)
	assert_eq(MarketUnits.price_stats(by_quality, 2).get("median"), 3.0, "그 퀄리티 값이 없으면 전체 값")


func test_검색_params_는_기능이_있을_때만_2차_값을_싣는다() -> void:
	assert_eq(MarketRules.search_params("", "", "", "ends", 1, {}), {})
	assert_eq(MarketRules.search_params("", "", "unit", "ends", 1, {"units": false}), {}, "units 없으면 unit 방식 안 보냄")
	var full := {"units": true, "filters": true, "quality_min": 4, "usable_only": true, "favorites_only": true}
	assert_eq(MarketRules.search_params("", "", "unit", "quality", 2, full), {"mode": "unit", "sort": "quality",
		"page": 2, "units": true, "quality_min": 4, "usable_only": true, "favorites_only": true})
	assert_eq(MarketRules.search_params("", "", "", "quality", 1, {"units": true}), {"units": true},
		"filters 없으면 퀄리티 정렬을 보내지 않는다")
	assert_eq(MarketRules.detail_params("unit:goblin_claw"), {"template_id": "goblin_claw"})
	assert_eq(MarketRules.detail_params("abc"), {"listing_id": "abc"})


func test_가격이_바뀌면_합계로_문구를_만든다() -> void:
	var payload := MarketFixtures.rejection("market_buy_units", 1, "PRICE_CHANGED", {"total": 22})
	var message := MarketRules.reject_message(payload, _translator)
	assert_eq(_translator.t(Protocol.as_string(message.get("key")), Protocol.as_dict(message.get("params"))),
		"가격이 22로 바뀌었습니다. 다시 확인하세요.")
	var wrong := MarketFixtures.rejection("market_post", 2, "WRONG_MODE", {"reason": "has_quality"})
	assert_eq(MarketRules.reject_message(wrong, _translator).get("key"), "market.reject.wrong_mode.has_quality")


# 기능별 화면

func test_기능이_없으면_1차와_같은_요청을_보낸다() -> void:
	_opened([], MarketFixtures.results())
	var search := _connection.sent.filter(func(f: Dictionary) -> bool: return f.get("verb") == "market_search")
	assert_eq(Protocol.as_dict(Protocol.as_dict(search[0]).get("params")), {})
	_modal.show_tab(MarketScreen.Tab.MINE)
	assert_eq(_params(), {}, "units 를 보내지 않는다")
	var browse := _browse()
	assert_false(_ctl(browse, "_extras").visible)
	var modes: OptionButton = browse.get("_mode_pick")
	assert_eq(modes.item_count, 3, "전체, 즉시 구매, 입찰")
	var sorts: OptionButton = browse.get("_sort_pick")
	assert_eq(sorts.item_count, 4)


func test_기능을_하나씩_따로_켜도_깨지지_않는다() -> void:
	for cap: String in ALL:
		before_each()
		_opened([cap], MarketFixtures.unit_results(), ["goblin_claw"])
		var browse := _browse()
		var modes: OptionButton = browse.get("_mode_pick")
		var sorts: OptionButton = browse.get("_sort_pick")
		assert_eq(modes.item_count, 4 if cap == "units" else 3, cap)
		assert_eq(sorts.item_count, 5 if cap == "filters" else 4, cap)
		assert_eq(_ctl(browse, "_extras").visible, cap == "filters", cap)
		var list: VBoxContainer = browse.get("_list")
		assert_true(list.get_child_count() >= 1, cap)
		var stars := 0
		for holder: Node in list.get_children():
			for child: Node in holder.get_children():
				if child is StarButton:
					stars += 1
		assert_eq(stars > 0, cap == "favorites", "별은 favorites 일 때만 " + cap)
		for tab: MarketScreen.Tab in [MarketScreen.Tab.SELL, MarketScreen.Tab.MINE, MarketScreen.Tab.BROWSE]:
			_modal.show_tab(tab)


func test_거르기_값이_검색에_실린다() -> void:
	_opened(ALL, MarketFixtures.unit_results())
	var browse := _browse()
	var extras: MarketFilters = browse.get("_extras")
	assert_true(extras.visible)
	var quality: OptionButton = extras.get("_quality")
	quality.select(4)
	_check(extras, "_usable").button_pressed = true
	browse.call("_search_now", 1)
	assert_eq(_params().get("quality_min"), 4)
	assert_eq(_params().get("usable_only"), true)
	assert_eq(_params().get("units"), true)
	var favorites: CheckBox = extras.get("_favorites")
	assert_true(favorites.visible)
	favorites.button_pressed = true
	browse.call("_search_now", 1)
	assert_eq(_params().get("favorites_only"), true)


# 개당 가격 사기

func test_등록_상세는_정보_창에_힘과_장착한_것과의_차이를_적는다() -> void:
	_opened(["favorites"], MarketFixtures.results())
	_state.player = {"base_stats": {"strength": 1}}
	_state.inventory = {"items": [{"id": "w", "is_equipped": true, "equipment_slot": "right_hand", "dice": "1d4"}]}
	_browse().select(MarketFixtures.SWORD)
	var payload := MarketFixtures.detail()
	payload["item"]["equipment_slot"] = "right_hand"
	_answer(payload)
	var detail: MarketDetail = _browse().get("_detail")
	var texts := _texts(detail)
	for text: String in ["경비병의 검", "우수 기타 · 오른손", "2–7  (1d6+1)", "▲ 2", "2  (내 힘 1)", "1.5", "마을 경비병이 지급받는 표준 검입니다."]:
		assert_true(texts.has(text), "%s: %s" % [text, texts])
	assert_eq(texts.count("경비병의 검"), 1, "이름은 정보 창에만 있다")


func _open_unit_detail() -> void:
	_opened(ALL, MarketFixtures.unit_results())
	_browse().select("unit:goblin_claw")
	_answer(MarketFixtures.ladder_detail())


func test_개당_가격_묶음을_열면_종류로_상세와_시세를_묻는다() -> void:
	_opened(ALL, MarketFixtures.unit_results())
	_browse().select("unit:goblin_claw")
	var verbs := _verbs()
	assert_eq(verbs[verbs.size() - 2], "market_detail")
	assert_eq(Protocol.as_dict(_connection.sent[_connection.sent.size() - 2].get("params")),
		{"template_id": "goblin_claw"})
	assert_eq(verbs.back(), "market_price")
	assert_eq(_params(), {"template_id": "goblin_claw"})


func test_사다리와_합계를_보이고_expected_total_로_보낸다() -> void:
	_open_unit_detail()
	_feed(MarketFixtures.state(true, true, true, null, ALL))
	var detail: MarketDetail = _browse().get("_detail")
	var qty := _spin_of(detail, "_qty_spin")
	qty.value = 8
	detail.call("_render_summary")
	var texts := _texts(detail)
	assert_true(texts.has("개당 2"), str(texts))
	assert_true(texts.has("합계 18 카르나스 코인"), str(texts))
	assert_true(texts.has("합계 18에 구매"), str(texts))
	_btn(detail, "_buy_units").pressed.emit()
	assert_eq(_modal.overlay().mode(), MarketOverlay.Mode.CONFIRM)
	var text: Label = _modal.get_node("%OverlayText")
	assert_contains(text.text, "합계 18")
	_press("%OverlayOk")
	assert_eq(_last().get("verb"), "market_buy_units")
	assert_eq(_params(), {"template_id": "goblin_claw", "quantity": 8, "expected_total": 18})


func test_합계가_바뀌면_새_합계로_다시_확인받는다() -> void:
	_open_unit_detail()
	var detail: MarketDetail = _browse().get("_detail")
	_spin_of(detail, "_qty_spin").value = 8
	detail.call("_on_buy_units")
	_press("%OverlayOk")
	_answer(MarketFixtures.rejection("market_buy_units", 0, "PRICE_CHANGED", {"total": 22}))
	assert_eq(_modal.overlay().mode(), MarketOverlay.Mode.CONFIRM)
	assert_contains((_modal.get_node("%OverlayText") as Label).text, "합계 22")
	_press("%OverlayOk")
	assert_eq(_params().get("expected_total"), 22)


func test_모자라면_살_수_있는_수를_알리고_목록을_다시_받는다() -> void:
	_open_unit_detail()
	var detail: MarketDetail = _browse().get("_detail")
	_spin_of(detail, "_qty_spin").value = 8
	detail.call("_on_buy_units")
	_press("%OverlayOk")
	_answer(MarketFixtures.rejection("market_buy_units", 0, "INSUFFICIENT_SUPPLY", {"available": 5}))
	assert_eq(_modal.notice_text(), "5개만 남았습니다.")
	assert_true(_verbs().slice(-3).has("market_detail"), "사다리를 다시 받는다")


func test_사다리보다_많이는_고를_수_없다() -> void:
	_open_unit_detail()
	var qty := _spin_of(_browse().get("_detail"), "_qty_spin")
	assert_eq(qty.max_value, 10.0)


# 시세와 즐겨찾기

func test_시세는_거래가_없으면_기록_없음이다() -> void:
	_open_unit_detail()
	_feed(MarketFixtures.price(0))
	var texts := _texts(_browse().get("_detail"))
	assert_true(texts.has("거래 기록 없음"), str(texts))
	assert_true(texts.has("상인 매입가 은화 1"), "상인 값은 은화 단위로 따로 적는다")
	_feed(MarketFixtures.price(12, 3, 3))
	texts = _texts(_browse().get("_detail"))
	assert_true(texts.has("가운데 값 3 · 마지막 3 · 거래 12건"), str(texts))


func test_price_기능이_없으면_시세를_묻지_않는다() -> void:
	_opened(["units"], MarketFixtures.unit_results())
	_browse().select("unit:goblin_claw")
	assert_false(_verbs().has("market_price"))


func test_즐겨찾기_별을_누르면_켜고_끈다() -> void:
	_opened(ALL, MarketFixtures.unit_results(), [])
	var list: VBoxContainer = _browse().get("_list")
	var star: StarButton = list.get_child(0).get_child(0)
	assert_false(star.on)
	star.pressed.emit()
	assert_eq(_last().get("verb"), "market_favorite")
	assert_eq(_params(), {"template_id": "goblin_claw", "on": true})
	_answer(MarketFixtures.state(true, true, true, null, ALL, ["goblin_claw"]))
	var list_after: VBoxContainer = _browse().get("_list")
	star = list_after.get_child(0).get_child(0)
	assert_true(star.on)
	star.pressed.emit()
	assert_eq(_params(), {"template_id": "goblin_claw", "on": false})


func test_즐겨찾기_상한_거절은_안내한다() -> void:
	_opened(ALL, MarketFixtures.unit_results())
	var list: VBoxContainer = _browse().get("_list")
	var star: StarButton = list.get_child(0).get_child(0)
	star.pressed.emit()
	_answer(MarketFixtures.rejection("market_favorite", 0, "FAVORITE_LIMIT", {"limit": 50}))
	assert_eq(_modal.notice_text(), "즐겨찾기는 최대 50개입니다.")


# 개당 가격 팔기

func _stack_inventory() -> void:
	_state.apply_inventory({"type": "inventory", "items": [
		{"id": "claw-1", "template_id": "goblin_claw", "sprite": "object/goblin_claw",
			"name": {"en": "Goblin Claw", "ko": "고블린 발톱"}, "quality": 3, "stack_count": 12},
		{"id": "sword-1", "template_id": "guard_sword", "sprite": "object/guard_sword",
			"name": {"en": "Guard's Sword", "ko": "경비병의 검"}, "quality": 4, "stack_count": 1}]})


func _sell_ready(caps: Array) -> MarketSell:
	_stack_inventory()
	_opened(caps, MarketFixtures.results())
	_modal.show_tab(MarketScreen.Tab.SELL)
	var mine := MarketFixtures.mine()
	mine["sellable"] = [{"object_id": "claw-1", "reject": null}, {"object_id": "sword-1", "reject": null}]
	_answer(mine)
	return _modal.get_node("%SellPage")


func test_개당_가격_방식은_쌓이는_물건에만_보인다() -> void:
	var sell := _sell_ready(ALL)
	var unit_button: Button = _mode_button(sell, "unit")
	sell.select("sword-1")
	assert_false(unit_button.visible, "한 개짜리는 숨는다")
	sell.select("claw-1")
	assert_true(unit_button.visible)
	var off := _sell_ready(["price"])
	var off_button: Button = _mode_button(off, "unit")
	off.select("claw-1")
	assert_false(off_button.visible, "units 기능이 없으면 숨는다")


func test_개당_가격으로_올린다() -> void:
	var sell := _sell_ready(ALL)
	sell.select("claw-1")
	unit_mode(sell)
	_spin_of(sell, "_quantity").value = 10
	_spin_of(sell, "_price").value = 3
	sell.call("_refresh_form")
	var estimate: Label = sell.get("_estimate")
	assert_eq(estimate.text, "다 팔리면 30 · 등록비 5 · 수수료 3 · 예상 수입 27")
	_btn(sell, "_post").pressed.emit()
	assert_contains((_modal.get_node("%OverlayText") as Label).text, "개당 3")
	_press("%OverlayOk")
	assert_eq(_last().get("verb"), "market_post")
	assert_eq(_params(), {"object_id": "claw-1", "mode": "unit", "unit_price": 3, "quantity": 10})


func unit_mode(sell: MarketSell) -> void:
	var button: Button = _mode_button(sell, "unit")
	button.pressed.emit()


func test_시세로_맞추기는_개당_값을_채운다() -> void:
	var sell := _sell_ready(ALL)
	sell.select("claw-1")
	assert_eq(_last().get("verb"), "market_price")
	assert_eq(_params(), {"template_id": "goblin_claw"})
	var suggest: Button = sell.get("_suggest")
	assert_true(suggest.disabled, "시세가 오기 전에는 못 누른다")
	_feed(MarketFixtures.price(12, 3, 3))
	assert_false(suggest.disabled)
	unit_mode(sell)
	suggest.pressed.emit()
	assert_eq(int(_spin_of(sell, "_price").value), 3)
	# 고정가는 묶음 전체 값이다(개당 중앙값 × 수량)
	_mode_button(sell, "fixed").pressed.emit()
	_spin_of(sell, "_quantity").value = 4
	suggest.pressed.emit()
	assert_eq(int(_spin_of(sell, "_price").value), 12)


func test_개당_가격으로_올릴_수_없다는_거절은_안내한다() -> void:
	var sell := _sell_ready(ALL)
	sell.select("claw-1")
	unit_mode(sell)
	_btn(sell, "_post").pressed.emit()
	_press("%OverlayOk")
	_answer(MarketFixtures.rejection("market_post", 0, "WRONG_MODE", {"reason": "has_quality"}))
	assert_contains(_modal.notice_text(), "퀄리티가 있는 물건은 개당 가격으로 올릴 수 없습니다")


# 내 경매

func test_내_경매는_개당_가격_남은_수를_보이고_취소_확인에_돌아오는_수를_적는다() -> void:
	_opened(ALL, MarketFixtures.results())
	_modal.show_tab(MarketScreen.Tab.MINE)
	assert_eq(_params(), {"units": true}, "내 목록에도 units 를 보낸다")
	var mine := MarketFixtures.mine()
	var row := MarketFixtures.unit_listing("u1", 3, 4, 6, true)
	mine["listings"] = [row]
	var claim := Protocol.as_dict(Protocol.as_array(mine.get("claims"))[0])
	claim["template_id"] = "iron_cap"
	_answer(mine)
	var page := _modal.get_node("%MinePage")
	var texts := _texts(page)
	assert_true(texts.has("남은 4/6"), str(texts))
	assert_true(texts.has("개당 3"), str(texts))
	var buttons: Array[Button] = []
	buttons.assign(page.get("_buttons"))
	buttons[0].pressed.emit()
	assert_contains((_modal.get_node("%OverlayText") as Label).text, "남은 4개가 수령함으로 돌아옵니다")
	assert_false(buttons[0].disabled, "일부 팔린 등록도 취소할 수 있다")


func test_수령함_줄은_template_id_가_오면_아이콘을_그린다() -> void:
	_opened([], MarketFixtures.results())
	_modal.show_tab(MarketScreen.Tab.MINE)
	var mine := MarketFixtures.mine()
	var claim := Protocol.as_dict(Protocol.as_array(mine.get("claims"))[0])
	claim["template_id"] = "iron_cap"
	_answer(mine)
	var found := false
	var stack: Array[Node] = [_modal.get_node("%MinePage")]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is TextureRect and node.get_parent() is PanelContainer:
			found = true
		stack.append_array(node.get_children())
	assert_true(found)


func test_방식이_바뀐_뒤_눌린_단추는_항상_하나다() -> void:
	var sell := _sell_ready(ALL)
	sell.select("claw-1")
	# 실제 누름처럼 눌림 상태를 먼저 바꾸고 신호를 낸다
	_mode_button(sell, "unit").button_pressed = true
	unit_mode(sell)
	assert_eq(_pressed_modes(sell), ["unit"])
	sell.select("sword-1")
	assert_eq(_pressed_modes(sell), ["fixed"], "개당 가격을 쓸 수 없으면 고정가만 눌린다")


func _pressed_modes(sell: Node) -> Array[String]:
	var pressed: Array[String] = []
	for mode: String in Protocol.as_dict(sell.get("_mode_buttons")):
		if _mode_button(sell, mode).button_pressed:
			pressed.append(mode)
	return pressed
