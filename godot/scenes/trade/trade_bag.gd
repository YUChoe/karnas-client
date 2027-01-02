class_name TradeBag
extends VBoxContainer

## 거래 창의 오른쪽: 내 장비 칸(`EquipmentPanel`)과 가방. 팔 수 없는 것은 흐리다.

signal lot_selected(lot: Dictionary)
## 오른쪽 단추. whole: Shift 를 누른 채
signal lot_quick(lot: Dictionary, whole: bool)
## 장착한 것을 골랐다
signal worn_selected(item_id: String)

const EDGE := 44
const DIM := Color(1, 1, 1, 0.38)

@onready var _worn: EquipmentPanel = $Worn

var _translator: TranslatorService = null
var _filter := TradeFilter.new()
var _scroll := ScrollContainer.new()
var _grid := HFlowContainer.new()
var _empty := Label.new()
var _lots: Array[Dictionary] = []
## key → 칸 단추
var _cells: Dictionary = {}


func _ready() -> void:
	(_worn.get_node("%EquipmentTitle") as Control).visible = false
	_worn.slot_selected.connect(func(item_id: String) -> void: worn_selected.emit(item_id))
	add_child(_filter)
	_filter.picked.connect(_render)
	_empty.add_theme_color_override("font_color", MarketView.MUTED)
	add_child(_empty)
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	add_child(_scroll)
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 3)
	_grid.add_theme_constant_override("v_separation", 3)
	_scroll.add_child(_grid)


func bind(translator: TranslatorService) -> void:
	_translator = translator
	_worn.bind(translator)


func refresh(state: GameStateStore, lots: Array[Dictionary]) -> void:
	_lots = lots
	_worn.apply_texts()
	_worn.set_equipped(state.equipped, Protocol.as_array(state.inventory.get("items")))
	_worn.set_figure(LookLayers.self_figure(state.player))
	_filter.apply_texts(_translator)
	_empty.text = _translator.t("ui.inventory.empty")
	_render()


func shown_lots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for lot: Dictionary in _lots:
		if _filter.shows(lot):
			out.append(lot)
	return out


func filter() -> TradeFilter:
	return _filter


func mark(key: String, worn_id: String, reveal: bool = false) -> void:
	_worn.set_selected(worn_id)
	for other: String in _cells:
		var cell: Button = _cells[other]
		cell.set_pressed_no_signal(other == key)
		if reveal and other == key and is_inside_tree():
			_scroll.ensure_control_visible(cell)


## 한 줄의 칸 수. 위아래 화살표가 쓴다
func columns() -> int:
	var count := 0
	for key: String in _cells:
		var cell: Button = _cells[key]
		if cell.position.y > 0.0:
			break
		count += 1
	return maxi(1, count)


func _render() -> void:
	MarketView.clear(_grid)
	_cells.clear()
	for lot: Dictionary in shown_lots():
		var cell := _cell(lot)
		_cells[str(lot["key"])] = cell
		_grid.add_child(cell)
	_empty.visible = _cells.is_empty()


func _cell(lot: Dictionary) -> Button:
	var item := Protocol.as_dict(lot.get("item"))
	var total := Protocol.as_int(lot.get("total"))
	var button := ItemCell.make(Vector2(EDGE, EDGE))
	ItemCell.fill(button, item, _translator)
	ItemCell.add_count(button, total)
	button.tooltip_text = ItemCell.tooltip(item, total, Protocol.as_float(item.get("weight")) * total, _translator)
	if not Protocol.as_string(lot.get("reject")).is_empty():
		button.modulate = DIM
	button.set_meta("pad_key", TradePad.BAG + str(lot["key"]))
	button.set_meta("pad_focus_only", true)
	button.pressed.connect(func() -> void: lot_selected.emit(lot))
	button.gui_input.connect(func(event: InputEvent) -> void: TradeStock.quick_press(event, lot, lot_quick))
	return button
