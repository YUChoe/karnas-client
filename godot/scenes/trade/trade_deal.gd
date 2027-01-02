class_name TradeDeal
extends VBoxContainer

## 거래 창의 가운데: 고른 물건의 정보 창, 거래할 수 없는 까닭, 수량, 거래 단추. 단추는 늘 같은 자리에 있고 다시
## 만들지 않는다(포커스가 남는다). 거래 단추와 수량 단추는 1024 너비의 iPad 에서도 44 픽셀이 넘게 `TOUCH` 로 잡는다.

signal trade_pressed()
## 장착하거나 벗는다
signal gear_pressed()

const TOUCH := 56.0
const CARD_WIDTH := 234.0
const TEN := 10

var quantity := 1

var _translator: TranslatorService = null
var _state: GameStateStore = null
var _merchant: Variant = null
var _lot: Dictionary = {}
var _busy := false
var _scroll := ScrollContainer.new()
var _cards := HBoxContainer.new()
var _empty := MarketView.wrapped("", MarketView.MUTED)
var _act := VBoxContainer.new()
var _message := MarketView.wrapped("", ItemCard.DOWN, 14)
var _quantity_row := HBoxContainer.new()
var _quantity_title := MarketView.label("", MarketView.MUTED, 13)
var _number := MarketView.label("", null, 17)
var _less := _button(_step.bind(-1))
var _more := _button(_step.bind(1))
var _one := _button(set_quantity.bind(1))
var _ten := _button(set_quantity.bind(TEN))
var _all := _button(func() -> void: set_quantity(_max()))
var _silver := MarketView.label("", MarketView.MUTED, 13)
var _gear := _button(func() -> void: gear_pressed.emit())
var _go := _button(func() -> void: trade_pressed.emit())


func _ready() -> void:
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cards.add_theme_constant_override("separation", 8)
	_scroll.add_child(_cards)
	add_child(_scroll)
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_empty.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_empty)
	_act.add_theme_constant_override("separation", 6)
	add_child(_act)
	_act.add_child(_message)
	_quantity_row.add_theme_constant_override("separation", 6)
	_number.custom_minimum_size.x = 48
	_number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_less.text = "−"
	_more.text = "+"
	_one.text = "1"
	_ten.text = str(TEN)
	for toggle: Button in [_one, _ten, _all]:
		toggle.toggle_mode = true
	for part: Control in [_quantity_title, _less, _number, _more, MarketView.spacer(), _one, _ten, _all]:
		_quantity_row.add_child(part)
	_act.add_child(_quantity_row)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	_silver.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_go.custom_minimum_size.x = 190
	TextSize.apply(_go, 16)
	_go.set_meta("pad_key", TradePad.GO)
	_go.set_meta("pad_no_auto", true)
	for part: Control in [_silver, _gear, _go]:
		line.add_child(part)
	_act.add_child(line)


func bind(state: GameStateStore, translator: TranslatorService) -> void:
	_state = state
	_translator = translator


## 고른 묶음을 그린다. 비면 안내 글만 둔다. merchant: 상인 이름({en, ko}), busy: 답을 기다리는 중
func refresh(lot: Dictionary, merchant: Variant, busy: bool) -> void:
	_lot = lot
	_merchant = merchant
	_busy = busy
	_empty.text = _translator.t("ui.trade.pick_mine" if _state.trade.state.get("mode") == TradeRules.BUY_ONLY else "ui.trade.pick")
	_empty.visible = lot.is_empty()
	_scroll.visible = not lot.is_empty()
	_act.visible = not lot.is_empty()
	if lot.is_empty():
		MarketView.clear(_cards)
		return
	_fill_cards()
	set_quantity(quantity)


func set_quantity(value: int) -> void:
	quantity = clampi(value, 1, _max())
	_refresh_act()


## 거래 단추. 눌릴 수 있는지는 `disabled` 가 말한다
func go_button() -> Button:
	return _go


func gear_button() -> Button:
	return _gear


func message() -> String:
	return _message.text if _message.visible else ""


func _step(by: int) -> void:
	set_quantity(quantity + by)


func _max() -> int:
	return maxi(1, Protocol.as_int(_lot.get("count"), 1))


func _button(on_pressed: Callable) -> Button:
	var button := MarketView.button("", on_pressed)
	button.custom_minimum_size = Vector2(TOUCH, TOUCH)
	return button


func _fill_cards() -> void:
	var side := Protocol.as_string(_lot.get("side"))
	var extra := {"band": _translator.t("ui.trade.band." + side), "count": Protocol.as_int(_lot.get("total"))}
	var price := str(_lot.get("price"))
	if Protocol.as_int(_lot.get("count")) > 1:
		price = _translator.t("ui.trade.each", {"n": price})
	if side == TradeRules.STOCK:
		extra["price"] = ["ui.trade.price", price]
	elif Protocol.as_int(_lot.get("price")) > 0:
		extra["price"] = ["ui.trade.sells_for", price]
	ItemCards.fill(_cards, Protocol.as_dict(_lot.get("item")), _state, _translator, CARD_WIDTH,
		side != TradeRules.WORN, extra)


func _refresh_act() -> void:
	if _lot.is_empty():
		return
	var trade := _state.trade.state
	var item := Protocol.as_dict(_lot.get("item"))
	var buying: bool = _lot.get("side") == TradeRules.STOCK
	var reject := Protocol.as_string(_lot.get("reject"))
	var known := Protocol.as_bool(_lot.get("known"))
	var count := _max()
	var blocked := TradeRules.blocked(_lot, quantity, trade, _merchant)
	var total := Protocol.as_int(_lot.get("price")) * quantity
	var silver := Protocol.as_int(trade.get("silver"))

	var text := ""
	if not blocked.is_empty():
		text = _translator.t(Protocol.as_string(blocked.get("key")), Protocol.as_dict(blocked.get("params")))
	elif buying and TradeRules.over_limit(_lot, quantity, trade):
		text = _translator.t("ui.trade.over_limit", {"after": TradeRules.weight_after(_lot, quantity, trade),
			"max": Protocol.as_float(Protocol.as_dict(trade.get("carry")).get("max"))})
	elif buying and Protocol.as_int(item.get("required_str")) > EolRules.base_value(_state.player, "strength"):
		text = _translator.t("ui.trade.too_weak")
	_message.text = text
	_message.visible = not text.is_empty()

	_quantity_row.visible = count > 1 and reject.is_empty() and known
	_quantity_title.text = _translator.t("ui.quantity.label")
	_number.text = str(quantity)
	_less.disabled = quantity <= 1
	_more.disabled = quantity >= count
	_ten.visible = count > TEN
	_all.text = _translator.t("ui.trade.all", {"n": count})
	_one.set_pressed_no_signal(quantity == 1)
	_ten.set_pressed_no_signal(quantity == TEN)
	_all.set_pressed_no_signal(quantity == count)

	_silver.text = "" if not blocked.is_empty() or not known else _translator.t("ui.trade.silver_after",
		{"before": silver, "after": silver - total if buying else silver + total})
	_go.visible = _lot.get("side") != TradeRules.WORN
	_go.disabled = _busy or not blocked.is_empty() or not known
	var verb := "ui.trade.buy" if buying else "ui.trade.sell"
	_go.text = (_translator.t("ui.trade.cannot_sell") if not reject.is_empty()
		else _translator.t(verb + ("_many" if count > 1 else ""), {"n": quantity, "total": total}))
	var gear := _gear_verb()
	_gear.visible = not gear.is_empty()
	_gear.disabled = _busy
	_gear.text = "" if gear.is_empty() else _translator.t(TorchRules.verb_key(item, gear))


## 내 물건에 쓸 수 있는 장착이나 벗기. 없으면 빈 문자열
func _gear_verb() -> String:
	if _lot.get("side") == TradeRules.WORN:
		return ActionRules.UNEQUIP
	if _lot.get("side") == TradeRules.BAG and not Protocol.as_string(Protocol.as_dict(_lot.get("item")).get("equipment_slot")).is_empty():
		return ActionRules.EQUIP
	return ""


func gear_verb() -> String:
	return "" if _lot.is_empty() else _gear_verb()
