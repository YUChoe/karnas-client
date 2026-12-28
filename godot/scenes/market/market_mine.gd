class_name MarketMine
extends ScrollContainer

## 내 경매 쪽: 내 등록(취소), 내 입찰, 수령함(수령). `market_mine` 를 그대로 보인다.
##
## 취소와 수령은 직접 보내지 않고 신호로 창에 알린다. 창이 2단계 인증을 거쳐 보낸다(`MarketFlow`).
## 입찰이 있는 등록은 서버가 취소를 거절하므로(`HAS_BIDS`) 단추를 잠그고 이유를 적는다.

signal cancel_requested(listing: Dictionary)
## 수령함 묶음 `{rows, ...}` 하나를 누른 것. 묶음 안의 행을 차례로 받는다(서버는 행마다만 받는다)
signal claim_requested(group: Dictionary)

const ROW_HEIGHT := 40.0
const ICON_EDGE := 30
const COL_STATE := 110.0
const COL_TIME := 86.0
const COL_PRICE := 80.0

var _store: MarketStore = null
var _translator: TranslatorService = null
var _flow: MarketFlow = null
var _body := VBoxContainer.new()
var _buttons: Array[Button] = []


func bind(store: MarketStore, translator: TranslatorService, flow: MarketFlow) -> void:
	_store = store
	_translator = translator
	_flow = flow
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 4)
	add_child(_body)
	_store.mine_changed.connect(render)
	_flow.busy_changed.connect(_on_busy_changed)
	_translator.locale_changed.connect(func(_locale: String) -> void: render())
	render()


func _on_busy_changed(busy: bool) -> void:
	for button: Button in _buttons:
		if is_instance_valid(button):
			button.disabled = busy or button.has_meta("locked")


func render() -> void:
	if _translator == null:
		return
	MarketView.clear(_body)
	_buttons.clear()
	var now := Time.get_unix_time_from_system()
	var listings := Protocol.as_array(_store.mine.get("listings"))
	var bids := Protocol.as_array(_store.mine.get("bids"))
	var claims := Protocol.as_array(_store.mine.get("claims"))
	_section("ui.market.mine.listings", listings.size())
	if listings.is_empty():
		_body.add_child(_none("ui.market.mine.no_listings"))
	for raw: Variant in listings:
		_body.add_child(_listing_row(Protocol.as_dict(raw), now))
	_section("ui.market.mine.bids", bids.size())
	if bids.is_empty():
		_body.add_child(_none("ui.market.mine.no_bids"))
	for raw: Variant in bids:
		_body.add_child(_bid_row(Protocol.as_dict(raw), now))
	_section("ui.market.mine.claims", claims.size())
	if claims.is_empty():
		_body.add_child(_none("ui.market.mine.no_claims"))
	for group: Dictionary in MarketUnits.group_claims(claims):
		_body.add_child(_claim_row(group))


func _section(key: String, count: int) -> void:
	var title := MarketView.gold_title(_translator.t(key, {"n": count}))
	title.add_theme_constant_override("line_spacing", 0)
	_body.add_child(title)


func _none(key: String) -> Label:
	return MarketView.label(_translator.t(key), MarketView.MUTED)


func _line() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.y = ROW_HEIGHT
	var style := StyleBoxFlat.new()
	style.bg_color = MarketView.ROW_BG
	style.border_color = MarketView.LINE
	style.set_border_width_all(1)
	style.set_content_margin_all(5)
	panel.add_theme_stylebox_override("panel", style)
	return panel


func _row_box(panel: PanelContainer, item: Dictionary, title: String) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	panel.add_child(line)
	line.add_child(MarketView.icon_box(item, ICON_EDGE, _translator))
	var name := MarketView.clipped(title, 0, MarketView.quality_colour(item))
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.add_child(name)
	return line


func _time_text(ends_at: String, now: float) -> String:
	var left := MarketRules.remaining(ends_at, now)
	return _translator.t(Protocol.as_string(left.get("key")), Protocol.as_dict(left.get("params")))


func _listing_row(listing: Dictionary, now: float) -> Control:
	var panel := _line()
	var name := ItemQuality.display_name(listing, _translator)
	var quantity := Protocol.as_int(listing.get("quantity"), 1)
	var is_unit := Protocol.as_string(listing.get("mode")) == MarketRules.MODE_UNIT
	var line := _row_box(panel, listing, name if quantity <= 1 or is_unit else "%s ×%d" % [name, quantity])
	var status := Protocol.as_string(listing.get("status"))
	var is_open := status == "open"
	var state_text := _translator.t("ui.market.mine.status." + status)
	var state_width := COL_STATE
	if Protocol.as_string(listing.get("mode")) == MarketRules.MODE_AUCTION and is_open:
		state_text = _translator.t("ui.market.row.bids", {"n": Protocol.as_int(listing.get("bid_count"))})
	elif is_unit:
		# 개당 가격 등록: 남은 수와 처음 올린 수. 끝난 뒤에는 팔린 수(처음 수 - 남은 수)를 적는다.
		# 취소로 돌아온 수가 처음 수로 오해되지 않게 한다. 서버가 `remaining` 을 보낼 때만 계산한다
		if is_open:
			state_text = _translator.t("ui.market.mine.units_left", {"left": Protocol.as_int(listing.get("remaining")),
				"total": quantity})
		elif listing.has("remaining") and status != "sold":
			state_text = _translator.t("ui.market.mine.units_done", {"state": state_text,
				"sold": clampi(quantity - Protocol.as_int(listing.get("remaining")), 0, quantity), "total": quantity})
			state_width += COL_TIME + 10.0
		else:
			state_text = "%s ×%d" % [state_text, quantity]
	line.add_child(MarketView.cell(state_text, state_width, MarketView.MUTED))
	if state_width == COL_STATE:
		line.add_child(MarketView.cell(_time_text(Protocol.as_string(listing.get("ends_at")), now) if is_open else "",
			COL_TIME))
	var price_text := str(MarketRules.shown_price(listing))
	if is_unit:
		price_text = _translator.t("ui.market.row.unit_each", {"n": price_text})
	line.add_child(MarketView.cell(price_text, COL_PRICE, MarketView.GOLD, HORIZONTAL_ALIGNMENT_RIGHT))
	if is_open:
		var cancel := MarketView.button(_translator.t("ui.market.mine.cancel"),
			func() -> void: cancel_requested.emit(listing))
		if MarketRules.has_bids(listing):
			cancel.set_meta("locked", true)
			cancel.tooltip_text = _translator.t("ui.market.mine.has_bids")
		cancel.disabled = _flow.is_busy() or cancel.has_meta("locked")
		MarketPad.key(cancel, MarketPad.MINE + Protocol.as_string(listing.get("id")), false)
		_buttons.append(cancel)
		line.add_child(cancel)
	return panel


func _bid_row(bid: Dictionary, now: float) -> Control:
	var panel := _line()
	var row_item := {"name": bid.get("name"), "template_id": bid.get("template_id"), "quality": bid.get("quality")}
	var quantity := Protocol.as_int(bid.get("quantity"), 1)
	var bid_name := ItemQuality.display_name(row_item, _translator)
	var line := _row_box(panel, row_item, bid_name if quantity <= 1 else "%s ×%d" % [bid_name, quantity])
	var state := Protocol.as_string(bid.get("state"))
	var colour: Color = MarketView.GOOD if state == "leading" or state == "won" else MarketView.WARN
	line.add_child(MarketView.cell(_translator.t("ui.market.mine.bid_state." + state), COL_STATE, colour))
	line.add_child(MarketView.cell(_time_text(Protocol.as_string(bid.get("ends_at")), now)
		if state == "leading" or state == "outbid" else "", COL_TIME))
	line.add_child(MarketView.cell(str(Protocol.as_int(bid.get("amount"))), COL_PRICE, MarketView.GOLD,
		HORIZONTAL_ALIGNMENT_RIGHT))
	return panel


func _claim_row(group: Dictionary) -> Control:
	var panel := _line()
	var quantity := Protocol.as_int(group.get("quantity"), 1)
	var row_item := {"name": group.get("name"), "template_id": group.get("template_id"), "quality": group.get("quality")}
	var name := ItemQuality.display_name(row_item, _translator)
	var line := _row_box(panel, row_item, name if quantity <= 1 else "%s ×%d" % [name, quantity])
	var take := MarketView.button(_translator.t("ui.market.mine.claim"),
		func() -> void: claim_requested.emit(group))
	take.disabled = _flow.is_busy()
	MarketPad.key(take, MarketPad.MINE + "claim" + Protocol.as_string(group.get("template_id")) + str(group.get("quality")), false)
	_buttons.append(take)
	line.add_child(take)
	return panel
