class_name MarketScreen
extends Control

## 게임 안 경매장 창(item 235). 탐험 화면 전체를 덮는 막 위에 돌 판 창을 띄운다(상태 모달과 같은 모양, `StatusEntry`).
## 마을의 경매인 NPC 를 누르면 연다(`MarketEntry`, `MarketOpener`). 탭은 둘러보기, 팔기, 내 경매다.
##
## 서버가 `market` 기능을 알리지 않으면 이 창으로 가는 길이 없다(경매인에 `auction_house` 가 오지 않는다).
## 값은 모두 서버 메시지다. 수수료·등록비·기간은 `market_state.config` 이고, 쓰기는 2단계 인증과
## 확인을 거쳐 `MarketFlow` 가 보낸다. 응답을 기다리는 동안 같은 쓰기를 다시 보내지 않는다.
## 서버가 `market_closed` 를 보내면(방을 떠남, 전투, 대화, 경매장 닫힘) 창을 닫는다.
##
## 2차 기능(개당 가격, 시세, 즐겨찾기, 거르기)은 `capabilities` 에 있을 때만 붙는다. 이번 판에는 없다.

signal open_changed(open: bool)
## 로그에 남길 안내(창이 닫히며 알릴 때)
signal notice_requested(key: String, params: Dictionary)

enum Tab { BROWSE, SELL, MINE }

const MAX_SIZE := Vector2(1230, 700)
const FILL := 0.97

@onready var _frame: PanelContainer = %Frame
@onready var _title: Label = %MarketTitle
@onready var _npc_name: Label = %NpcName
@onready var _test_badge: Label = %TestBadge
@onready var _wallet: Label = %WalletLabel
@onready var _unlock: Button = %UnlockButton
@onready var _close: Button = %MarketClose
@onready var _tabs: HBoxContainer = %Tabs
@onready var _browse: MarketBrowse = %BrowsePage
@onready var _sell: MarketSell = %SellPage
@onready var _mine: MarketMine = %MinePage
@onready var _notice: Label = %MarketNotice
@onready var _overlay: MarketOverlay = %Overlay

## 계정 화면을 여는 함수. 시험이 바꿔 끼운다
var url_opener: Callable = Callable(OS, "shell_open")
## 마지막으로 연 계정 화면 주소(시험이 읽는다)
var opened_url := ""
## 경매인을 누른 뒤 창이 열리기까지(`MarketEntry` 가 넣는다)
var opener: MarketOpener = null

var _state: GameStateStore = null
var _store: MarketStore = null
var _translator: TranslatorService = null
var _sender: ActionSender = null
var _flow := MarketFlow.new()
var _gate := false
var _tab := Tab.BROWSE
var _tab_buttons: Array[Button] = []
var _account_url := ""
var _notice_message: Dictionary = {}
## 마지막으로 요청한 서버 기능 묶음(JSON). 처음 알았거나 바뀌면 보던 탭을 다시 요청한다
var _loaded_caps := ""


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	resized.connect(_fit)
	_fit()
	_close.pressed.connect(close)
	_unlock.pressed.connect(_flow_begin_auth)


func bind(state: GameStateStore, translator: TranslatorService, sender: ActionSender) -> void:
	_state = state
	_store = state.market
	_translator = translator
	_sender = sender
	_flow.bind(_store, _translator, _send)
	_flow.confirm_needed.connect(_on_confirm_needed)
	_flow.auth_needed.connect(_on_auth_needed)
	_flow.auth_finished.connect(_overlay.close)
	_flow.notice.connect(_on_notice)
	_flow.refresh_requested.connect(refresh_current)
	_flow.close_requested.connect(_on_close_requested)
	_store.state_changed.connect(_on_state_changed)
	_store.result_received.connect(_flow.on_result)
	_store.closed_by_server.connect(_on_closed_by_server)
	_state.event_received.connect(_on_event)
	_state.wallet.balance_changed.connect(_refresh_header)
	_translator.locale_changed.connect(func(_locale: String) -> void: apply_texts())
	if _sender != null:
		_sender.request_rejected.connect(_flow.on_rejected)
		_sender.request_settled.connect(
			func(seq: int, _label: String, _type: String) -> void: _flow.on_settled(seq))
		_sender.request_timed_out.connect(
			func(seq: int, _label: String) -> void: _flow.on_timed_out(seq))
	_overlay.accepted.connect(_flow.accept)
	_overlay.cancelled.connect(_on_overlay_cancelled)
	_overlay.code_submitted.connect(_flow.submit_code)
	_overlay.open_account_requested.connect(_open_account)
	_flow.busy_changed.connect(func(_busy: bool) -> void: _refresh_header())

	_browse.bind(_store, _translator, _flow, _state)
	_sell.bind(_state, _translator, _flow)
	_mine.bind(_store, _translator, _flow)
	_browse.search_requested.connect(func(params: Dictionary) -> void:
		_flow.read(MarketRules.VERB_SEARCH, params))
	_browse.detail_requested.connect(func(id: String, template_id: String) -> void:
		_flow.read(MarketRules.VERB_DETAIL, MarketRules.detail_params(id))
		_request_price(template_id))
	_browse.buy_requested.connect(func(listing: Dictionary) -> void:
		_flow.begin(MarketIntents.buy(listing, ItemQuality.display_name(listing, _translator), _currency())))
	_browse.bid_requested.connect(func(listing: Dictionary, amount: int) -> void:
		_flow.begin(MarketIntents.bid(listing, amount, ItemQuality.display_name(listing, _translator),
			_currency())))
	_browse.buy_units_requested.connect(func(template: String, label: String, quantity: int, total: int) -> void:
		_flow.begin(MarketIntents.buy_units(template, label, quantity, total, _currency())))
	_browse.favorite_requested.connect(func(template: String, on: bool) -> void:
		_flow.read(MarketRules.VERB_FAVORITE, {"template_id": template, "on": on}))
	_sell.post_requested.connect(_flow.begin)
	_sell.price_requested.connect(_request_price)
	_mine.cancel_requested.connect(func(listing: Dictionary) -> void:
		_flow.begin(MarketIntents.cancel(listing, ItemQuality.display_name(listing, _translator))))
	_mine.claim_requested.connect(func(group: Dictionary) -> void:
		_flow.begin_claims(MarketIntents.claims(group)))
	_sell.mine_stale.connect(func() -> void:
		if visible and _tab == Tab.SELL:
			_read_mine())
	_build_tabs()
	apply_texts()


func flow() -> MarketFlow:
	return _flow


func overlay() -> MarketOverlay:
	return _overlay


func current_tab() -> Tab:
	return _tab


func is_open() -> bool:
	return visible


func notice_text() -> String:
	return _notice.text


## 탐험 화면이 보이는가. 거짓이면 열 수 없고 열려 있던 것도 닫는다
func set_gate(open: bool) -> void:
	_gate = open
	if not open:
		close()


func can_open() -> bool:
	return not visible and _gate and _store != null and _state.market_enabled()


## 경매인 `npc_id` 의 경매장을 연다. `state` 는 이미 받은 `market_state` 다. 없으면 `market_open` 을 보내 받는다
## (읽기라 인증이 필요 없다)
func open(npc_id: String, npc_name: String = "", state: Dictionary = {}) -> void:
	if not can_open():
		return
	_flow.reset()
	_flow.npc_id = npc_id
	_loaded_caps = ""
	_store.reset()
	_npc_name.text = npc_name
	visible = true
	_fit()
	apply_texts()
	open_changed.emit(true)
	if state.is_empty():
		_flow.read(MarketRules.VERB_OPEN)
	show_tab(Tab.BROWSE)
	if not state.is_empty():
		_store.apply_state(state)


func close() -> void:
	if not visible:
		return
	_overlay.close()
	_flow.reset()
	visible = false
	open_changed.emit(false)


## Esc. 작은 창이 있으면 그것부터 닫는다
func handle_escape() -> bool:
	if not visible:
		return false
	if _overlay.is_active():
		_on_overlay_cancelled()
	else:
		close()
	return true


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or KeyBindings.is_typing(get_viewport()):
		return
	if event.is_action_pressed(KeyBindings.CLOSE):
		handle_escape()
	if is_inside_tree():
		get_viewport().set_input_as_handled()


func show_tab(tab: Tab) -> void:
	_tab = tab
	# 앞 탭의 안내는 그 탭의 일이다
	_notice_message = {}
	_render_notice()
	_browse.visible = tab == Tab.BROWSE
	_sell.visible = tab == Tab.SELL
	_mine.visible = tab == Tab.MINE
	for index: int in range(_tab_buttons.size()):
		_tab_buttons[index].set_pressed_no_signal(index == int(tab))
	match tab:
		Tab.BROWSE:
			# 상태(서버 기능)를 받기 전에는 요청하지 않는다. 받으면 `_on_state_changed` 가 요청한다
			if not _store.state.is_empty():
				_browse.ensure_loaded()
		_:
			_read_mine()


## 보고 있는 탭의 내용을 다시 요청한다
func refresh_current() -> void:
	match _tab:
		Tab.BROWSE:
			_browse.refresh()
			_read_mine()
		_:
			_read_mine()


## 내 목록. 개당 가격 등록은 서버 `units` 기능이 있을 때 `units: true` 를 보내야 온다
func _read_mine() -> void:
	_flow.read(MarketRules.VERB_MINE, MarketRules.mine_params(_store))


## 시세는 서버 `price` 기능이 있을 때만 요청한다
func _request_price(template_id: String) -> void:
	if _store.has_capability("price") and not template_id.is_empty():
		_flow.read(MarketRules.VERB_PRICE, {"template_id": template_id})


func _build_tabs() -> void:
	var group := ButtonGroup.new()
	for tab: Tab in [Tab.BROWSE, Tab.SELL, Tab.MINE]:
		var button := Button.new()
		button.toggle_mode = true
		button.button_group = group
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(show_tab.bind(tab))
		_tabs.add_child(button)
		_tab_buttons.append(button)


func apply_texts() -> void:
	if _translator == null:
		return
	_title.text = _translator.t("ui.market.title").to_upper()
	_close.text = _translator.t("ui.market.close")
	# 경매인 이름은 언어를 바꾸면 다시 고른다(엔티티가 방에 있을 때)
	var npc := Protocol.as_dict(_state.entities.get(_flow.npc_id))
	if not npc.is_empty():
		_npc_name.text = _translator.pick(npc.get("name"))
	_test_badge.text = _translator.t("ui.market.test_units")
	var claims := Protocol.as_int(_store.state.get("claims"))
	_tab_buttons[Tab.BROWSE].text = _translator.t("ui.market.tab.browse")
	_tab_buttons[Tab.SELL].text = _translator.t("ui.market.tab.sell")
	_tab_buttons[Tab.MINE].text = (_translator.t("ui.market.tab.mine_count", {"n": claims})
		if claims > 0 else _translator.t("ui.market.tab.mine"))
	_refresh_header()
	_render_notice()


func _fit() -> void:
	if _frame == null:
		return
	_frame.size = Vector2(minf(size.x * FILL, MAX_SIZE.x), minf(size.y * FILL, MAX_SIZE.y))
	_frame.position = ((size - _frame.size) / 2.0).floor()


func _currency() -> String:
	return _translator.t("premium.name")


## 서버로 보낸다. 대상은 경매인이다. 못 보내면 0
func _send(verb: String, params: Dictionary) -> int:
	if _sender == null:
		return 0
	return _sender.send_action(verb, _flow.npc_id, params)


func _refresh_header() -> void:
	if _translator == null or _store == null:
		return
	var wallet := Protocol.as_dict(_store.state.get("wallet"))
	if wallet.is_empty():
		wallet = {"available": _state.wallet.available(), "pending": 0}
	_wallet.text = _translator.t("ui.market.wallet", {"available": Protocol.as_int(wallet.get("available")),
		"currency": _currency(), "pending": Protocol.as_int(wallet.get("pending"))})
	_test_badge.visible = Protocol.as_bool(_store.config().get("test_units"))
	var mode := MarketRules.mfa_mode(_store.state) if not _store.state.is_empty() else MarketRules.MFA_UNLOCKED
	_unlock.visible = mode != MarketRules.MFA_UNLOCKED
	_unlock.text = _translator.t("ui.market.auth.enable" if mode == MarketRules.MFA_UNENROLLED
		else "ui.market.auth.unlock")
	_unlock.disabled = _flow.is_busy()


func _flow_begin_auth() -> void:
	_flow.begin_auth()


func _on_state_changed() -> void:
	apply_texts()
	_flow.on_state_changed()
	# 서버 기능(`capabilities`)을 처음 알았거나 바뀌었으면 보던 탭을 그 기능으로 다시 요청한다
	var caps := JSON.stringify(_store.state.get("capabilities"))
	if visible and not _store.state.is_empty() and caps != _loaded_caps:
		_loaded_caps = caps
		if _tab == Tab.BROWSE:
			_browse.refresh()
		else:
			_read_mine()
		return
	# 다른 사람의 구매 등으로 보던 것이 바뀌었을 수 있다
	if visible and Protocol.as_bool(_store.state.get("dirty")):
		refresh_current()


## 흐름이 창을 닫으라고 한다(경매장이 닫혔다, 열기가 거절됐다). 마지막 안내는 탐험 화면 로그로 넘긴다
func _on_close_requested() -> void:
	var message := _notice_message
	close()
	var key := Protocol.as_string(message.get("key"))
	if not key.is_empty():
		notice_requested.emit(key, Protocol.as_dict(message.get("params")))


func _on_closed_by_server(reason: String) -> void:
	if not visible:
		return
	close()
	notice_requested.emit("ui.market.closed." + reason, {})


func _on_event(entry: Dictionary) -> void:
	var message := Protocol.as_dict(entry.get("message"))
	var key := Protocol.as_string(message.get("key"))
	if visible and key.begins_with("market."):
		_on_notice({"key": key, "params": Protocol.as_dict(message.get("params")), "good": true})


func _on_notice(message: Dictionary) -> void:
	_notice_message = message
	_render_notice()


func _render_notice() -> void:
	if _translator == null:
		return
	var key := Protocol.as_string(_notice_message.get("key"))
	var text := "" if key.is_empty() else _translator.t(key, Protocol.as_dict(_notice_message.get("params")))
	var good := key.begins_with("ui.market.done.") or key == MarketFlow.UNLOCKED_KEY \
		or Protocol.as_bool(_notice_message.get("good"))
	var colour := MarketView.GOOD if good else MarketView.WARN
	_notice.text = text
	_notice.add_theme_color_override("font_color", colour)
	if _overlay.is_active():
		_overlay.set_note(text, colour)


func _on_confirm_needed(intent: Dictionary) -> void:
	var text := _translator.t(Protocol.as_string(intent.get("text_key")),
		Protocol.as_dict(intent.get("text_params")))
	var price := Protocol.as_int(Protocol.as_dict(intent.get("text_params")).get("price"), -1)
	if price >= 0:
		var money := MarketView.money_note(_state.wallet, _store.config(), price)
		if not money.is_empty():
			text += " (%s)" % money
	if Protocol.as_bool(_store.config().get("test_units")):
		text += "\n" + _translator.t("ui.market.test_units_note")
	_overlay.show_confirm(_translator.t("ui.market.confirm.title"), text,
		_translator.t("ui.market.confirm.ok"), _translator.t("ui.market.confirm.cancel"))
	_render_notice()


func _on_auth_needed(mode: String, url: String) -> void:
	_account_url = url
	if mode == "enroll":
		_overlay.show_enroll(_translator.t("ui.market.enroll.title"), _translator.t("ui.market.enroll.text"),
			_translator.t("ui.market.enroll.open"), _translator.t("ui.market.close"))
	else:
		_overlay.show_code(_translator.t("ui.market.code.title"), _translator.t("ui.market.code.prompt"),
			_translator.t("ui.market.code.placeholder"), _translator.t("ui.market.code.submit"),
			_translator.t("ui.market.confirm.cancel"))
	_render_notice()


func _on_overlay_cancelled() -> void:
	if _overlay.mode() == MarketOverlay.Mode.CONFIRM:
		_flow.cancel_confirm()
	else:
		_flow.cancel_auth()
	_overlay.close()


## 웹 계정 화면을 기본 브라우저로 연다. 주소에 계정 정보나 토큰을 싣지 않는다(스킨 상점 [웹에서 충전] 과 같다)
func _open_account() -> void:
	if not _account_url.begins_with("https://"):
		return
	opened_url = _account_url
	if url_opener.is_valid():
		var result: Variant = url_opener.call(_account_url)
		if result is int and result != OK:
			push_warning("웹 계정 페이지를 열지 못했습니다: %d" % result)
