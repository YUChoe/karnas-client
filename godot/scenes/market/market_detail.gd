class_name MarketDetail
extends VBoxContainer

## 둘러보기 오른쪽 상세. 등록 하나(즉시 구매, 입찰)와 개당 가격 묶음(사다리, 수량, 합계)을 그린다.
##
## 값은 `market_listing`(상세), `market_price`(시세), 상태의 `favorites` 그대로다. 사기와 입찰은 직접 보내지
## 않고 신호로 창에 알린다(창이 2단계 인증과 확인을 거친다, `MarketFlow`).
## 개당 가격 사기는 사다리로 싼 것부터 채운 합계를 미리 계산해 보이고 `expected_total` 로 보낸다.

signal buy_requested(listing: Dictionary)
signal bid_requested(listing: Dictionary, amount: int)
signal buy_units_requested(template_id: String, name_text: String, quantity: int, total: int)
signal favorite_requested(template_id: String, on: bool)

## 사다리 줄을 이만큼까지 그린다(넘으면 "…")
const LADDER_ROWS := 5
const MAX_AMOUNT := 2000000000.0

var _store: MarketStore = null
var _translator: TranslatorService = null
var _flow: MarketFlow = null
var _entry: Dictionary = {}
var _bid_spin := SpinBox.new()
var _qty_spin := SpinBox.new()
var _actions: Array[Button] = []
## 합계 줄을 그릴 자리(수량이 바뀔 때마다 다시 그린다)
var _summary: VBoxContainer = null
var _buy_units: Button = null


func _init() -> void:
	add_theme_constant_override("separation", 5)
	_bid_spin.step = 1
	_bid_spin.rounded = true
	_bid_spin.max_value = MAX_AMOUNT
	_qty_spin.step = 1
	_qty_spin.rounded = true
	_qty_spin.min_value = 1


func bind(store: MarketStore, translator: TranslatorService, flow: MarketFlow) -> void:
	_store = store
	_translator = translator
	_flow = flow
	_qty_spin.value_changed.connect(func(_v: float) -> void: _render_summary())
	_flow.busy_changed.connect(func(busy: bool) -> void:
		for button: Button in _actions:
			if is_instance_valid(button):
				button.disabled = busy or button.has_meta("locked"))


func entry() -> Dictionary:
	return _entry


## 고른 줄(등록 행이나 개당 가격 묶음 줄)을 보인다. 빈 사본이면 안내 문구다
func show_entry(entry: Dictionary) -> void:
	_entry = entry
	refresh()


func refresh() -> void:
	if _translator == null:
		return
	# 입력 칸은 다시 쓰므로 지우기 전에 떼어 둔다
	for spin: SpinBox in [_bid_spin, _qty_spin]:
		if spin.get_parent() != null:
			spin.get_parent().remove_child(spin)
	MarketView.clear(self)
	_actions.clear()
	_buy_units = null
	if _entry.is_empty():
		add_child(MarketView.wrapped(_translator.t("ui.market.detail.empty"), MarketView.MUTED))
		return
	if Protocol.as_string(_entry.get("mode")) == MarketRules.MODE_UNIT_GROUP:
		_render_group()
	else:
		_render_listing()


## 같은 등록의 상세 응답이 오면 그것이 이긴다(`market_listing`)
func _full() -> Dictionary:
	var fresh := Protocol.as_dict(_store.listing.get("listing"))
	if not fresh.is_empty() and Protocol.as_string(fresh.get("id")) == Protocol.as_string(_entry.get("id")):
		return _store.listing
	return {}


func _head(item: Dictionary, name_text: String, colour: Color, template_id: String) -> void:
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	head.add_child(MarketView.icon_box(item, 44, _translator))
	var title := MarketView.wrapped(name_text, colour)
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(title)
	if _store.has_capability("favorites") and not template_id.is_empty():
		var on := _store.is_favorite(template_id)
		var star := StarButton.new(30.0)
		star.on = on
		star.pressed.connect(func() -> void: favorite_requested.emit(template_id, not on))
		star.tooltip_text = _translator.t("ui.market.favorite.off" if on else "ui.market.favorite.on")
		head.add_child(star)
	add_child(head)


func _info(full: Dictionary, item: Dictionary) -> void:
	var stats := ItemQuality.detail_text(item, _translator) if not item.is_empty() else ""
	if not stats.is_empty():
		add_child(MarketView.wrapped(stats, MarketView.MUTED, 12))
	var description := _translator.pick(full.get("description"))
	if not description.is_empty():
		add_child(MarketView.wrapped(description, MarketView.MUTED, 12))
	var required := Protocol.as_int(full.get("required_str"))
	if required > 0:
		var fits := Protocol.as_bool(full.get("can_wear"))
		add_child(MarketView.wrapped(
			_translator.t("ui.market.detail.str_need", {"n": required}) + " · "
			+ _translator.t("ui.market.detail.can_wear" if fits else "ui.market.detail.cannot_wear"),
			MarketView.GOOD if fits else MarketView.WARN, 12))


func _price_block(template_id: String, quality: int) -> void:
	var view := MarketPriceView.build(_translator, _store, template_id, quality)
	if view.visible:
		add_child(MarketView.divider())
		add_child(view)


# 등록 하나

func _render_listing() -> void:
	var full := _full()
	var listing := _entry.merged(Protocol.as_dict(full.get("listing")), true)
	var item := Protocol.as_dict(full.get("item"))
	var template := Protocol.as_string(listing.get("template_id"))
	_head(item if not item.is_empty() else listing, ItemQuality.display_name(listing, _translator),
		MarketView.quality_colour(listing), template)
	_info(full, item)
	_price_block(template, ItemQuality.of(listing) if listing.get("quality") != null else -1)
	add_child(MarketView.divider())
	var left := MarketRules.remaining(Protocol.as_string(listing.get("ends_at")), Time.get_unix_time_from_system())
	var mode := Protocol.as_string(listing.get("mode"))
	var quantity := Protocol.as_int(listing.get("quantity"), 1)
	if mode == MarketRules.MODE_UNIT:
		quantity = Protocol.as_int(listing.get("remaining"))
	add_child(MarketView.wrapped(_translator.t("ui.market.detail.qty", {"n": quantity})))
	add_child(MarketView.wrapped(_translator.t("ui.market.detail.time", {
		"time": _translator.t(Protocol.as_string(left.get("key")), Protocol.as_dict(left.get("params")))})))
	if Protocol.as_bool(listing.get("closing")):
		add_child(MarketView.wrapped(_translator.t("ui.market.detail.closing"), MarketView.WARN))
	elif Protocol.as_bool(listing.get("mine")):
		add_child(MarketView.wrapped(_translator.t("ui.market.detail.own"), MarketView.MUTED))
	elif mode == MarketRules.MODE_AUCTION:
		_render_auction(listing)
	elif mode == MarketRules.MODE_FIXED:
		add_child(MarketView.wrapped(MarketView.coins(_translator, Protocol.as_int(listing.get("price"))), MarketView.GOLD))
		_add_action(_translator.t("ui.market.detail.buy"), func() -> void: buy_requested.emit(listing))


func _render_auction(listing: Dictionary) -> void:
	var current: Variant = listing.get("current_bid")
	if current == null:
		add_child(MarketView.wrapped(_translator.t("ui.market.detail.start_price",
			{"n": Protocol.as_int(listing.get("start_price"))}), MarketView.GOLD))
	else:
		add_child(MarketView.wrapped(_translator.t("ui.market.detail.current_bid",
			{"n": Protocol.as_int(current)}), MarketView.GOLD))
	if Protocol.as_bool(listing.get("leading")):
		add_child(MarketView.wrapped(_translator.t("ui.market.detail.leading"), MarketView.GOOD))
	var minimum := Protocol.as_int(listing.get("min_bid"), Protocol.as_int(listing.get("start_price")))
	add_child(MarketView.wrapped(_translator.t("ui.market.detail.min_bid", {"n": minimum})))
	_bid_spin.min_value = minimum
	_bid_spin.value = minimum
	MarketPad.key(_bid_spin.get_line_edit(), MarketPad.action_key(Protocol.as_string(_entry.get("id")), "bid"), false)
	add_child(_bid_spin)
	_add_action(_translator.t("ui.market.detail.bid"), func() -> void: bid_requested.emit(listing, int(_bid_spin.value)))


# 개당 가격 묶음

func _group_ladder() -> Dictionary:
	return Protocol.as_dict(_store.ladders.get(Protocol.as_string(_entry.get("template_id"))))


func _render_group() -> void:
	var template := Protocol.as_string(_entry.get("template_id"))
	var full := _group_ladder()
	_head(_entry, ItemQuality.display_name(_entry, _translator), MarketView.quality_colour(_entry), template)
	_info(full, {})
	_price_block(template, -1)
	add_child(MarketView.divider())
	var ladder := Protocol.as_array(full.get("ladder"))
	var available := Protocol.as_int(full.get("available"))
	if full.is_empty():
		add_child(MarketView.wrapped(_translator.t("ui.market.price.loading"), MarketView.MUTED, 12))
		return
	add_child(MarketView.wrapped(_translator.t("ui.market.units.ladder_title", {"n": available}), MarketView.MUTED, 12))
	var sums := MarketUnits.cumulative(ladder)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 0)
	for index: int in range(mini(ladder.size(), LADDER_ROWS)):
		var step := Protocol.as_dict(ladder[index])
		grid.add_child(MarketView.label(_translator.t("ui.market.units.each", {"n": Protocol.as_int(step.get("unit_price"))}), null, 13))
		var quantity := MarketView.label("×%d" % Protocol.as_int(step.get("quantity")), null, 13)
		quantity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		quantity.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		grid.add_child(quantity)
		grid.add_child(MarketView.label("(%d)" % sums[index], MarketView.MUTED, 12))
	add_child(grid)
	if ladder.size() > LADDER_ROWS:
		add_child(MarketView.label("…", MarketView.MUTED, 12))
	if available <= 0:
		add_child(MarketView.wrapped(_translator.t("ui.market.units.none"), MarketView.WARN))
		return
	var row := HBoxContainer.new()
	row.add_child(MarketView.label(_translator.t("ui.market.units.quantity")))
	row.add_child(MarketView.spacer())
	_qty_spin.max_value = available
	_qty_spin.value = clampf(_qty_spin.value, 1.0, float(available))
	MarketPad.key(_qty_spin.get_line_edit(), MarketPad.action_key(Protocol.as_string(_entry.get("id")), "qty"), false)
	row.add_child(_qty_spin)
	add_child(row)
	_summary = VBoxContainer.new()
	_summary.add_theme_constant_override("separation", 0)
	add_child(_summary)
	_buy_units = _add_action("", func() -> void: _on_buy_units())
	_render_summary()


## 수량에 맞춰 싼 것부터 채운 줄과 합계를 다시 그린다
func _render_summary() -> void:
	if _buy_units == null or _summary == null or not is_instance_valid(_summary):
		return
	MarketView.clear(_summary)
	var quantity := int(_qty_spin.value)
	var filled := MarketUnits.fill(Protocol.as_array(_group_ladder().get("ladder")), quantity)
	var lines := Protocol.as_array(filled.get("lines"))
	for index: int in range(mini(lines.size(), 4)):
		var line := Protocol.as_dict(lines[index])
		_summary.add_child(MarketView.label("%d × %d = %d" % [Protocol.as_int(line.get("unit_price")),
			Protocol.as_int(line.get("quantity")), Protocol.as_int(line.get("cost"))], MarketView.MUTED, 12))
	if lines.size() > 4:
		_summary.add_child(MarketView.label("…", MarketView.MUTED, 12))
	var total := Protocol.as_int(filled.get("total"))
	_summary.add_child(MarketView.wrapped(_translator.t("ui.market.units.total",
		{"total": total, "currency": _translator.t("premium.name")}), MarketView.GOLD))
	_buy_units.text = _translator.t("ui.market.units.buy", {"total": total})
	_buy_units.set_meta("locked", Protocol.as_int(filled.get("short")) > 0 or quantity <= 0)
	_buy_units.disabled = _flow.is_busy() or _buy_units.has_meta("locked") and bool(_buy_units.get_meta("locked"))


func _on_buy_units() -> void:
	var quantity := int(_qty_spin.value)
	var filled := MarketUnits.fill(Protocol.as_array(_group_ladder().get("ladder")), quantity)
	if quantity <= 0 or Protocol.as_int(filled.get("short")) > 0:
		return
	buy_units_requested.emit(Protocol.as_string(_entry.get("template_id")),
		ItemQuality.display_name(_entry, _translator), quantity, Protocol.as_int(filled.get("total")))


func _add_action(text: String, on_pressed: Callable) -> Button:
	var button := MarketView.button(text, on_pressed)
	button.disabled = _flow != null and _flow.is_busy()
	MarketPad.key(button, MarketPad.action_key(Protocol.as_string(_entry.get("id")), str(_actions.size())), false)
	_actions.append(button)
	add_child(button)
	return button
