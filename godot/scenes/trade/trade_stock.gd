class_name TradeStock
extends VBoxContainer

## 거래 창의 왼쪽: 상인의 물건 목록. 사기만 하는 상인(`buy_only`)이면 안내와 이번에 판 것의 합계다.

signal lot_selected(lot: Dictionary)
## 오른쪽 단추. whole: Shift 를 누른 채
signal lot_quick(lot: Dictionary, whole: bool)

const ROW_HEIGHT := 46.0
const ICON := 32

var _translator: TranslatorService = null
var _filter := TradeFilter.new()
var _scroll := ScrollContainer.new()
var _list := VBoxContainer.new()
var _lots: Array[Dictionary] = []
## key → 줄 단추
var _rows: Dictionary = {}
var _trade: Dictionary = {}
var _strength := 0
var _sold := 0


func _ready() -> void:
	add_child(_filter)
	_filter.picked.connect(_render)
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	add_child(_scroll)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 3)
	_scroll.add_child(_list)


func bind(translator: TranslatorService) -> void:
	_translator = translator


## sold: 이 창에서 판 것의 합계(은화)
func refresh(trade: Dictionary, lots: Array[Dictionary], strength: int, sold: int) -> void:
	_trade = trade
	_lots = lots
	_strength = strength
	_sold = sold
	_filter.apply_texts(_translator)
	_render()


## 지금 보이는 묶음. 차례는 화면과 같다
func shown_lots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for lot: Dictionary in _lots:
		if _filter.shows(lot):
			out.append(lot)
	return out


func filter() -> TradeFilter:
	return _filter


func mark(key: String, reveal: bool = false) -> void:
	for other: String in _rows:
		var row: Button = _rows[other]
		row.set_pressed_no_signal(other == key)
		if reveal and other == key and is_inside_tree():
			_scroll.ensure_control_visible(row)


func _render() -> void:
	MarketView.clear(_list)
	_rows.clear()
	var buy_only: bool = _trade.get("mode") == TradeRules.BUY_ONLY
	_filter.visible = not buy_only
	if buy_only:
		_list.add_child(MarketView.wrapped(_translator.t("ui.trade.buy_only")))
		_list.add_child(MarketView.wrapped(_translator.t("ui.trade.buy_only_note"), MarketView.MUTED, 13))
		_list.add_child(MarketView.divider())
		_list.add_child(MarketView.label(_translator.t("ui.trade.sold_total", {"n": _sold}), MarketView.GOLD))
		return
	var lots := shown_lots()
	for lot: Dictionary in lots:
		var row := _row(lot)
		_rows[str(lot["key"])] = row
		_list.add_child(row)
	if lots.is_empty():
		_list.add_child(MarketView.wrapped(_translator.t("ui.trade.stock_empty"), MarketView.MUTED, 13))


func _row(lot: Dictionary) -> Button:
	var item := Protocol.as_dict(lot.get("item"))
	var button := MarketView.row_button(TextSize.row(ROW_HEIGHT))
	button.set_meta("pad_key", TradePad.STOCK + str(lot["key"]))
	button.set_meta("pad_focus_only", true)
	button.pressed.connect(func() -> void: lot_selected.emit(lot))
	button.gui_input.connect(func(event: InputEvent) -> void: TradeStock.quick_press(event, lot, lot_quick))
	var line := MarketView.row_content(button)
	line.add_theme_constant_override("separation", 8)
	line.add_child(MarketView.icon_box(item, ICON, _translator))
	var texts := VBoxContainer.new()
	texts.add_theme_constant_override("separation", -2)
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var count := Protocol.as_int(lot.get("count"))
	texts.add_child(MarketView.cell(_translator.pick(item.get("name")) + (" ×%d" % count if count > 1 else ""), 0,
		MarketView.quality_colour(item), HORIZONTAL_ALIGNMENT_LEFT, 14))
	texts.add_child(_second_line(item))
	line.add_child(texts)
	var poor := Protocol.as_int(lot.get("price")) > Protocol.as_int(_trade.get("silver"))
	line.add_child(MarketView.cell(str(lot["price"]), 48, ItemCard.DOWN if poor else MarketView.GOLD, HORIZONTAL_ALIGNMENT_RIGHT, 15))
	return button


## 수치와 필요한 힘. 힘이 모자라면 붉게 적는다
func _second_line(item: Dictionary) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 0)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var summary := TradeRules.summary(item, _translator)
	line.add_child(MarketView.label(summary, MarketView.MUTED, 11))
	var needed := Protocol.as_int(item.get("required_str"))
	if needed > 0:
		line.add_child(MarketView.label(("" if summary.is_empty() else " · ") + _translator.t("ui.trade.needs", {"n": needed}),
			ItemCard.DOWN if needed > _strength else MarketView.MUTED, 11))
	return line


## 오른쪽 단추를 눌렀으면 `quick` 을 낸다
static func quick_press(event: InputEvent, lot: Dictionary, quick: Signal) -> void:
	var press := event as InputEventMouseButton
	if press != null and press.pressed and press.button_index == MOUSE_BUTTON_RIGHT:
		quick.emit(lot, press.shift_pressed)
