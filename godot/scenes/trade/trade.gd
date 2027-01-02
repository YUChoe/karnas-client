class_name TradeScreen
extends Control

## 상인과의 거래 창(item 322). 탐험 화면 전체를 덮는 막 위에 돌 판 창을 띄운다(경매장과 같은 모양).
## 상인의 행동 단추 [거래] 로 연다(`TradeEntry`, `TradeOpener`).
##
## 왼쪽은 상인의 물건(`TradeStock`), 가운데는 고른 것의 정보 창과 거래 단추(`TradeDeal`), 오른쪽은 내 장비 칸과
## 가방(`TradeBag`)이다. 사고판 뒤에도 창은 그대로이고 은화, 목록, 무게가 바로 바뀌며 결과는 아래 한 줄에 나온다.
##
## 값과 재고는 모두 서버의 `trade_state` 다. 요청을 보내면 답과 새 `trade_state` 가 올 때까지 거래 단추를 끈다.
## 값비싼 것을 팔 때만 한 번 더 묻는다(`TradeRules.is_precious`). 오른쪽 단추로 바로 팔 때도 묻는다.

signal open_changed(open: bool)
## 로그에 남길 안내(창이 닫히며 알릴 때)
signal notice_requested(key: String, params: Dictionary)

const MAX_SIZE := Vector2(1248, 704)
const FILL := 0.98
const FACE := 40.0
const PAD_NOTICE_HEIGHT := 52.0
## 창을 닫으며 로그에 까닭을 남기는 것
const CLOSED_NOTICES: Array[String] = ["moved", "combat", "dialogue", "npc_gone", "refused"]

@onready var _frame: PanelContainer = %Frame
@onready var _face_slot: HBoxContainer = %FaceSlot
@onready var _name: Label = %MerchantName
@onready var _merchant_silver: Label = %MerchantSilver
@onready var _you: Label = %YouLabel
@onready var _silver: Label = %MySilver
@onready var _weight: Label = %MyWeight
@onready var _close: Button = %TradeClose
@onready var _stock: TradeStock = %Stock
@onready var _deal: TradeDeal = %Deal
@onready var _bag: TradeBag = %Bag
@onready var _notice: Label = %TradeNotice
@onready var _hint: Label = %TradeHint

## 상인을 누른 뒤 창이 열리기까지(`TradeEntry` 가 넣는다)
var opener: TradeOpener = null

var _state: GameStateStore = null
var _store: TradeStore = null
var _translator: TranslatorService = null
var _sender: ActionSender = null
var _gate := false
var _npc_id := ""
var _npc_name: Variant = null
var _face := FaceView.new(FACE)
var _confirm := ConfirmationDialog.new()
## 확인을 기다리는 [묶음, 개수]
var _asked: Array = []
## 고른 묶음. key 가 사라지면 같은 물건(`_item_id`)을 다른 쪽에서 찾는다
var _side := ""
var _key := ""
var _item_id := ""
## 답을 기다리는 요청. 0 이면 없다
var _seq := 0
## 거래가 되었고 새 `trade_state` 를 기다린다
var _settling := false
## 이 창에서 판 것의 합계
var _sold := 0
## 아래 한 줄에 이어 적는 안내 [{key, params}]
var _notes: Array[Dictionary] = []
var _good := true


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_face_slot.add_child(_face)
	add_child(_confirm)
	_confirm.confirmed.connect(_on_confirmed)
	# 단추의 최소 크기는 대화상자가 테마 값으로 덮어쓴다
	_confirm.add_theme_constant_override("buttons_min_width", 120)
	_confirm.add_theme_constant_override("buttons_min_height", TradeDeal.TOUCH)
	_confirm.canceled.connect(func() -> void: _asked = [])
	TextSize.apply(_hint, 12)
	_hint.add_theme_color_override("font_color", MarketView.MUTED)
	resized.connect(_fit)
	_fit()
	_close.pressed.connect(close)
	_stock.lot_selected.connect(select)
	_stock.lot_quick.connect(quick)
	_bag.lot_selected.connect(select)
	_bag.lot_quick.connect(quick)
	_bag.worn_selected.connect(_select_worn)
	_deal.trade_pressed.connect(func() -> void: trade(selected_lot(), _deal.quantity))
	_deal.gear_pressed.connect(_on_gear_pressed)


func bind(state: GameStateStore, translator: TranslatorService, sender: ActionSender) -> void:
	_state = state
	_store = state.trade
	_translator = translator
	_sender = sender
	_stock.bind(translator)
	_bag.bind(translator)
	_deal.bind(state, translator)
	_store.state_changed.connect(_on_state_changed)
	_store.result_received.connect(_on_result)
	_store.closed_by_server.connect(_on_closed_by_server)
	_state.inventory_changed.connect(refresh)
	_state.player_changed.connect(refresh)
	_state.event_received.connect(_on_event)
	_translator.locale_changed.connect(func(_locale: String) -> void: refresh())
	_sender.request_rejected.connect(_on_rejected)
	_sender.request_settled.connect(_on_settled)
	_sender.request_timed_out.connect(_on_timed_out)


## 탐험 화면이 보이는가. 거짓이면 열 수 없고 열려 있으면 닫는다
func set_gate(open: bool) -> void:
	_gate = open
	if not open:
		close()


func can_open() -> bool:
	return not visible and _gate and _state != null and _state.trade_enabled()


## 상인 `npc_id` 와의 거래를 연다. 상태(`trade_state`)는 이미 받았다
func open(npc_id: String, _shown_name: String = "", _answer: Dictionary = {}) -> void:
	if not can_open():
		return
	_npc_id = npc_id
	var npc := Protocol.as_dict(_state.entities.get(npc_id))
	_npc_name = npc.get("name")
	_face.set_face(Faces.face_of(npc))
	_choose("", "", "")
	_sold = 0
	_end_wait()
	_notes = []
	_stock.filter().pick(TradeFilter.ALL)
	_bag.filter().pick(TradeFilter.ALL)
	visible = true
	_fit()
	refresh()
	open_changed.emit(true)


## 전투나 대화가 시작되면 서버가 스스로 닫고 까닭을 알린다. 이쪽에서 먼저 닫으면 그 까닭이 오지 않으므로 알리지 않는다
func close() -> void:
	var fighting := not _state.combat.is_empty() and not Protocol.as_bool(_state.combat.get("is_over"))
	_shut(not fighting and _state.dialogue.is_empty())


## tell: 서버에 알릴까. 서버가 먼저 닫았으면 알리지 않는다
func _shut(tell: bool) -> void:
	if not visible:
		return
	_asked = []
	_confirm.hide()
	visible = false
	if tell and _state.authenticated:
		_sender.send_action(TradeRules.VERB_CLOSE, _npc_id)
	open_changed.emit(false)


func handle_escape() -> bool:
	if not visible:
		return false
	close()
	return true


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or KeyBindings.is_typing(get_viewport()):
		return
	if event.is_action_pressed(KeyBindings.CLOSE):
		close()
	if is_inside_tree():
		get_viewport().set_input_as_handled()


func _fit() -> void:
	if _frame == null:
		return
	_frame.size = Vector2(minf(size.x * FILL, MAX_SIZE.x), minf(size.y * FILL, MAX_SIZE.y))
	_frame.position = ((size - _frame.size) / 2.0).floor()


# 그리기 -----------------------------------------------------------------------

func refresh() -> void:
	if not visible or _translator == null or _store.state.is_empty():
		return
	var trade_state := _store.state
	_name.text = _translator.pick(_npc_name)
	_merchant_silver.text = (_translator.t("ui.trade.no_limit") if trade_state.get("npc_silver") == null
		else _translator.t("ui.inventory.silver", {"silver": Protocol.as_int(trade_state.get("npc_silver"))}))
	_you.text = _translator.t("ui.trade.you")
	_silver.text = _translator.t("ui.inventory.silver", {"silver": Protocol.as_int(trade_state.get("silver"))})
	var carry := Protocol.as_dict(trade_state.get("carry"))
	_weight.text = _translator.t("ui.inventory.weight", {"current": Protocol.as_float(carry.get("current")),
		"max": Protocol.as_float(carry.get("max"))})
	_weight.add_theme_color_override("font_color", ItemCard.DOWN
		if Protocol.as_float(carry.get("current")) > Protocol.as_float(carry.get("max")) else MarketView.MUTED)
	_close.text = _translator.t("ui.market.close")
	_hint.text = "" if PadInput.using_pad else _translator.t("ui.trade.hint_touch" if DisplayServer.is_touchscreen_available()
		else "ui.trade.hint")
	# 패드의 조작 안내가 창 아래에 겹쳐 뜨므로 결과 줄을 그 위로 올린다
	_notice.custom_minimum_size.y = PAD_NOTICE_HEIGHT if PadInput.using_pad else 24.0
	_stock.refresh(trade_state, TradeRules.stock_lots(trade_state), EolRules.base_value(_state.player, "strength"), _sold)
	_bag.refresh(_state, TradeRules.bag_lots(_items(), _store.offers()))
	_refresh_deal()
	_render_notes()


func _refresh_deal(reveal: bool = false) -> void:
	var lot := selected_lot()
	_stock.mark(_key if _side == TradeRules.STOCK else "", reveal)
	_bag.mark(_key if _side == TradeRules.BAG else "", _key if _side == TradeRules.WORN else "", reveal)
	_deal.refresh(lot, _npc_name, is_busy())


func _items() -> Array:
	return Protocol.as_array(_state.inventory.get("items"))


# 고르기 -----------------------------------------------------------------------

func select(lot: Dictionary) -> void:
	if lot.is_empty():
		return
	if lot.get("side") != _side or lot.get("key") != _key:
		_deal.quantity = 1
	_choose(str(lot["side"]), str(lot["key"]), Protocol.as_string(Protocol.as_dict(lot.get("item")).get("id")))
	_refresh_deal(true)


func _select_worn(item_id: String) -> void:
	for item: Dictionary in _items():
		if item.get("id") == item_id:
			select(TradeRules.worn_lot(item, _store.offers()))


func _choose(side: String, key: String, item_id: String) -> void:
	_side = side
	_key = key
	_item_id = item_id


## 지금 고른 묶음. 사라졌으면 같은 물건을 장비 칸이나 가방에서 찾고(장착, 벗기), 거기도 없으면 고른 것을 푼다.
func selected_lot() -> Dictionary:
	if _side.is_empty():
		return {}
	if _side == TradeRules.STOCK:
		for lot: Dictionary in TradeRules.stock_lots(_store.state):
			if lot["key"] == _key:
				return lot
		_choose("", "", "")
		return {}
	var lots := TradeRules.bag_lots(_items(), _store.offers())
	if _side == TradeRules.BAG:
		for lot: Dictionary in lots:
			if lot["key"] == _key:
				return lot
	for item: Dictionary in _items():
		if item.get("id") != _item_id:
			continue
		if Protocol.as_bool(item.get("is_equipped")):
			_choose(TradeRules.WORN, _item_id, _item_id)
			return TradeRules.worn_lot(item, _store.offers())
		for lot: Dictionary in lots:
			if lot["key"] == TradeRules.key_of(item):
				_choose(TradeRules.BAG, str(lot["key"]), _item_id)
				return lot
	_choose("", "", "")
	return {}


# 거래 ------------------------------------------------------------------------

func is_busy() -> bool:
	return _seq != 0 or _settling


## 오른쪽 단추(패드 X): 하나, `whole` 이면 묶음 전부를 바로 거래한다
func quick(lot: Dictionary, whole: bool) -> void:
	select(lot)
	trade(selected_lot(), Protocol.as_int(lot.get("count"), 1) if whole else 1)


func trade(lot: Dictionary, amount: int) -> void:
	if lot.is_empty() or lot.get("side") == TradeRules.WORN or is_busy() or not Protocol.as_bool(lot.get("known")):
		return
	var blocked := TradeRules.blocked(lot, amount, _store.state, _npc_name)
	if not blocked.is_empty():
		_note(blocked, false)
		return
	if lot.get("side") == TradeRules.BAG and TradeRules.is_precious(lot):
		_ask(lot, amount)
	else:
		_send(lot, amount)


func _ask(lot: Dictionary, amount: int) -> void:
	_asked = [lot, amount]
	_confirm.title = _translator.t("ui.trade.confirm.title")
	_confirm.dialog_text = _translator.t("ui.trade.confirm.text" if amount == 1 else "ui.trade.confirm.text_many", {
		"name": ItemQuality.display_name(Protocol.as_dict(lot["item"]), _translator), "n": amount,
		"total": Protocol.as_int(lot["price"]) * amount})
	_confirm.ok_button_text = _translator.t("ui.trade.confirm.ok")
	_confirm.cancel_button_text = _translator.t("ui.pad.cancel")
	if is_inside_tree():
		_confirm.popup_centered()
		# 잘못 누른 Enter 가 팔지 않게 [취소] 에서 시작한다
		_confirm.get_cancel_button().grab_focus()


func _on_confirmed() -> void:
	if _asked.size() != 2 or not visible or is_busy():
		_asked = []
		return
	var lot := Protocol.as_dict(_asked[0])
	var amount := Protocol.as_int(_asked[1])
	_asked = []
	_send(lot, amount)


func _send(lot: Dictionary, amount: int) -> void:
	_seq = _sender.send_action(TradeRules.VERB_BUY if lot.get("side") == TradeRules.STOCK else TradeRules.VERB_SELL, _npc_id,
		TradeRules.params_of(lot, amount, _store.revision()))
	if _seq == 0:
		_note({"key": "ui.market.send_failed"}, false)
	else:
		_notes = []
		_render_notes()
	_refresh_deal()


func _on_gear_pressed() -> void:
	var verb := _deal.gear_verb()
	if not verb.is_empty() and not is_busy():
		_sender.send_action(verb, _item_id)


func _end_wait() -> void:
	_seq = 0
	_settling = false


# 서버의 답 ----------------------------------------------------------------------

func _on_state_changed() -> void:
	if not visible:
		return
	if _store.state.is_empty():
		_shut(false)
		return
	_settling = false
	refresh()


func _on_result(payload: Dictionary) -> void:
	if not visible:
		return
	_end_wait()
	_settling = true
	var sold: bool = payload.get("kind") == "sell"
	var total := Protocol.as_int(payload.get("total"))
	var count := Protocol.as_int(payload.get("quantity"), 1)
	if sold:
		_sold += total
	_note({"key": ("ui.trade.done.sell" if sold else "ui.trade.done.buy") + ("" if count == 1 else "_many"),
		"params": {"name": payload.get("name"), "n": count, "total": total}}, true)
	_deal.quantity = 1


## 산 것의 실제 등급이 밝혀졌다. 창이 로그를 가리므로 결과 줄에 이어 적는다
func _on_event(entry: Dictionary) -> void:
	var message := Protocol.as_dict(entry.get("message"))
	if visible and message.get("key") == ItemQuality.REVEALED_KEY:
		_notes.append(ItemQuality.revealed_message(message))
		_render_notes()


func _on_rejected(seq: int, payload: Dictionary) -> void:
	if seq == 0 or seq != _seq or not visible:
		return
	_end_wait()
	var message := RejectionPolicy.notice_message(payload)
	if message.is_empty():
		message = {"key": "ui.trade.failed"}
	# 서버에는 열린 거래가 없다
	if payload.get("reason_code") == Protocol.WRONG_STATE:
		_shut(false)
		notice_requested.emit(Protocol.as_string(message.get("key")), Protocol.as_dict(message.get("params")))
		return
	_note(message, false)
	_refresh_deal()


func _on_settled(seq: int, _label: String, message_type: String) -> void:
	if seq != 0 and seq == _seq and message_type == Protocol.ERROR:
		_end_wait()
		_note({"key": "ui.trade.failed"}, false)
		_refresh_deal()


func _on_timed_out(seq: int, _label: String) -> void:
	if seq != 0 and seq == _seq:
		_end_wait()
		_note({"key": NpcWindowOpener.TIMEOUT_KEY}, false)
		_refresh_deal()


## 전투가 시작되면 화면이 먼저 바뀌어 창은 이미 닫혀 있다(`set_gate`). 그때도 까닭은 알린다
func _on_closed_by_server(reason: String) -> void:
	_shut(false)
	if CLOSED_NOTICES.has(reason):
		notice_requested.emit("ui.trade.closed." + reason, {"name": _npc_name})


func _note(message: Dictionary, good: bool) -> void:
	_notes = [message]
	_good = good
	_render_notes()


func _render_notes() -> void:
	if _translator == null:
		return
	var parts: PackedStringArray = []
	for message: Dictionary in _notes:
		parts.append(_translator.t(Protocol.as_string(message.get("key")), Protocol.as_dict(message.get("params"))))
	_notice.text = "  ".join(parts)
	_notice.add_theme_color_override("font_color", MarketView.GOOD if _good else MarketView.WARN)


# 패드와 키보드(`TradePad`)가 쓰는 것 ------------------------------------------------

func stock() -> TradeStock:
	return _stock


func bag() -> TradeBag:
	return _bag


func deal() -> TradeDeal:
	return _deal


func confirm_dialog() -> ConfirmationDialog:
	return _confirm


func side() -> String:
	return _side


func key() -> String:
	return _key


func select_worn(item_id: String) -> void:
	_select_worn(item_id)
