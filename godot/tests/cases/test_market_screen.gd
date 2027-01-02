extends TestCase

## 게임 안 경매장 창(item 235). 계약의 예시 JSON 으로 만든 가짜 메시지를 디스패처에 넣어 화면과 흐름을 본다.
## 서버 구현이 필요한 끝에서 끝까지의 확인은 여기서 하지 않는다.

const MAIN_SCENE := preload("res://scenes/main/main.tscn")


## 보낸 프레임을 모으는 가짜 연결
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
var _notices: Array[String] = []
var _logged: Array[Dictionary] = []
var _opened_urls: Array[String] = []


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
	_notices = []
	_logged = []
	_opened_urls = []
	_sender.action_sent.connect(func(_seq: int, verb: String, _target: String, params: Dictionary) -> void:
		_logged.append({"verb": verb, "params": params}))
	_main = MAIN_SCENE.instantiate()
	_notify_ready(_main)
	_main.bind(_state, _translator, _sender)
	_root = Node.new()
	_modal = MarketEntry.create(_root)
	_notify_ready(_modal)
	var none: Array[Control] = []
	MarketEntry.wire(_modal, _main, _state, _translator, _sender, none,
		func(key: String, _params: Dictionary) -> void: _notices.append(key))
	_modal.set_gate(true)
	_modal.url_opener = func(url: String) -> int:
		_opened_urls.append(url)
		return OK
	_feed({"type": "welcome", "protocol_version": 1, "channel": "game", "features": ["room_cells", "market"]})
	_state.apply_inventory(MarketFixtures.inventory())


func _notify_ready(node: Node) -> void:
	for child: Node in node.get_children():
		_notify_ready(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)


func _feed(payload: Dictionary) -> void:
	_dispatcher.handle_frame(JSON.stringify(payload))


## 마지막으로 보낸 프레임
func _last() -> Dictionary:
	return _connection.sent[_connection.sent.size() - 1]


## 마지막으로 보낸 프레임의 seq. 서버 응답이 같은 seq 를 단다
func _seq() -> int:
	return Protocol.as_int(_last().get("seq"))


func _answer(payload: Dictionary) -> void:
	var reply := payload.duplicate()
	reply["seq"] = _seq()
	_feed(reply)


func _verbs() -> Array[String]:
	var verbs: Array[String] = []
	for frame: Dictionary in _connection.sent:
		verbs.append(Protocol.as_string(frame.get("verb")))
	return verbs


func _request(npc_id: String) -> void:
	var popover: ActionPopover = _main.get_node("%ActionPopover")
	popover.market_requested.emit(npc_id)


func _opened(unlocked: bool = true, enrolled: bool = true, test_units: bool = true) -> void:
	_request(MarketFixtures.NPC)
	_answer(MarketFixtures.state(unlocked, enrolled, test_units))
	_answer(MarketFixtures.results())


func _listing(index: int) -> Dictionary:
	return Protocol.as_dict(Protocol.as_array(MarketFixtures.results().get("listings"))[index])


func _browse() -> MarketBrowse:
	return _modal.get_node("%BrowsePage")


func _overlay() -> MarketOverlay:
	return _modal.overlay()


func _press(path: String) -> void:
	var button: Button = _modal.get_node(path)
	button.pressed.emit()


func _code_edit() -> LineEdit:
	return _modal.get_node("%CodeEdit")


func _spin_of(node: Node, field: String) -> SpinBox:
	var spin: SpinBox = node.get(field)
	return spin


func _button_of(node: Node, field: String) -> Button:
	var button: Button = node.get(field)
	return button


# 열기와 기능 선언

func test_market_기능이_없으면_로그인에_선언하지_않고_창도_열리지_않는다() -> void:
	_feed({"type": "welcome", "protocol_version": 1, "channel": "game", "features": ["room_cells"]})
	assert_false(_state.login_features().has("market"))
	_request(MarketFixtures.NPC)
	assert_false(_modal.visible)
	assert_eq(_connection.sent.size(), 0, "아무것도 보내지 않는다")
	_feed({"type": "welcome", "protocol_version": 1, "channel": "game", "features": []})
	assert_eq(_state.login_features().size(), 0, "지금 운영 서버와 같다")


func test_market_기능이_있으면_로그인에_선언한다() -> void:
	assert_true(_state.login_features().has("market"))
	assert_true(_state.login_features().has("room_cells"))


func test_경매인_열기는_market_open_만_보낸다() -> void:
	_request(MarketFixtures.NPC)
	assert_eq(_verbs(), ["market_open"] as Array[String])
	assert_false(_modal.visible, "답이 와야 연다(`MarketOpener`)")
	_answer(MarketFixtures.state(true))
	assert_true(_modal.visible)
	assert_eq(_connection.sent[0].get("target"), MarketFixtures.NPC)


func test_서버가_닫으라고_하면_닫고_로그에_남긴다() -> void:
	_opened()
	_feed({"type": "market_closed", "reason": "moved"})
	assert_false(_modal.visible)
	assert_eq(_notices, ["ui.market.closed.moved"])


func test_열기가_거절되면_닫는다() -> void:
	_request(MarketFixtures.NPC)
	_answer(MarketFixtures.rejection("market_open", 1, "SERVICE_UNAVAILABLE"))
	assert_false(_modal.visible)
	assert_eq(_notices, ["market.reject.service_unavailable"])


# 둘러보기

func test_둘러보기_목록과_상세() -> void:
	_opened()
	assert_eq(_browse().selected_id(), "")
	# 열면 첫 쪽을 요청한다
	assert_eq(_verbs(), ["market_open", "market_search"])
	_browse().select(MarketFixtures.SWORD)
	assert_eq(_verbs().back(), "market_detail")
	assert_eq(Protocol.as_dict(_last().get("params")), {"listing_id": MarketFixtures.SWORD})
	_answer(MarketFixtures.detail())
	assert_eq(_browse().selected_id(), MarketFixtures.SWORD)


func test_빈_목록은_안내를_보인다() -> void:
	_request(MarketFixtures.NPC)
	_answer(MarketFixtures.state())
	_answer(MarketFixtures.results(true))
	var empty: Label = _browse().get("_empty")
	assert_true(empty.visible)
	assert_eq(empty.text, "등록된 물건이 없습니다.")


func test_검색은_조건만_params_에_싣는다() -> void:
	_opened()
	var search: LineEdit = _modal.get_node("%SearchEdit")
	search.text = "검"
	_browse().call("_search_now", 1)
	assert_eq(Protocol.as_dict(_last().get("params")), {"q": "검"})
	_answer(MarketFixtures.results())
	_browse().call("_go_page", 1)
	# 한 쪽뿐이라 더 가지 않는다
	assert_eq(Protocol.as_dict(_last().get("params")).get("page", 1), 1)


func test_2차_기능_자리는_capabilities_가_비면_숨는다() -> void:
	_opened()
	var extras: VBoxContainer = _browse().get("_extras")
	assert_false(extras.visible)
	var with_filters := MarketFixtures.state()
	with_filters["capabilities"] = ["filters"]
	_feed(with_filters)
	assert_true(extras.visible)


# 쓰기와 2단계 인증

func test_잠긴_상태에서_사기를_누르면_코드_입력이_뜨고_인증_뒤_확인을_받는다() -> void:
	_opened(false)
	_browse().buy_requested.emit(_listing(0))
	assert_eq(_overlay().mode(), MarketOverlay.Mode.CODE)
	assert_false(_verbs().has("market_buy"), "인증 전에는 보내지 않는다")
	# 형식이 틀린 코드는 보내지 않는다
	_code_edit().text = "12"
	_overlay().code_submitted.emit(_code_edit().text)
	assert_false(_verbs().has("market_unlock"))
	_code_edit().text = "123 456"
	_press("%OverlayOk")
	assert_eq(_verbs().back(), "market_unlock")
	assert_eq(Protocol.as_dict(_last().get("params")), {"code": "123456"})
	assert_eq(_code_edit().text, "", "보낸 뒤 코드 칸을 비운다")
	# 인증이 풀리면 하려던 일을 이어서 확인받는다
	_answer(MarketFixtures.state(true))
	assert_eq(_overlay().mode(), MarketOverlay.Mode.CONFIRM)
	var text: Label = _modal.get_node("%OverlayText")
	assert_contains(text.text, "경비병의 검")
	assert_contains(text.text, "48")
	assert_contains(text.text, "시험 재화", "시험 재화 기간 표시")
	_press("%OverlayOk")
	assert_eq(_verbs().back(), "market_buy")
	assert_eq(Protocol.as_dict(_last().get("params")),
		{"listing_id": MarketFixtures.SWORD, "expected_price": 48})


func test_인증_코드는_로그용_신호에_남지_않는다() -> void:
	_opened(false)
	_browse().buy_requested.emit(_listing(0))
	_code_edit().text = "654321"
	_press("%OverlayOk")
	var unlock: Dictionary = {}
	for entry: Dictionary in _logged:
		if entry.get("verb") == "market_unlock":
			unlock = entry
	assert_eq(unlock.get("params"), {"code": "***"})
	assert_eq(ActionLog.line_for("market_unlock", "", {"code": "654321"}, _state), {},
		"행동 로그 줄도 만들지 않는다")
	assert_false(JSON.stringify(_logged).contains("654321"))
	# 열려 있던 작은 창을 닫아도 코드 칸은 비어 있다
	_code_edit().text = "111111"
	_overlay().close()
	assert_eq(_code_edit().text, "")


func test_응답을_기다리는_동안_같은_쓰기를_두_번_보내지_않는다() -> void:
	_opened(true)
	_browse().buy_requested.emit(_listing(0))
	_press("%OverlayOk")
	var count := _connection.sent.size()
	assert_true(_modal.flow().is_busy())
	_browse().buy_requested.emit(_listing(0))
	_overlay().accepted.emit()
	assert_eq(_connection.sent.size(), count, "두 번째는 나가지 않는다")
	_answer({"type": "market_result", "verb": "market_buy",
		"trade": {"trade_id": "t", "listing_id": MarketFixtures.SWORD, "price": 48, "hold_until": null}})
	assert_false(_modal.flow().is_busy())
	assert_eq(_modal.notice_text(), "샀습니다. 내 경매에서 수령하세요.")
	# 성공하면 목록을 다시 받는다
	assert_true(_verbs().has("market_mine"))


func test_가격이_바뀌면_새_가격으로_다시_확인받는다() -> void:
	_opened(true)
	_browse().buy_requested.emit(_listing(0))
	_press("%OverlayOk")
	_answer(MarketFixtures.rejection("market_buy", 0, "PRICE_CHANGED", {"price": 52}))
	assert_false(_modal.flow().is_busy())
	assert_eq(_overlay().mode(), MarketOverlay.Mode.CONFIRM)
	var text: Label = _modal.get_node("%OverlayText")
	assert_contains(text.text, "52")
	_press("%OverlayOk")
	assert_eq(Protocol.as_dict(_last().get("params")).get("expected_price"), 52)


func test_인증이_풀린_뒤_MFA_REQUIRED_면_코드를_다시_받고_이어서_한다() -> void:
	_opened(true)
	_browse().buy_requested.emit(_listing(0))
	_press("%OverlayOk")
	_answer(MarketFixtures.rejection("market_buy", 0, "MFA_REQUIRED"))
	assert_eq(_overlay().mode(), MarketOverlay.Mode.CODE)
	_code_edit().text = "222222"
	_press("%OverlayOk")
	_answer(MarketFixtures.state(true))
	assert_eq(_overlay().mode(), MarketOverlay.Mode.CONFIRM, "하려던 구매를 이어서 확인")


func test_틀린_코드는_입력_칸을_유지하고_안내한다() -> void:
	_opened(false)
	_browse().buy_requested.emit(_listing(0))
	_code_edit().text = "000000"
	_press("%OverlayOk")
	_answer(MarketFixtures.rejection("market_unlock", 0, "MFA_INVALID"))
	assert_eq(_overlay().mode(), MarketOverlay.Mode.CODE)
	assert_false(_modal.flow().is_busy(), "다시 입력할 수 있다")
	var note: Label = _modal.get_node("%OverlayNote")
	assert_true(note.visible)
	assert_contains(note.text, "코드가 맞지 않거나")
	_code_edit().text = "111111"
	_press("%OverlayOk")
	_answer(MarketFixtures.rejection("market_unlock", 0, "LOCKED", {"retry_after": 900}))
	assert_contains(note.text, "15분")


func test_인증을_켜지_않은_계정은_계정_화면을_연다() -> void:
	_opened(false, false)
	_browse().buy_requested.emit(_listing(0))
	assert_eq(_overlay().mode(), MarketOverlay.Mode.ENROLL)
	assert_false(_verbs().has("market_buy"))
	_press("%OverlayOpen")
	assert_eq(_opened_urls, [MarketFixtures.ACCOUNT_URL])
	# https 가 아닌 주소는 열지 않는다
	_opened_urls.clear()
	var tampered := MarketFixtures.state(false, false)
	Protocol.as_dict(tampered.get("mfa"))["account_url"] = "file:///etc/passwd"
	_feed(tampered)
	_overlay().close()
	_browse().buy_requested.emit(_listing(0))
	_press("%OverlayOpen")
	assert_eq(_opened_urls, [])


func test_자격이_막히면_이유를_안내하고_보내지_않는다() -> void:
	_opened(true)
	_feed(MarketFixtures.state(true, true, true, "account_age"))
	_browse().buy_requested.emit(_listing(0))
	assert_false(_overlay().visible)
	assert_eq(_modal.notice_text(), "가입한 지 얼마 안 돼 거래할 수 없습니다.")
	assert_false(_verbs().has("market_buy"))


func test_거절_안내는_창_아래_한_곳에_남는다() -> void:
	_opened(true)
	_browse().buy_requested.emit(_listing(0))
	_press("%OverlayOk")
	_answer(MarketFixtures.rejection("market_buy", 0, "NOT_OPEN"))
	assert_eq(_modal.notice_text(), "이미 팔렸거나 닫힌 등록입니다.")
	# 목록을 다시 받는다
	assert_eq(_verbs().back(), "market_mine")
	assert_true(RejectionPolicy.handled_by_market("market_buy", true))
	assert_false(RejectionPolicy.handled_by_market("market_buy", false))


# 팔기와 내 경매

func test_팔기는_올릴_수_없는_물건의_이유를_적고_잠근다() -> void:
	_opened(true)
	_modal.show_tab(MarketScreen.Tab.SELL)
	_answer(MarketFixtures.mine())
	var list: VBoxContainer = _modal.get_node("%SellPage").get("_list")
	assert_eq(list.get_child_count(), 3)
	var locked := list.get_child(2) as Button
	assert_true(locked.disabled)
	var free := list.get_child(0) as Button
	assert_false(free.disabled)


func test_팔기_목록은_타다_남은_횃불의_까닭을_따로_적는다() -> void:
	_opened(true)
	_modal.show_tab(MarketScreen.Tab.SELL)
	var mine := MarketFixtures.mine()
	var sellable: Array = []
	mine["sellable"] = sellable
	var items: Array = []
	for left: int in [900, 3600]:
		items.append({"id": "t%d" % left, "name": {"en": "Torch", "ko": "횃불"}, "category": "equipment",
			"light": {"radius": 2, "left": left, "total": 3600}})
		sellable.append({"object_id": "t%d" % left, "reject": "NOT_TRADABLE"})
	_state.apply_inventory({"items": items})
	_answer(mine)
	var list: VBoxContainer = _modal.get_node("%SellPage").get("_list")
	var reasons: Array[String] = []
	for row: Node in list.get_children():
		var cells := row.find_children("*", "Label", true, false)
		reasons.append((cells[-1] as Label).text)
	assert_eq(reasons, ["타다 남음", "올릴 수 없음"] as Array[String])


func test_팔기_등록은_예상_수입을_보이고_확인_뒤_보낸다() -> void:
	_opened(true)
	_modal.show_tab(MarketScreen.Tab.SELL)
	_answer(MarketFixtures.mine())
	var sell: MarketSell = _modal.get_node("%SellPage")
	sell.select("b8593baf-0001")
	var price: SpinBox = sell.get("_price")
	price.value = 48
	# 트리 밖의 SpinBox 는 값이 바뀌어도 신호를 내지 않는다. 화면에 들어가면 신호가 갱신한다
	sell.call("_refresh_form")
	var estimate: Label = sell.get("_estimate")
	assert_eq(estimate.text, "등록비 5 · 수수료 4 · 예상 수입 44")
	_button_of(sell, "_post").pressed.emit()
	assert_eq(_overlay().mode(), MarketOverlay.Mode.CONFIRM)
	_press("%OverlayOk")
	assert_eq(_verbs().back(), "market_post")
	assert_eq(Protocol.as_dict(_last().get("params")),
		{"object_id": "b8593baf-0001", "mode": "fixed", "price": 48})


func test_쌓이는_물건은_일부만_올릴_수_있다() -> void:
	_opened(true)
	_modal.show_tab(MarketScreen.Tab.SELL)
	_answer(MarketFixtures.mine())
	var sell: MarketSell = _modal.get_node("%SellPage")
	sell.select("b8593baf-0002")
	_spin_of(sell, "_quantity").value = 5
	_spin_of(sell, "_price").value = 10
	_button_of(sell, "_post").pressed.emit()
	_press("%OverlayOk")
	assert_eq(Protocol.as_dict(_last().get("params")),
		{"object_id": "b8593baf-0002", "mode": "fixed", "quantity": 5, "price": 10})


func test_내_경매는_취소와_수령을_보낸다() -> void:
	_opened(true)
	_modal.show_tab(MarketScreen.Tab.MINE)
	_answer(MarketFixtures.mine())
	var mine: MarketMine = _modal.get_node("%MinePage")
	var buttons: Array[Button] = []
	buttons.assign(mine.get("_buttons"))
	# 취소 둘(입찰 있는 것은 잠김)과 수령 하나
	assert_eq(buttons.size(), 3)
	assert_false(buttons[0].disabled)
	assert_true(buttons[1].disabled, "입찰이 있는 등록은 취소할 수 없다")
	buttons[2].pressed.emit()
	assert_eq(_verbs().back(), "market_claim", "수령은 확인 없이 보낸다")
	assert_eq(Protocol.as_dict(_last().get("params")), {"object_id": "c1"})
	_answer({"type": "market_result", "verb": "market_claim",
		"claimed": {"object_id": "c1", "name": {"en": "Iron Cap", "ko": "철 모자"}, "quantity": 1}})
	buttons[0].pressed.emit()
	assert_eq(_overlay().mode(), MarketOverlay.Mode.CONFIRM, "취소는 확인을 받는다")


# 표시

func test_시험_재화_표시는_서버_설정을_따른다() -> void:
	_opened(true, true, true)
	var badge: Label = _modal.get_node("%TestBadge")
	assert_true(badge.visible)
	assert_eq(badge.text, "시험 재화")
	_feed(MarketFixtures.state(true, true, false))
	assert_false(badge.visible)


func test_알림_이벤트는_로그에_남고_창에_보인다() -> void:
	_opened(true)
	_feed({"type": "event", "category": "system", "message": {"key": "market.sold",
		"params": {"item": {"en": "Guard's Sword", "ko": "경비병의 검"}, "quantity": 1, "net": 44,
			"hold_until": "2026-12-30T09:00:00Z"}}})
	assert_eq(Protocol.as_string(Protocol.as_dict(Protocol.as_dict(_state.event_log.back()).get("message")).get("key")),
		"market.sold")
	assert_eq(_modal.notice_text(), "경비병의 검을 1개 팔았습니다. 수입 44.")


func test_알림_이벤트_키마다_번역이_있다() -> void:
	for key: String in ["market.sold", "market.won", "market.outbid", "market.expired", "market.void",
			"market.summary"]:
		assert_true(_translator.has_key(key), key)
	_translator.set_locale("en")
	assert_eq(_translator.render({"key": "market.summary",
		"params": {"sold": 1, "won": 0, "outbid": 2, "expired": 0, "void": 0, "claims": 3}}),
		"While you were away: 1 sold, 0 won, 2 outbid, 0 unsold, 0 voided. 3 to collect.")


func test_영어로도_그린다() -> void:
	_translator.set_locale("en")
	_opened(true)
	_modal.apply_texts()
	var rows: VBoxContainer = _browse().get("_list")
	assert_eq(rows.get_child_count(), 3)
	var tabs: Array[Button] = []
	tabs.assign(_modal.get("_tab_buttons"))
	assert_eq(tabs[0].text, "Browse")


func test_내_입찰_줄은_수량과_퀄리티를_보인다() -> void:
	_opened(true)
	_modal.show_tab(MarketScreen.Tab.MINE)
	var mine := MarketFixtures.mine()
	var bid := Protocol.as_dict(Protocol.as_array(mine.get("bids"))[0])
	bid["quantity"] = 3
	bid["quality"] = 4
	_answer(mine)
	var texts: Array[String] = []
	_collect_labels(_modal.get_node("%MinePage"), texts)
	assert_true(texts.has("우수한 가죽 망토 ×3"), str(texts))


func _collect_labels(node: Node, out: Array[String]) -> void:
	var label := node as Label
	if label != null:
		out.append(label.text)
	for child: Node in node.get_children():
		_collect_labels(child, out)


func test_팝오버의_경매장_열기_버튼이_창을_연다() -> void:
	var npc := {"id": MarketFixtures.NPC, "kind": "monster", "disposition": "friendly", "is_alive": true,
		"auction_house": true, "name": {"en": "Aldous", "ko": "올드"}}
	_state.entities[MarketFixtures.NPC] = npc
	var popover: ActionPopover = _main.get_node("%ActionPopover")
	popover.show_target(npc, ActionRules.for_room_entity(npc, {"market_enabled": true}))
	# 더블클릭은 첫 동사다. 경매인은 경매장 열기가 앞이다
	popover.activate()
	_answer(MarketFixtures.state(true))
	assert_true(_modal.visible)
	assert_eq(_verbs().count("market_open"), 1, "한 번만 보낸다")
	var name_label: Label = _modal.get_node("%NpcName")
	assert_eq(name_label.text, "올드")
	# 언어를 바꾸면 경매인 이름도 그 언어로 다시 그린다
	_translator.set_locale("en")
	assert_eq(name_label.text, "Aldous")


func _opened_required(required: Variant, enrolled: bool) -> void:
	_request(MarketFixtures.NPC)
	_answer(MarketFixtures.state(false, enrolled, true, null, [], [], required))
	_answer(MarketFixtures.results())


func test_인증_요구가_꺼지면_코드를_묻지_않고_인증_단추도_없다() -> void:
	_opened_required(false, false)
	var unlock: Button = _modal.get_node("%UnlockButton")
	assert_false(unlock.visible)
	_browse().buy_requested.emit(_listing(0))
	assert_eq(_overlay().mode(), MarketOverlay.Mode.CONFIRM, "확인 창은 그대로 둔다")
	_press("%OverlayOk")
	assert_eq(_last().get("verb"), "market_buy")


func test_인증_요구가_꺼져도_서버가_MFA_REQUIRED_로_거절하면_코드_입력으로_간다() -> void:
	_opened_required(false, true)
	_browse().buy_requested.emit(_listing(0))
	_press("%OverlayOk")
	_answer(MarketFixtures.rejection("market_buy", 0, "MFA_REQUIRED"))
	assert_eq(_overlay().mode(), MarketOverlay.Mode.CODE)


func test_인증_요구_필드가_없으면_지금처럼_인증_단추가_보인다() -> void:
	_opened_required(null, false)
	var unlock: Button = _modal.get_node("%UnlockButton")
	assert_true(unlock.visible)
