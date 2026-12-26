class_name MarketBrowse
extends HBoxContainer

## 둘러보기 쪽: 왼쪽 검색·분류·방식·정렬, 가운데 목록과 쪽 넘기기, 오른쪽 상세와 구매·입찰.
##
## 보이는 값은 `market_results`/`market_listing` 그대로다. 사기와 입찰은 직접 보내지 않고 신호로
## 창에 알린다. 창이 2단계 인증과 확인을 거쳐 보낸다(`MarketFlow`).
## 개당 가격·시세·즐겨찾기·거르기는 `capabilities` 에 있을 때만 붙는 2차 기능이다. 이번 판에는 없고
## 거르기가 붙을 자리(`_extras`)만 비어 있는 채로 숨어 있다.

signal search_requested(params: Dictionary)
signal detail_requested(listing_id: String)
signal buy_requested(listing: Dictionary)
signal bid_requested(listing: Dictionary, amount: int)

const FILTER_WIDTH := 190.0
const DETAIL_WIDTH := 300.0
const ROW_HEIGHT := 44.0
const ICON_EDGE := 34
const COL_MODE := 92.0
const COL_TIME := 74.0
const COL_PRICE := 74.0
const MAX_AMOUNT := 2000000000.0

@onready var _search: LineEdit = %SearchEdit
@onready var _filters: VBoxContainer = %Filters

var _store: MarketStore = null
var _translator: TranslatorService = null
var _flow: MarketFlow = null
var _category := ""
var _mode := ""
var _sort := MarketRules.DEFAULT_SORT
var _selected := ""
var _last_params: Dictionary = {}
## 지금 쪽의 등록 id → 행
var _rows: Dictionary = {}
var _category_title := Label.new()
var _category_box := VBoxContainer.new()
var _category_buttons: Dictionary = {}
var _mode_title := Label.new()
var _mode_pick := OptionButton.new()
var _sort_title := Label.new()
var _sort_pick := OptionButton.new()
var _search_button := Button.new()
var _reset_button := Button.new()
## 2차 거르기가 붙을 자리. `capabilities` 에 `filters` 가 있을 때만 보인다
var _extras := VBoxContainer.new()
var _count := Label.new()
var _head := HBoxContainer.new()
var _list := VBoxContainer.new()
var _empty := Label.new()
var _prev := Button.new()
var _next := Button.new()
var _page_label := Label.new()
var _detail := VBoxContainer.new()
var _bid_spin := SpinBox.new()
var _actions: Array[Button] = []


func bind(store: MarketStore, translator: TranslatorService, flow: MarketFlow) -> void:
	_store = store
	_translator = translator
	_flow = flow
	_build()
	_store.results_changed.connect(_render_results)
	_store.listing_changed.connect(_render_detail)
	_store.state_changed.connect(_on_state_changed)
	_flow.busy_changed.connect(_on_busy_changed)
	_translator.locale_changed.connect(func(_locale: String) -> void: apply_texts())
	apply_texts()


## 처음 열 때 첫 쪽을 요청한다. 이미 받은 결과가 있으면 다시 요청하지 않는다
func ensure_loaded() -> void:
	if _store.results.is_empty():
		_search_now(1)


## 마지막 검색을 같은 조건으로 다시 요청한다(`dirty`, 쓰기 성공 뒤)
func refresh() -> void:
	if _last_params.is_empty():
		_search_now(1)
	else:
		search_requested.emit(_last_params)
	if not _selected.is_empty():
		detail_requested.emit(_selected)


func selected_id() -> String:
	return _selected


func select(listing_id: String) -> void:
	_select(listing_id)


func _build() -> void:
	_search.max_length = MarketRules.QUERY_MAX
	_search.custom_minimum_size.x = FILTER_WIDTH
	_search.text_submitted.connect(func(_text: String) -> void: _search_now(1))
	_filters.custom_minimum_size.x = FILTER_WIDTH
	_filters.add_theme_constant_override("separation", 4)
	_filters.add_child(_category_title)
	_filters.add_child(_category_box)
	var group := ButtonGroup.new()
	for code: String in [""] + MarketRules.CATEGORIES:
		var button := Button.new()
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = code == _category
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.pressed.connect(_on_category.bind(code))
		_category_box.add_child(button)
		_category_buttons[code] = button
	_filters.add_child(_mode_title)
	_mode_pick.item_selected.connect(_on_mode_picked)
	_filters.add_child(_mode_pick)
	_filters.add_child(_sort_title)
	_sort_pick.item_selected.connect(_on_sort_picked)
	_filters.add_child(_sort_pick)
	_extras.visible = false
	_filters.add_child(_extras)
	_filters.add_child(MarketView.spacer())
	var buttons := HBoxContainer.new()
	_search_button.pressed.connect(_search_now.bind(1))
	_reset_button.pressed.connect(_reset)
	_search_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(_search_button)
	buttons.add_child(_reset_button)
	_filters.add_child(buttons)

	var middle := VBoxContainer.new()
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_count.add_theme_color_override("font_color", MarketView.GOLD)
	middle.add_child(_count)
	_head.add_theme_constant_override("separation", 10)
	middle.add_child(_head)
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty.add_theme_color_override("font_color", MarketView.MUTED)
	middle.add_child(_empty)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 3)
	scroll.add_child(_list)
	middle.add_child(scroll)
	var paging := HBoxContainer.new()
	paging.alignment = BoxContainer.ALIGNMENT_CENTER
	_prev.pressed.connect(_go_page.bind(-1))
	_next.pressed.connect(_go_page.bind(1))
	paging.add_child(_prev)
	_page_label.custom_minimum_size.x = 80
	_page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	paging.add_child(_page_label)
	paging.add_child(_next)
	middle.add_child(paging)
	add_child(middle)

	var side := PanelContainer.new()
	side.custom_minimum_size.x = DETAIL_WIDTH
	var side_style := StyleBoxFlat.new()
	side_style.bg_color = MarketView.ROW_BG
	side_style.border_color = MarketView.LINE
	side_style.set_border_width_all(1)
	side_style.set_content_margin_all(10)
	side.add_theme_stylebox_override("panel", side_style)
	_detail.add_theme_constant_override("separation", 6)
	side.add_child(_detail)
	add_child(side)
	_bid_spin.step = 1
	_bid_spin.rounded = true
	_bid_spin.max_value = MAX_AMOUNT


func apply_texts() -> void:
	if _translator == null:
		return
	_search.placeholder_text = _translator.t("ui.market.browse.search_hint")
	_category_title.text = _translator.t("ui.market.browse.category")
	for code: String in _category_buttons:
		var button: Button = _category_buttons[code]
		button.text = _translator.t("ui.market.cat." + (code if not code.is_empty() else "all"))
	_mode_title.text = _translator.t("ui.market.browse.mode")
	_fill_pick(_mode_pick, [""] + MarketRules.MODES, "ui.market.mode.", _mode)
	_sort_title.text = _translator.t("ui.market.browse.sort")
	_fill_pick(_sort_pick, MarketRules.SORTS, "ui.market.sort.", _sort)
	_search_button.text = _translator.t("ui.market.browse.do_search")
	_reset_button.text = _translator.t("ui.market.browse.reset")
	_prev.text = _translator.t("ui.market.browse.prev")
	_next.text = _translator.t("ui.market.browse.next")
	_render_head()
	_render_results()


func _fill_pick(pick: OptionButton, codes: Array, prefix: String, current: String) -> void:
	pick.clear()
	for code: Variant in codes:
		var text := Protocol.as_string(code)
		pick.add_item(_translator.t(prefix + (text if not text.is_empty() else "all")))
		if text == current:
			pick.select(pick.item_count - 1)


func _render_head() -> void:
	MarketView.clear(_head)
	_head.add_child(MarketView.cell("", ICON_EDGE + 10))
	var item := MarketView.cell(_translator.t("ui.market.col.item"), 0, MarketView.MUTED)
	item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_head.add_child(item)
	_head.add_child(MarketView.cell(_translator.t("ui.market.col.mode"), COL_MODE, MarketView.MUTED))
	_head.add_child(MarketView.cell(_translator.t("ui.market.col.time"), COL_TIME, MarketView.MUTED))
	_head.add_child(MarketView.cell(_translator.t("ui.market.col.price"), COL_PRICE, MarketView.MUTED,
		HORIZONTAL_ALIGNMENT_RIGHT))
	# 스크롤 막대 자리
	_head.add_child(MarketView.cell("", 12))


func _on_state_changed() -> void:
	_extras.visible = _store.has_capability("filters")
	_render_detail()


func _on_busy_changed(busy: bool) -> void:
	for button: Button in _actions:
		if is_instance_valid(button):
			button.disabled = busy


func _on_category(code: String) -> void:
	_category = code
	_search_now(1)


func _on_mode_picked(index: int) -> void:
	_mode = ([""] + MarketRules.MODES)[index]


func _on_sort_picked(index: int) -> void:
	_sort = MarketRules.SORTS[index]
	_search_now(1)


func _reset() -> void:
	_search.text = ""
	_category = ""
	_mode = ""
	_sort = MarketRules.DEFAULT_SORT
	var all_button: Button = _category_buttons[""]
	all_button.button_pressed = true
	apply_texts()
	_search_now(1)


func _go_page(delta: int) -> void:
	var current := Protocol.as_int(_store.results.get("page"), 1)
	_search_now(clampi(current + delta, 1, MarketRules.page_count(_store.results)))


func _search_now(page: int) -> void:
	_last_params = MarketRules.search_params(_search.text, _category, _mode, _sort, page)
	search_requested.emit(_last_params)


func _render_results() -> void:
	if _translator == null:
		return
	MarketView.clear(_list)
	_rows.clear()
	var listings := Protocol.as_array(_store.results.get("listings"))
	var total := Protocol.as_int(_store.results.get("total"))
	_count.text = _translator.t("ui.market.browse.results", {"total": total})
	_empty.text = _translator.t("ui.market.browse.empty")
	_empty.visible = listings.is_empty()
	var page := Protocol.as_int(_store.results.get("page"), 1)
	var pages := MarketRules.page_count(_store.results)
	_page_label.text = _translator.t("ui.market.browse.page", {"page": page, "pages": pages})
	_prev.disabled = page <= 1
	_next.disabled = page >= pages
	var now := Time.get_unix_time_from_system()
	for raw: Variant in listings:
		var listing := Protocol.as_dict(raw)
		_rows[Protocol.as_string(listing.get("id"))] = listing
		_list.add_child(_row(listing, now))
	if not _rows.has(_selected):
		_selected = ""
	_render_detail()


func _row(listing: Dictionary, now: float) -> Button:
	var id := Protocol.as_string(listing.get("id"))
	var row := MarketView.row_button(ROW_HEIGHT)
	row.set_pressed_no_signal(id == _selected)
	row.pressed.connect(_select.bind(id))
	var line := MarketView.row_content(row)
	line.add_child(MarketView.icon_box(listing, ICON_EDGE, _translator))
	var names := VBoxContainer.new()
	names.mouse_filter = Control.MOUSE_FILTER_IGNORE
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	names.add_theme_constant_override("separation", -2)
	var title := MarketView.cell(ItemQuality.display_name(listing, _translator), 0,
		MarketView.quality_colour(listing))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.add_child(title)
	var note := MarketView.cell(_note_text(listing), 0, MarketView.MUTED, HORIZONTAL_ALIGNMENT_LEFT, 11)
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.add_child(note)
	line.add_child(names)
	line.add_child(MarketView.cell(_translator.t("ui.market.mode." + Protocol.as_string(listing.get("mode"))),
		COL_MODE))
	var left := MarketRules.remaining(Protocol.as_string(listing.get("ends_at")), now)
	line.add_child(MarketView.cell(_translator.t(Protocol.as_string(left.get("key")),
		Protocol.as_dict(left.get("params"))), COL_TIME))
	line.add_child(MarketView.cell(str(MarketRules.shown_price(listing)), COL_PRICE, MarketView.GOLD,
		HORIZONTAL_ALIGNMENT_RIGHT))
	return row


## 이름 아래 작은 줄: 수량, 입찰 수, 내 등록과 최고 입찰 표시
func _note_text(listing: Dictionary) -> String:
	var parts: Array[String] = []
	var quantity := Protocol.as_int(listing.get("quantity"), 1)
	if quantity > 1:
		parts.append("×%d" % quantity)
	if Protocol.as_string(listing.get("mode")) == MarketRules.MODE_AUCTION:
		parts.append(_translator.t("ui.market.row.bids", {"n": Protocol.as_int(listing.get("bid_count"))}))
	if Protocol.as_bool(listing.get("leading")):
		parts.append(_translator.t("ui.market.row.leading"))
	if Protocol.as_bool(listing.get("mine")):
		parts.append(_translator.t("ui.market.row.mine"))
	return " · ".join(parts)


func _select(listing_id: String) -> void:
	_selected = listing_id
	for child: Node in _list.get_children():
		var row := child as Button
		if row != null:
			row.set_pressed_no_signal(false)
	_render_results_selection()
	detail_requested.emit(listing_id)
	_render_detail()


func _render_results_selection() -> void:
	var index := 0
	for raw: Variant in Protocol.as_array(_store.results.get("listings")):
		var listing := Protocol.as_dict(raw)
		if index < _list.get_child_count():
			var row := _list.get_child(index) as Button
			if row != null:
				row.set_pressed_no_signal(Protocol.as_string(listing.get("id")) == _selected)
		index += 1


## 고른 등록의 합친 행. 상세 응답이 같은 등록이면 그 값이 이긴다
func _current_listing() -> Dictionary:
	var row := Protocol.as_dict(_rows.get(_selected))
	var fresh := Protocol.as_dict(_store.listing.get("listing"))
	if not fresh.is_empty() and Protocol.as_string(fresh.get("id")) == _selected:
		row = row.merged(fresh, true)
	return row


func _detail_response() -> Dictionary:
	var fresh := Protocol.as_dict(_store.listing.get("listing"))
	if Protocol.as_string(fresh.get("id")) == _selected and not _selected.is_empty():
		return _store.listing
	return {}


func _render_detail() -> void:
	if _translator == null:
		return
	# 입찰 칸은 다시 쓰므로 지우기 전에 떼어 둔다
	if _bid_spin.get_parent() != null:
		_bid_spin.get_parent().remove_child(_bid_spin)
	MarketView.clear(_detail)
	_actions.clear()
	var listing := _current_listing()
	if listing.is_empty():
		_detail.add_child(MarketView.wrapped(_translator.t("ui.market.detail.empty"), MarketView.MUTED))
		return
	var full := _detail_response()
	var item := Protocol.as_dict(full.get("item"))
	var icon_source := item if not item.is_empty() else listing
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	head.add_child(MarketView.icon_box(icon_source, 44, _translator))
	var title := MarketView.wrapped(ItemQuality.display_name(listing, _translator),
		MarketView.quality_colour(listing))
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(title)
	_detail.add_child(head)
	var stats := ItemQuality.detail_text(item, _translator) if not item.is_empty() else ""
	if not stats.is_empty():
		_detail.add_child(MarketView.wrapped(stats, MarketView.MUTED, 12))
	var description := _translator.pick(full.get("description"))
	if not description.is_empty():
		_detail.add_child(MarketView.wrapped(description, MarketView.MUTED, 12))
	var required := Protocol.as_int(full.get("required_str"))
	if required > 0:
		var fits := Protocol.as_bool(full.get("can_wear"))
		_detail.add_child(MarketView.wrapped(
			_translator.t("ui.market.detail.str_need", {"n": required}) + " · "
			+ _translator.t("ui.market.detail.can_wear" if fits else "ui.market.detail.cannot_wear"),
			MarketView.GOOD if fits else MarketView.WARN, 12))
	_detail.add_child(MarketView.divider())
	_render_price(listing)


func _render_price(listing: Dictionary) -> void:
	var left := MarketRules.remaining(Protocol.as_string(listing.get("ends_at")), Time.get_unix_time_from_system())
	var quantity := Protocol.as_int(listing.get("quantity"), 1)
	_detail.add_child(MarketView.wrapped(_translator.t("ui.market.detail.qty", {"n": quantity})))
	_detail.add_child(MarketView.wrapped(_translator.t("ui.market.detail.time",
		{"time": _translator.t(Protocol.as_string(left.get("key")), Protocol.as_dict(left.get("params")))})))
	if Protocol.as_bool(listing.get("closing")):
		_detail.add_child(MarketView.wrapped(_translator.t("ui.market.detail.closing"), MarketView.WARN))
		return
	if Protocol.as_bool(listing.get("mine")):
		_detail.add_child(MarketView.wrapped(_translator.t("ui.market.detail.own"), MarketView.MUTED))
		return
	if Protocol.as_string(listing.get("mode")) == MarketRules.MODE_AUCTION:
		_render_auction(listing)
	else:
		var price := Protocol.as_int(listing.get("price"))
		_detail.add_child(MarketView.wrapped(MarketView.coins(_translator, price), MarketView.GOLD))
		_add_action(_translator.t("ui.market.detail.buy"), func() -> void: buy_requested.emit(listing))


func _render_auction(listing: Dictionary) -> void:
	var current: Variant = listing.get("current_bid")
	if current == null:
		_detail.add_child(MarketView.wrapped(_translator.t("ui.market.detail.start_price",
			{"n": Protocol.as_int(listing.get("start_price"))}), MarketView.GOLD))
	else:
		_detail.add_child(MarketView.wrapped(_translator.t("ui.market.detail.current_bid",
			{"n": Protocol.as_int(current)}), MarketView.GOLD))
	if Protocol.as_bool(listing.get("leading")):
		_detail.add_child(MarketView.wrapped(_translator.t("ui.market.detail.leading"), MarketView.GOOD))
	var minimum := Protocol.as_int(listing.get("min_bid"), Protocol.as_int(listing.get("start_price")))
	_detail.add_child(MarketView.wrapped(_translator.t("ui.market.detail.min_bid", {"n": minimum})))
	_bid_spin.min_value = minimum
	_bid_spin.value = minimum
	if _bid_spin.get_parent() != null:
		_bid_spin.get_parent().remove_child(_bid_spin)
	_detail.add_child(_bid_spin)
	_add_action(_translator.t("ui.market.detail.bid"),
		func() -> void: bid_requested.emit(listing, int(_bid_spin.value)))


func _add_action(text: String, on_pressed: Callable) -> void:
	var button := MarketView.button(text, on_pressed)
	button.disabled = _flow != null and _flow.is_busy()
	_actions.append(button)
	_detail.add_child(button)
