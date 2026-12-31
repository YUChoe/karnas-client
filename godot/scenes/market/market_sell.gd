class_name MarketSell
extends HBoxContainer

## 팔기 쪽: 왼쪽 소지품(올릴 수 없는 물건은 이유를 적고 잠근다), 오른쪽 등록 양식.
##
## 올릴 수 있는지는 서버(`market_mine.sellable`)가 정한다. 이 쪽은 소지품 그림과 이름을
## `inventory` 에서, 이유를 `sellable[].reject` 에서 읽는다. 등록비와 수수료는 `market_state.config`
## 로 오는 값이고, 예상 수입은 어림이다(올림·내림은 서버가 정한다).
## 올리기를 누르면 신호로 창에 알리고 창이 2단계 인증과 확인을 거쳐 보낸다(`MarketFlow`).

signal post_requested(intent: Dictionary)
## 고른 물건의 시세가 필요하다(2차 `price`). 값은 템플릿 id
signal price_requested(template_id: String)
## 소지품이 바뀌어 `unit_max` 를 다시 받아야 한다(보이는 동안만)
signal mine_stale()

const FORM_WIDTH := 380.0
const ROW_HEIGHT := 44.0
const ICON_EDGE := 34
const MAX_PRICE := 2000000000.0

var _state: GameStateStore = null
var _store: MarketStore = null
var _translator: TranslatorService = null
var _flow: MarketFlow = null
## 고른 소지품 uuid. 서버에 보내는 `object_id` 다
var _object_id := ""
var _mode := MarketRules.MODE_FIXED
var _title := Label.new()
var _list := VBoxContainer.new()
var _empty := Label.new()
var _form := VBoxContainer.new()
var _summary := Label.new()
var _mode_row := HBoxContainer.new()
var _mode_buttons: Dictionary = {}
var _quantity_row := HBoxContainer.new()
var _quantity_label := Label.new()
var _quantity := SpinBox.new()
var _quantity_hint := Label.new()
var _price_row := HBoxContainer.new()
var _price_label := Label.new()
var _price := SpinBox.new()
var _duration_row := HBoxContainer.new()
var _duration_label := Label.new()
var _duration := OptionButton.new()
var _estimate := Label.new()
var _price_box := VBoxContainer.new()
var _suggest := Button.new()
var _fee_note := Label.new()
var _problem := Label.new()
var _post := Button.new()


func bind(state: GameStateStore, translator: TranslatorService, flow: MarketFlow) -> void:
	_state = state
	_store = state.market
	_translator = translator
	_flow = flow
	_build()
	_state.inventory_changed.connect(_on_inventory_changed)
	_store.mine_changed.connect(_render_list)
	_store.state_changed.connect(_on_state_changed)
	_store.price_changed.connect(func(_template: String) -> void: _refresh_form())
	_flow.busy_changed.connect(func(_busy: bool) -> void: _refresh_form())
	_translator.locale_changed.connect(func(_locale: String) -> void: apply_texts())
	apply_texts()


func selected_object() -> String:
	return _object_id


func select(object_id: String) -> void:
	_pick(object_id)


func _build() -> void:
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.add_theme_color_override("font_color", MarketView.GOLD)
	left.add_child(_title)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 3)
	scroll.add_child(_list)
	left.add_child(scroll)
	_empty.add_theme_color_override("font_color", MarketView.MUTED)
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	left.add_child(_empty)
	add_child(left)

	var side := PanelContainer.new()
	side.custom_minimum_size.x = FORM_WIDTH
	var style := StyleBoxFlat.new()
	style.bg_color = MarketView.ROW_BG
	style.border_color = MarketView.LINE
	style.set_border_width_all(1)
	style.set_content_margin_all(12)
	side.add_theme_stylebox_override("panel", style)
	_form.add_theme_constant_override("separation", 8)
	side.add_child(_form)
	add_child(side)

	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_form.add_child(_summary)
	var group := ButtonGroup.new()
	for mode: String in MarketRules.SEARCH_MODES:
		var button := Button.new()
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = mode == _mode
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_on_mode.bind(mode))
		_mode_row.add_child(button)
		_mode_buttons[mode] = button
	_form.add_child(_mode_row)
	_quantity_row.add_child(_quantity_label)
	_quantity_row.add_child(MarketView.spacer())
	_quantity.step = 1
	_quantity.rounded = true
	_quantity.min_value = 1
	_quantity.value_changed.connect(func(_v: float) -> void: _refresh_form())
	_quantity_row.add_child(_quantity)
	_form.add_child(_quantity_row)
	_quantity_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_quantity_hint.add_theme_color_override("font_color", MarketView.MUTED)
	_form.add_child(_quantity_hint)
	_price_row.add_child(_price_label)
	_price_row.add_child(MarketView.spacer())
	_price.step = 1
	_price.rounded = true
	_price.max_value = MAX_PRICE
	_price.value_changed.connect(func(_v: float) -> void: _refresh_form())
	_price_row.add_child(_price)
	_form.add_child(_price_row)
	_duration_row.add_child(_duration_label)
	_duration_row.add_child(MarketView.spacer())
	_duration.item_selected.connect(func(_i: int) -> void: _refresh_form())
	_duration_row.add_child(_duration)
	_form.add_child(_duration_row)
	for label: Label in [_estimate, _fee_note, _problem]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_form.add_child(label)
	_form.add_child(_price_box)
	_suggest.pressed.connect(_on_suggest)
	_form.add_child(_suggest)
	_fee_note.add_theme_color_override("font_color", MarketView.MUTED)
	_problem.add_theme_color_override("font_color", MarketView.WARN)
	_post.pressed.connect(_on_post)
	_form.add_child(_post)


func apply_texts() -> void:
	if _translator == null:
		return
	_title.text = _translator.t("ui.market.sell.title")
	_empty.text = _translator.t("ui.market.sell.empty")
	for mode: String in _mode_buttons:
		var button: Button = _mode_buttons[mode]
		button.text = _translator.t("ui.market.mode." + mode)
	_quantity_label.text = _translator.t("ui.market.sell.quantity")
	_duration_label.text = _translator.t("ui.market.sell.duration")
	_post.text = _translator.t("ui.market.sell.post")
	_fill_durations()
	_render_list()


func _fill_durations() -> void:
	var chosen := _chosen_duration()
	_duration.clear()
	for raw: Variant in Protocol.as_array(_store.config().get("durations_h")):
		var hours := Protocol.as_int(raw)
		_duration.add_item(_translator.t("ui.market.sell.hours", {"n": hours}))
		_duration.set_item_metadata(_duration.item_count - 1, hours)
		if hours == chosen:
			_duration.select(_duration.item_count - 1)


func _chosen_duration() -> int:
	if _duration.selected < 0 or _duration.item_count == 0:
		return 0
	return Protocol.as_int(_duration.get_item_metadata(_duration.selected))


func _on_inventory_changed() -> void:
	_render_list()
	if visible:
		mine_stale.emit()


func _on_state_changed() -> void:
	_fill_durations()
	_refresh_form()


func _on_mode(mode: String) -> void:
	_mode = mode
	_refresh_form()


func _items() -> Array:
	return Protocol.as_array(_state.inventory.get("items"))


func _item_of(object_id: String) -> Dictionary:
	for raw: Variant in _items():
		var item := Protocol.as_dict(raw)
		if Protocol.as_string(item.get("id")) == object_id:
			return item
	return {}


func _render_list() -> void:
	if _translator == null:
		return
	MarketView.clear(_list)
	var items := _items()
	_empty.visible = items.is_empty()
	for raw: Variant in items:
		_list.add_child(_row(Protocol.as_dict(raw)))
	if _item_of(_object_id).is_empty() or not MarketRules.sell_reject_key(_store.mine, _object_id).is_empty():
		_object_id = ""
	_refresh_form()


func _row(item: Dictionary) -> Button:
	var id := Protocol.as_string(item.get("id"))
	var reason := MarketRules.sell_reject_key(_store.mine, id)
	# 서버는 까닭을 나누어 보내지 않는다. 타다 남은 광원은 남은 시간으로 안다
	if reason == "ui.market.sell.reject.not_tradable" and TorchRules.is_used(item):
		reason = "ui.market.sell.reject.light_used"
	var row := MarketView.row_button(ROW_HEIGHT)
	row.set_pressed_no_signal(id == _object_id)
	row.disabled = not reason.is_empty()
	row.pressed.connect(_pick.bind(id))
	MarketPad.key(row, MarketPad.SELL + id)
	var line := MarketView.row_content(row)
	line.add_child(MarketView.icon_box(item, ICON_EDGE, _translator))
	var count := Items.stack_count(item)
	var name := ItemQuality.display_name(item, _translator)
	var title := MarketView.cell(name if count <= 1 or ItemQuality.has_assembled(item) else "%s ×%d" % [name, count], 0,
		MarketView.quality_colour(item) if reason.is_empty() else MarketView.MUTED)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(title)
	if not reason.is_empty():
		line.add_child(MarketView.cell(_translator.t(reason), 150, MarketView.WARN,
			HORIZONTAL_ALIGNMENT_RIGHT, 12))
	return row


func _pick(object_id: String) -> void:
	_object_id = object_id
	var item := _item_of(object_id)
	# 처음 값은 고른 행의 수량이다. 개당 가격은 올릴 수 있는 수(`unit_max`)까지 늘릴 수 있다
	_quantity.max_value = maxi(_quantity_limit(item), 1)
	_quantity.value = maxi(Items.stack_count(item), 1)
	_render_list()
	price_requested.emit(Protocol.as_string(item.get("template_id")))


## 지금 방식에서 올릴 수 있는 수의 상한. 개당 가격은 같은 물건 모두(`unit_max`), 그 밖은 고른 행까지다
func _quantity_limit(item: Dictionary) -> int:
	if _mode == MarketRules.MODE_UNIT and _unit_allowed(item):
		return MarketUnits.unit_max(_store.mine, item)
	return maxi(Items.stack_count(item), 1)


## 개당 가격 방식을 낼 수 있는 상태인가(서버 `units` 기능이 있고 고른 물건을 한 개 이상 모아 올릴 수 있다)
func _unit_allowed(item: Dictionary) -> bool:
	return _store.has_capability("units") and not item.is_empty() and MarketUnits.unit_max(_store.mine, item) > 0


func _on_suggest() -> void:
	var item := _item_of(_object_id)
	var unit := MarketPriceView.suggested_unit(_store, Protocol.as_string(item.get("template_id")), ItemQuality.of(item))
	if unit <= 0:
		return
	# 개당 가격은 개당 값 그대로, 고정가와 입찰은 올리는 묶음 전체 값이다
	_price.value = unit if _mode == MarketRules.MODE_UNIT else unit * maxi(int(_quantity.value), 1)
	_refresh_form()


func _refresh_form() -> void:
	if _translator == null:
		return
	var config := _store.config()
	var item := _item_of(_object_id)
	var has_item := not item.is_empty()
	var template := Protocol.as_string(item.get("template_id"))
	var unit_ok := _unit_allowed(item)
	var unit_button: Button = _mode_buttons[MarketRules.MODE_UNIT]
	unit_button.visible = unit_ok
	if _mode == MarketRules.MODE_UNIT and not unit_ok:
		_mode = MarketRules.MODE_FIXED
		var fixed_button: Button = _mode_buttons[MarketRules.MODE_FIXED]
		fixed_button.button_pressed = true
	var auction := _mode == MarketRules.MODE_AUCTION
	var unit := _mode == MarketRules.MODE_UNIT
	# 방식이 바뀌면 수량의 상한과 값이 그 방식에 맞아야 한다
	var limit := _quantity_limit(item)
	if has_item and int(_quantity.max_value) != limit:
		_quantity.max_value = limit
	var unit_total := MarketUnits.unit_max(_store.mine, item) if has_item else 0
	_summary.text = (ItemQuality.display_name(item, _translator) if has_item
		else _translator.t("ui.market.sell.pick"))
	_quantity_row.visible = has_item and limit > 1
	_quantity_hint.visible = has_item and unit and unit_total > 0
	_quantity_hint.text = _translator.t("ui.market.sell.unit_max", {"max": unit_total})
	_duration_row.visible = auction
	var price_key := "ui.market.sell.price"
	if auction:
		price_key = "ui.market.sell.start"
	elif unit:
		price_key = "ui.market.sell.unit_price"
	_price_label.text = _translator.t(price_key)
	var minimum := maxi(Protocol.as_int(config.get("min_price")), 1)
	_price.min_value = minimum
	if _price.value < minimum:
		_price.value = minimum
	var price := int(_price.value)
	# 개당 가격은 다 팔렸을 때의 합계(개당 값 × 올린 수)로 예상 수입을 낸다
	var lot := price * maxi(int(_quantity.value), 1) if unit else price
	var estimate := MarketRules.sale_estimate(lot, config)
	var estimate_args := {"listing": Protocol.as_int(estimate.get("listing_fee")),
		"fee": Protocol.as_int(estimate.get("sale_fee")), "net": Protocol.as_int(estimate.get("net")), "total": lot}
	_estimate.text = _translator.t("ui.market.sell.estimate_units" if unit else "ui.market.sell.estimate", estimate_args)
	if auction:
		_estimate.text += " " + _translator.t("ui.market.sell.at_start")
	_fee_note.text = _translator.t("ui.market.sell.fee_note_auction" if auction else "ui.market.sell.fee_note",
		{"hours": Protocol.as_int(config.get("fixed_hours"))})
	var problem_key := MarketRules.post_problem(_mode, price, _chosen_duration(), config)
	_problem.text = _translator.t(problem_key, {"min": minimum}) if has_item and not problem_key.is_empty() else ""
	_post.disabled = not has_item or not problem_key.is_empty() or _flow.is_busy()
	MarketView.clear(_price_box)
	var view := MarketPriceView.build(_translator, _store, template, ItemQuality.of(item) if has_item else -1)
	_price_box.visible = has_item and view.visible
	_price_box.add_child(view)
	var suggested := MarketPriceView.suggested_unit(_store, template, ItemQuality.of(item)) if has_item else 0
	_suggest.visible = has_item and _store.has_capability("price")
	_suggest.disabled = suggested <= 0
	_suggest.text = _translator.t("ui.market.sell.suggest")


func _on_post() -> void:
	var item := _item_of(_object_id)
	if item.is_empty():
		return
	var config := _store.config()
	var price := int(_price.value)
	var quantity := int(_quantity.value) if _quantity_row.visible else 0
	var intent := MarketIntents.post(_object_id, ItemQuality.display_name(item, _translator), _mode, price,
		quantity, _chosen_duration(), MarketRules.sale_estimate(price, config),
		_translator.t("premium.name"))
	post_requested.emit(intent)
