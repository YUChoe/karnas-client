class_name MarketBrowse
extends HBoxContainer

## 둘러보기 쪽: 왼쪽 검색·분류·방식·정렬·거르기, 가운데 목록과 쪽 넘기기, 오른쪽 상세(`MarketDetail`).
##
## 보이는 값은 `market_results`/`market_listing` 그대로다. 사기와 입찰은 직접 보내지 않고 신호로
## 창에 알린다. 창이 2단계 인증과 확인을 거쳐 보낸다(`MarketFlow`).
## 2차 기능은 서버 `capabilities` 에 있는 것만 보인다. 하나씩 따로 켜고 꺼도 깨지지 않는다:
## `units`(개당 가격 줄, 방식 "개당 가격"), `favorites`(별), `filters`(거르기, 퀄리티 정렬), `price`(상세의 시세).
## 개당 가격 등록은 같은 종류를 한 줄로 묶어 보인다(`MarketUnits.group_rows`).

signal search_requested(params: Dictionary)
signal detail_requested(id: String, template_id: String)
signal buy_requested(listing: Dictionary)
signal bid_requested(listing: Dictionary, amount: int)
signal buy_units_requested(template_id: String, name_text: String, quantity: int, total: int)
signal favorite_requested(template_id: String, on: bool)

const FILTER_WIDTH := 190.0
const DETAIL_WIDTH := 300.0
const ROW_HEIGHT := 44.0
const ICON_EDGE := 34
const STAR_WIDTH := 26.0
const COL_MODE := 84.0
const COL_TIME := 66.0
const COL_PRICE := 104.0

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
## 지금 쪽의 줄 id → 줄(등록 행이나 개당 가격 묶음 줄)
var _rows: Dictionary = {}
var _category_title := Label.new()
var _category_pick := OptionButton.new()
var _mode_title := Label.new()
var _mode_pick := OptionButton.new()
var _sort_title := Label.new()
var _sort_pick := OptionButton.new()
var _search_button := Button.new()
var _reset_button := Button.new()
## 2차 거르기(최소 퀄리티, 착용 가능, 즐겨찾기만). `filters` 기능이 있을 때만 보인다
var _extras := MarketFilters.new()
var _count := Label.new()
var _head := HBoxContainer.new()
var _list := VBoxContainer.new()
var _empty := Label.new()
var _prev := Button.new()
var _next := Button.new()
var _page_label := Label.new()
var _detail := MarketDetail.new()
## 상세가 내 장비와 견줄 때 읽는다
var _state: GameStateStore = null
## 서버가 알린 기능에 맞춘 선택지의 열쇠. 바뀌었을 때만 선택지를 다시 만든다
var _caps_key := ""


func bind(store: MarketStore, translator: TranslatorService, flow: MarketFlow, state: GameStateStore = null) -> void:
	_store = store
	_state = state
	_translator = translator
	_flow = flow
	_build()
	_store.results_changed.connect(_render_results)
	_store.listing_changed.connect(func() -> void:
		# 사다리를 받으면 묶음 줄의 남은 수도 정확해진다
		_render_rows()
		_refresh_detail())
	_store.price_changed.connect(func(_template: String) -> void: _refresh_detail())
	_store.state_changed.connect(_on_state_changed)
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
		_search_again()
	if not _selected.is_empty():
		_emit_detail()


## 게임패드(5단계): 쪽 넘기기, 검색 칸, 거르기 첫 칸.
func pad_page(delta: int) -> void:
	if not (_prev.disabled if delta < 0 else _next.disabled):
		_go_page(delta)


func pad_search() -> Control:
	return _search


func pad_filters() -> Control:
	return _category_pick


func selected_id() -> String:
	return _selected


func select(listing_id: String) -> void:
	_select(listing_id)


func _build() -> void:
	_search.max_length = MarketRules.QUERY_MAX
	_search.custom_minimum_size.x = FILTER_WIDTH
	_search.text_submitted.connect(func(_text: String) -> void: _search_now(1))
	_filters.custom_minimum_size.x = FILTER_WIDTH
	_filters.add_theme_constant_override("separation", 3)
	_filters.add_child(_category_title)
	_filters.add_child(_category_pick)
	_category_pick.item_selected.connect(func(index: int) -> void:
		_category = _picked(_category_pick, index)
		_search_now(1))
	_filters.add_child(_extras)
	_extras.changed.connect(func() -> void: _search_now(1))
	_filters.add_child(_mode_title)
	_mode_pick.item_selected.connect(_on_mode_picked)
	_filters.add_child(_mode_pick)
	_filters.add_child(_sort_title)
	_sort_pick.item_selected.connect(_on_sort_picked)
	_filters.add_child(_sort_pick)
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
	var scroll_detail := ScrollContainer.new()
	scroll_detail.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll_detail.add_child(_detail)
	side.add_child(scroll_detail)
	add_child(side)
	_detail.bind(_store, _translator, _flow, _state)
	_detail.buy_requested.connect(func(listing: Dictionary) -> void: buy_requested.emit(listing))
	_detail.bid_requested.connect(func(listing: Dictionary, amount: int) -> void: bid_requested.emit(listing, amount))
	_detail.buy_units_requested.connect(func(template: String, label: String, quantity: int, total: int) -> void:
		buy_units_requested.emit(template, label, quantity, total))
	_detail.favorite_requested.connect(func(template: String, on: bool) -> void: favorite_requested.emit(template, on))


func apply_texts() -> void:
	if _translator == null:
		return
	_search.placeholder_text = _translator.t("ui.market.browse.search_hint")
	_category_title.text = _translator.t("ui.market.browse.category")
	_fill_pick(_category_pick, [""] + MarketRules.CATEGORIES, "ui.market.cat.", _category)
	_mode_title.text = _translator.t("ui.market.browse.mode")
	_sort_title.text = _translator.t("ui.market.browse.sort")
	_search_button.text = _translator.t("ui.market.browse.do_search")
	_reset_button.text = _translator.t("ui.market.browse.reset")
	_prev.text = _translator.t("ui.market.browse.prev")
	_next.text = _translator.t("ui.market.browse.next")
	_extras.apply_texts(_translator)
	_apply_capabilities(true)
	_render_head()
	_render_results()


## 서버 기능에 맞춰 방식·정렬 선택지와 거르기 칸을 정한다. 기능이 바뀌지 않았으면 그대로 둔다
func _apply_capabilities(force: bool = false) -> void:
	var key := "|".join(PackedStringArray([str(_store.has_capability("units")), str(_store.has_capability("filters")),
		str(_store.has_capability("favorites")), _translator.get_locale()]))
	if key == _caps_key and not force:
		return
	_caps_key = key
	_extras.apply_capabilities(_store)
	var modes: Array = [""] + MarketRules.MODES
	if _store.has_capability("units"):
		modes.append(MarketRules.MODE_UNIT)
	elif _mode == MarketRules.MODE_UNIT:
		_mode = ""
	_fill_pick(_mode_pick, modes, "ui.market.mode.", _mode)
	var sorts: Array = MarketRules.SORTS.duplicate()
	if _store.has_capability("filters"):
		sorts.append(MarketRules.SORT_QUALITY)
	elif _sort == MarketRules.SORT_QUALITY:
		_sort = MarketRules.DEFAULT_SORT
	_fill_pick(_sort_pick, sorts, "ui.market.sort.", _sort)


func _fill_pick(pick: OptionButton, codes: Array, prefix: String, current: String) -> void:
	pick.clear()
	for code: Variant in codes:
		var text := Protocol.as_string(code)
		pick.add_item(_translator.t(prefix + (text if not text.is_empty() else "all")))
		pick.set_item_metadata(pick.item_count - 1, text)
		if text == current:
			pick.select(pick.item_count - 1)


func _picked(pick: OptionButton, index: int) -> String:
	return Protocol.as_string(pick.get_item_metadata(index))


func _render_head() -> void:
	MarketView.clear(_head)
	_head.add_child(MarketView.cell("", ICON_EDGE + 10 + (STAR_WIDTH if _star_shown() else 0.0)))
	var item := MarketView.cell(_translator.t("ui.market.col.item"), 0, MarketView.MUTED)
	item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_head.add_child(item)
	_head.add_child(MarketView.cell(_translator.t("ui.market.col.mode"), COL_MODE, MarketView.MUTED))
	_head.add_child(MarketView.cell(_translator.t("ui.market.col.time"), COL_TIME, MarketView.MUTED))
	_head.add_child(MarketView.cell(_translator.t("ui.market.col.price"), COL_PRICE, MarketView.MUTED,
		HORIZONTAL_ALIGNMENT_RIGHT))
	# 스크롤 막대 자리
	_head.add_child(MarketView.cell("", 12))


func _star_shown() -> bool:
	return _store != null and _store.has_capability("favorites")


func _on_state_changed() -> void:
	_apply_capabilities()
	_render_head()
	_render_rows()
	_refresh_detail()


func _on_mode_picked(index: int) -> void:
	_mode = _picked(_mode_pick, index)


func _on_sort_picked(index: int) -> void:
	_sort = _picked(_sort_pick, index)
	_search_now(1)


func _reset() -> void:
	_search.text = ""
	_category = ""
	_mode = ""
	_sort = MarketRules.DEFAULT_SORT
	_extras.reset()
	_apply_capabilities(true)
	_search_now(1)


func _go_page(delta: int) -> void:
	var current := Protocol.as_int(_store.results.get("page"), 1)
	_search_now(clampi(current + delta, 1, MarketRules.page_count(_store.results)))


func _search_now(page: int) -> void:
	_last_params = MarketRules.search_params(_search.text, _category, _mode, _sort, page, _extras.options(_store))
	search_requested.emit(_last_params)


## 같은 조건으로 다시 요청한다. 서버 기능이 늦게 알려진 경우를 위해 기능 값은 새로 싣는다
func _search_again() -> void:
	var page := Protocol.as_int(_last_params.get("page"), 1)
	_search_now(page)


func _render_results() -> void:
	if _translator == null:
		return
	var listings := Protocol.as_array(_store.results.get("listings"))
	var page := Protocol.as_int(_store.results.get("page"), 1)
	var pages := MarketRules.page_count(_store.results)
	_rows.clear()
	for entry: Dictionary in MarketUnits.group_rows(listings):
		_rows[Protocol.as_string(entry.get("id"))] = entry
	# `total` 은 서버의 등록 수다. 개당 가격 등록을 종류마다 한 줄로 묶어 줄 수와 다를 수 있다.
	# 한 쪽이면 보이는 줄 수를 적고, 여러 쪽이면 쪽을 넘는 묶음을 알 수 없어 등록 수라고 적는다
	if pages <= 1:
		_count.text = _translator.t("ui.market.browse.results", {"total": _rows.size()})
	else:
		_count.text = _translator.t("ui.market.browse.listings",
			{"total": Protocol.as_int(_store.results.get("total"))})
	_empty.text = _translator.t("ui.market.browse.empty")
	_empty.visible = listings.is_empty()
	_page_label.text = _translator.t("ui.market.browse.page", {"page": page, "pages": pages})
	_prev.disabled = page <= 1
	_next.disabled = page >= pages
	if not _rows.has(_selected):
		_selected = ""
	_render_rows()
	_refresh_detail()


func _render_rows() -> void:
	MarketView.clear(_list)
	var now := Time.get_unix_time_from_system()
	for id: String in _rows:
		_list.add_child(_row(Protocol.as_dict(_rows[id]), now))


func _row(entry: Dictionary, now: float) -> Control:
	var id := Protocol.as_string(entry.get("id"))
	var mode := Protocol.as_string(entry.get("mode"))
	var is_unit := mode == MarketRules.MODE_UNIT or mode == MarketRules.MODE_UNIT_GROUP
	var holder := HBoxContainer.new()
	holder.add_theme_constant_override("separation", 2)
	if _star_shown():
		var star := _star(Protocol.as_string(entry.get("template_id")))
		MarketPad.key(star, MarketPad.STAR + id)
		holder.add_child(star)
	var row := MarketView.row_button(ROW_HEIGHT)
	row.set_pressed_no_signal(id == _selected)
	row.pressed.connect(_select.bind(id))
	MarketPad.key(row, MarketPad.ROW + id)
	holder.add_child(row)
	var line := MarketView.row_content(row)
	line.add_child(MarketView.icon_box(entry, ICON_EDGE, _translator))
	var names := VBoxContainer.new()
	names.mouse_filter = Control.MOUSE_FILTER_IGNORE
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	names.add_theme_constant_override("separation", -2)
	var title := MarketView.cell(ItemQuality.display_name(entry, _translator), 0, MarketView.quality_colour(entry))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.add_child(title)
	var note := MarketView.cell(_note_text(entry), 0, MarketView.MUTED, HORIZONTAL_ALIGNMENT_LEFT, 11)
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.add_child(note)
	line.add_child(names)
	line.add_child(MarketView.cell(_translator.t("ui.market.mode." + ("unit" if is_unit else mode)), COL_MODE))
	var left := MarketRules.remaining(Protocol.as_string(entry.get("ends_at")), now)
	line.add_child(MarketView.cell(_translator.t(Protocol.as_string(left.get("key")),
		Protocol.as_dict(left.get("params"))), COL_TIME))
	line.add_child(MarketView.cell(_price_text(entry, mode), COL_PRICE, MarketView.GOLD, HORIZONTAL_ALIGNMENT_RIGHT))
	return holder


func _star(template_id: String) -> Button:
	var on := _store.is_favorite(template_id)
	var star := StarButton.new(STAR_WIDTH)
	star.custom_minimum_size = Vector2(STAR_WIDTH, ROW_HEIGHT)
	star.on = on
	star.pressed.connect(func() -> void: favorite_requested.emit(template_id, not on))
	star.disabled = template_id.is_empty()
	star.tooltip_text = _translator.t("ui.market.favorite.off" if on else "ui.market.favorite.on")
	return star


## 가격 칸. 개당 가격 줄은 "개당 N부터"(묶음) 또는 "개당 N"(내 등록)이다
func _price_text(entry: Dictionary, mode: String) -> String:
	var price := str(MarketRules.shown_price(entry))
	if mode == MarketRules.MODE_UNIT_GROUP:
		return _translator.t("ui.market.row.unit_from", {"n": price})
	if mode == MarketRules.MODE_UNIT:
		return _translator.t("ui.market.row.unit_each", {"n": price})
	return price


## 이름 아래 작은 줄: 수량, 입찰 수, 개당 가격 남은 수, 내 등록과 최고 입찰 표시
func _note_text(entry: Dictionary) -> String:
	var parts: Array[String] = []
	var mode := Protocol.as_string(entry.get("mode"))
	var quantity := Protocol.as_int(entry.get("quantity"), 1)
	if mode == MarketRules.MODE_UNIT_GROUP:
		parts.append(_units_left(entry))
	elif mode == MarketRules.MODE_UNIT:
		parts.append(_translator.t("ui.market.row.units_left", {"n": Protocol.as_int(entry.get("remaining"))}))
	elif quantity > 1:
		parts.append("×%d" % quantity)
	if mode == MarketRules.MODE_AUCTION:
		parts.append(_translator.t("ui.market.row.bids", {"n": Protocol.as_int(entry.get("bid_count"))}))
	if Protocol.as_bool(entry.get("leading")):
		parts.append(_translator.t("ui.market.row.leading"))
	if Protocol.as_bool(entry.get("mine")):
		parts.append(_translator.t("ui.market.row.mine"))
	return " · ".join(parts)


## 묶음 줄의 남은 수. 결과 전체가 한 쪽에 있으면 정확하고, 아니면 이 쪽 몫이라 "N개 이상" 으로 적는다.
## 상세의 사다리(`available`)는 쪽과 상관없이 정확하다
func _units_left(entry: Dictionary) -> String:
	var template := Protocol.as_string(entry.get("template_id"))
	var known := Protocol.as_dict(_store.ladders.get(template))
	if not known.is_empty():
		return _translator.t("ui.market.row.units_left", {"n": Protocol.as_int(known.get("available"))})
	var whole := Protocol.as_int(_store.results.get("total")) <= Protocol.as_int(_store.results.get("page_size"), 20)
	return _translator.t("ui.market.row.units_left" if whole else "ui.market.row.units_more",
		{"n": Protocol.as_int(entry.get("remaining"))})


func _select(id: String) -> void:
	_selected = id
	_render_rows()
	_emit_detail()
	_refresh_detail()


func _emit_detail() -> void:
	var entry := Protocol.as_dict(_rows.get(_selected))
	detail_requested.emit(_selected, Protocol.as_string(entry.get("template_id")))


func _refresh_detail() -> void:
	if _translator == null:
		return
	_detail.show_entry(Protocol.as_dict(_rows.get(_selected)))
