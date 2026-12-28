class_name ShopScreen
extends VBoxContainer

## 치장 상점과 장착 화면(서버 wallet R5, R7.9, R8.4, tasks W2.5, W3.4).
##
## 잔액(보류·입찰 묶음·빚), 슬롯별 스킨, 가격과 실제 통화 환산값을 보인다. 구매와 유료 교체는
## 비용과 환산값을 보이고 확인받은 뒤 보낸다. 서버가 `COST_CHANGED` 로 비용을 고치면 새 비용으로
## 다시 확인받는다. 충전은 하지 않는다. "웹에서 충전" 버튼은 웹 계정 페이지를 기본 브라우저
## (웹 클라이언트는 새 탭)로 열 뿐이고 계정 정보나 토큰을 싣지 않는다(O10).

signal closed()
signal action_requested(verb: String, target_id: String, params: Dictionary)

const VERB_BUY := "skin_buy"
const VERB_EQUIP := "skin_equip"
const SWATCH_SIZE := Vector2(18, 18)

var _state: GameStateStore = null
var _translator: TranslatorService = null
var _config: ClientConfig = null
## 확인 대화상자가 받아들여지면 보낼 것 {verb, params}
var _pending: Dictionary = {}

var _title := Label.new()
var _close := Button.new()
var _balance := Label.new()
var _balance_more := Label.new()
var _debt := Label.new()
var _topup := Button.new()
var _topup_note := Label.new()
var _hide := CheckBox.new()
var _list := VBoxContainer.new()
var _notice := Label.new()
var _confirm := ConfirmationDialog.new()


func _ready() -> void:
	var header := HBoxContainer.new()
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title)
	header.add_child(_topup)
	header.add_child(_close)
	add_child(header)
	for label: Label in [_balance, _balance_more, _debt, _topup_note, _notice]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_debt.add_theme_color_override("font_color", Color("f2a56b"))
	add_child(_balance)
	add_child(_balance_more)
	add_child(_debt)
	add_child(_topup_note)
	add_child(_hide)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	add_child(scroll)
	add_child(_notice)
	add_child(_confirm)
	_close.pressed.connect(func() -> void: closed.emit())
	_topup.pressed.connect(_on_topup)
	_hide.toggled.connect(_on_hide_toggled)
	_confirm.confirmed.connect(_on_confirmed)


func bind(state: GameStateStore, translator: TranslatorService, config: ClientConfig) -> void:
	_state = state
	_translator = translator
	_config = config
	Appearance.hidden = config.hide_skins
	_hide.set_pressed_no_signal(config.hide_skins)
	var wallet := _state.wallet
	wallet.balance_changed.connect(_refresh)
	wallet.skins_changed.connect(_refresh)
	wallet.catalog_changed.connect(_refresh)
	_state.event_received.connect(_on_event)
	_translator.locale_changed.connect(func(_l: String) -> void: _refresh())
	_refresh()


## 패드 처음 포커스(게임패드 4단계): 목록의 누를 수 있는 첫 단추, 없으면 [닫기].
func pad_first() -> Control:
	for found: Node in _list.find_children("*", "Button", true, false):
		var button: Button = found
		if button.visible and not button.disabled and not button.is_queued_for_deletion():
			return button
	return _close


func on_opened() -> void:
	_notice.text = ""
	_refresh()


## 서버 거절. 상점이 떠 있으면 이 안내 줄 한 곳에만 남는다(`RejectionPolicy.handled_by_shop`).
## 서버 문구가 없으면 사유 코드별 일반 문구다. 비용이 바뀌었으면 새 비용으로 다시 확인받는다
func on_rejected(payload: Dictionary) -> void:
	if not visible:
		return
	var verb := Protocol.as_string(payload.get("verb"))
	if verb != VERB_BUY and verb != VERB_EQUIP:
		return
	var message := Protocol.as_dict(payload.get("message"))
	_notice.text = _translator.render(RejectionPolicy.notice_message(payload))
	if Protocol.as_string(payload.get("reason_code")) == Protocol.COST_CHANGED and not _pending.is_empty():
		var params := Protocol.as_dict(_pending.get("params")).duplicate()
		params["expected_cost"] = Protocol.as_int(Protocol.as_dict(message.get("params")).get("cost"), 0)
		_ask_swap(Protocol.as_string(params.get("id")), params)


func _t(key: String, params: Dictionary = {}) -> String:
	return _translator.t(key, params) if _translator != null else key


func _currency() -> String:
	return _t("premium.name")


func _price_text(units: int) -> String:
	return _t("ui.shop.price", {"price": units, "currency": _currency(), "money": _state.wallet.money_text(units)})


func _refresh() -> void:
	if _state == null or _translator == null:
		return
	var wallet := _state.wallet
	var bal := wallet.balance
	_title.text = _t("ui.shop.title")
	_close.text = _t("ui.shop.close")
	_topup.text = _t("ui.shop.topup")
	_topup.disabled = Protocol.as_string(wallet.catalog.get("account_url")).is_empty()
	_topup_note.text = _t("ui.shop.topup_note")
	_hide.text = _t("ui.shop.hide_skins")
	_balance.text = _t("ui.shop.balance", {"available": wallet.available(), "currency": _currency(),
		"money": wallet.money_text(wallet.available())})
	_balance_more.text = _t("ui.shop.balance_more", {"pending": Protocol.as_int(bal.get("pending")),
		"reserved": Protocol.as_int(bal.get("reserved"))})
	var negative := Protocol.as_int(bal.get("negative"))
	_debt.visible = negative > 0
	_debt.text = _t("ui.shop.debt", {"negative": negative})
	_render_list()


func _render_list() -> void:
	for child: Node in _list.get_children():
		child.queue_free()
	var wallet := _state.wallet
	if wallet.skins_by_id.is_empty():
		var empty := Label.new()
		empty.text = _t("ui.shop.empty")
		_list.add_child(empty)
		return
	for slot: String in WalletStore.SLOTS:
		var header := Label.new()
		header.text = _t("ui.shop.slot." + slot)
		header.add_theme_color_override("font_color", Color("c8b48a"))
		_list.add_child(header)
		for raw: Variant in Protocol.as_array(wallet.catalog.get("skins")):
			var skin := Protocol.as_dict(raw)
			if Protocol.as_string(skin.get("slot")) == slot:
				_list.add_child(_row(skin))


func _row(skin: Dictionary) -> Control:
	var wallet := _state.wallet
	var skin_id := Protocol.as_string(skin.get("id"))
	var slot := Protocol.as_string(skin.get("slot"))
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = _translator.pick(skin.get("name"))
	label.custom_minimum_size.x = 200
	var colour := Protocol.as_string(skin.get("value"))
	if slot == "name_color" and Color.html_is_valid(colour):
		label.add_theme_color_override("font_color", Color.html(colour))
	if slot == "tint" and Color.html_is_valid(colour):
		var swatch := ColorRect.new()
		swatch.color = Color.html(colour)
		swatch.custom_minimum_size = SWATCH_SIZE
		row.add_child(swatch)
	row.add_child(label)
	var info := Label.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.text = _info_text(skin)
	row.add_child(info)
	var owned := wallet.owned_entry(skin_id)
	if owned.is_empty():
		if Protocol.as_bool(skin.get("on_sale")) and not Protocol.as_bool(skin.get("free")):
			row.add_child(_button(_t("ui.shop.buy"), _ask_buy.bind(skin)))
	elif Protocol.as_string(owned.get("status")) == "listed":
		var listed := Label.new()
		listed.text = _t("ui.shop.listed")
		row.add_child(listed)
	elif wallet.equipped_id(slot) == skin_id:
		var on := Label.new()
		on.text = _t("ui.shop.equipped")
		row.add_child(on)
		row.add_child(_button(_t("ui.shop.unequip"), _send_equip.bind({"slot": slot, "id": null})))
	else:
		row.add_child(_button(_t("ui.shop.equip"), _equip.bind(skin_id, slot)))
	return row


func _info_text(skin: Dictionary) -> String:
	var parts: Array[String] = []
	if Protocol.as_bool(skin.get("free")):
		parts.append(_t("ui.shop.free"))
	else:
		parts.append(_price_text(Protocol.as_int(skin.get("price"))))
		parts.append(_t("ui.shop.swap_cost", {"cost": Protocol.as_int(skin.get("swap_cost"))}))
	if not Protocol.as_bool(skin.get("on_sale")) and not Protocol.as_bool(skin.get("free")):
		parts.append(_t("ui.shop.not_on_sale"))
	if Protocol.as_bool(skin.get("creator")):
		parts.append(_t("ui.shop.creator"))
	return " · ".join(parts)


func _button(text: String, on_pressed: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(on_pressed)
	return button


func _ask_buy(skin: Dictionary) -> void:
	var price := Protocol.as_int(skin.get("price"))
	_pending = {"verb": VERB_BUY, "params": {"id": Protocol.as_string(skin.get("id"))}}
	_show_confirm(_t("ui.shop.confirm_buy", {"name": _translator.pick(skin.get("name")), "price": price,
		"currency": _currency(), "money": _state.wallet.money_text(price)}))


func _equip(skin_id: String, slot: String) -> void:
	var cost := _state.wallet.swap_cost(slot, skin_id)
	var params := {"slot": slot, "id": skin_id, "expected_cost": cost}
	if cost > 0:
		_ask_swap(skin_id, params)
	else:
		_send_equip(params)


func _ask_swap(skin_id: String, params: Dictionary) -> void:
	var cost := Protocol.as_int(params.get("expected_cost"))
	if cost <= 0:
		_send_equip(params)
		return
	_pending = {"verb": VERB_EQUIP, "params": params}
	var skin := Protocol.as_dict(_state.wallet.skins_by_id.get(skin_id))
	_show_confirm(_t("ui.shop.confirm_swap", {"name": _translator.pick(skin.get("name")), "cost": cost,
		"currency": _currency(), "money": _state.wallet.money_text(cost)}))


func _show_confirm(text: String) -> void:
	_confirm.title = _t("ui.shop.confirm_title")
	_confirm.ok_button_text = _t("ui.shop.confirm_ok")
	_confirm.cancel_button_text = _t("ui.shop.confirm_cancel")
	_confirm.dialog_text = text
	_confirm.popup_centered()


func _on_confirmed() -> void:
	if _pending.is_empty():
		return
	action_requested.emit(Protocol.as_string(_pending.get("verb")), "", Protocol.as_dict(_pending.get("params")))


func _send_equip(params: Dictionary) -> void:
	_pending = {"verb": VERB_EQUIP, "params": params}
	action_requested.emit(VERB_EQUIP, "", params)


func _on_event(entry: Dictionary) -> void:
	var message := Protocol.as_dict(entry.get("message"))
	var key := Protocol.as_string(message.get("key"))
	if not key.begins_with("wallet."):
		return
	var params := Protocol.as_dict(message.get("params"))
	if key == "wallet.skin_equipped" and Protocol.as_int(params.get("cost")) > 0:
		_state.wallet.note_paid_swap(Protocol.as_string(params.get("slot")))
	_pending = {}
	_notice.text = _translator.render(message)


func _on_topup() -> void:
	var url := Protocol.as_string(_state.wallet.catalog.get("account_url"))
	if url.begins_with("https://"):
		var opened := OS.shell_open(url)
		if opened != OK:
			push_warning("웹 계정 페이지를 열지 못했습니다: %d" % opened)


func _on_hide_toggled(on: bool) -> void:
	Appearance.hidden = on
	_config.hide_skins = on
	_config.save()
	# 방 목록과 아이소 이름표를 다시 그린다
	_state.entities_changed.emit()
