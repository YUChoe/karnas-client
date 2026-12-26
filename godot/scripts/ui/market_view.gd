class_name MarketView
extends RefCounted

## 경매장 창의 공용 부품(item 235). 소지품 칸(`ItemCell`)·아이콘(`IconSheet`)·퀄리티(`ItemQuality`)를 다시 쓰고
## 줄 단추, 제목 줄, 돈 표시만 더한다. 숫자는 서버가 준 값을 그대로 쓴다.

const GOLD := Color(0.83, 0.66, 0.29)
const MUTED := Color(0.62, 0.6, 0.56)
const WARN := Color(0.86, 0.55, 0.45)
const GOOD := Color(0.62, 0.8, 0.52)
const ROW_BG := Color(0.07, 0.062, 0.054, 0.9)
const ROW_HOVER := Color(0.13, 0.11, 0.085, 0.95)
const ROW_SELECTED := Color(0.2, 0.16, 0.09, 0.95)
const LINE := Color(0.27, 0.22, 0.15)
const SMALL_FONT := 12
## 퀄리티 1~5 이름 색(낮음에서 높음). 3 은 본문 색이다
const QUALITY_COLOURS := {
	1: Color(0.62, 0.6, 0.56),
	2: Color(0.8, 0.78, 0.72),
	3: Color(0.91, 0.867, 0.784),
	4: Color(0.55, 0.78, 0.95),
	5: Color(0.95, 0.72, 0.3),
}


static func label(text: String, colour: Variant = null, font_size: int = 0) -> Label:
	var result := Label.new()
	result.text = text
	if colour is Color:
		var tint: Color = colour
		result.add_theme_color_override("font_color", tint)
	if font_size > 0:
		result.add_theme_font_size_override("font_size", font_size)
	return result


## 한 줄에 다 안 들어가면 줄임표로 자르는 이름표. 전체 글은 마우스를 올리면 뜬다
static func clipped(text: String, width: float, colour: Variant = null, font_size: int = 0) -> Label:
	var result := label(text, colour, font_size)
	result.custom_minimum_size.x = width
	result.clip_text = true
	result.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	result.tooltip_text = text
	result.mouse_filter = Control.MOUSE_FILTER_PASS
	return result


static func wrapped(text: String, colour: Variant = null, font_size: int = 0) -> Label:
	var result := label(text, colour, font_size)
	result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return result


static func gold_title(text: String) -> Label:
	return label(text, GOLD)


static func button(text: String, on_pressed: Callable) -> Button:
	var result := Button.new()
	result.text = text
	result.pressed.connect(on_pressed)
	return result


static func spacer() -> Control:
	var result := Control.new()
	result.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return result


static func clear(node: Node) -> void:
	for child: Node in node.get_children():
		node.remove_child(child)
		child.queue_free()


## 퀄리티 색. 서버가 값을 안 보내면 보통(3)이다
static func quality_colour(item: Dictionary) -> Color:
	return QUALITY_COLOURS.get(ItemQuality.of(item), QUALITY_COLOURS[ItemQuality.STANDARD])


## 아이콘 한 칸. 아이콘이 없는 물건은 이름을 작게 적는다. 마우스는 아래로 흘려보낸다
static func icon_box(item: Dictionary, edge: int, translator: TranslatorService) -> Control:
	var box := PanelContainer.new()
	box.custom_minimum_size = Vector2(edge, edge)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = ItemCell.BG
	style.border_color = ItemCell.BORDER
	style.set_border_width_all(2)
	style.set_corner_radius_all(2)
	style.set_content_margin_all(2)
	box.add_theme_stylebox_override("panel", style)
	var number := ItemIcons.number_of_item(item)
	if number > 0:
		var icon := IconSheet.make_rect(number, maxi(edge - 8, 8))
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(icon)
	else:
		box.add_child(ItemCell.caption(ItemQuality.display_name(item, translator), Color(1, 1, 1, 0.85)))
	return box


## 줄 전체를 누르는 단추. 안에 줄 내용을 `HBoxContainer` 로 넣는다(마우스는 단추가 받는다)
static func row_button(height: float) -> Button:
	var result := Button.new()
	result.toggle_mode = true
	result.focus_mode = Control.FOCUS_NONE
	result.custom_minimum_size = Vector2(0, height)
	result.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	result.add_theme_stylebox_override("normal", _row_box(ROW_BG, LINE))
	result.add_theme_stylebox_override("hover", _row_box(ROW_HOVER, ItemCell.HOVER))
	result.add_theme_stylebox_override("pressed", _row_box(ROW_SELECTED, GOLD))
	result.add_theme_stylebox_override("hover_pressed", _row_box(ROW_SELECTED, GOLD))
	result.add_theme_stylebox_override("disabled", _row_box(ROW_BG, LINE))
	result.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return result


## 줄 단추 안의 가로 배치. 단추 크기에 맞추고 마우스를 받지 않는다
static func row_content(parent: Button) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 10)
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 6)
	parent.add_child(line)
	return line


## 줄 안 글 칸. 마우스를 받지 않고 한 줄로 줄인다
static func cell(text: String, width: float, colour: Variant = null,
		align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, font_size: int = 0) -> Label:
	var result := clipped(text, width, colour, font_size)
	result.horizontal_alignment = align
	result.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return result


static func divider() -> HSeparator:
	return HSeparator.new()


## "48 Karnas Coin" 꼴. 이름은 번역 키 `premium.name` 이다(가칭)
static func coins(translator: TranslatorService, units: int) -> String:
	return translator.t("ui.market.coins", {"n": units, "currency": translator.t("premium.name")})


## 실제 통화 환산을 덧붙일 수 있는가. 시험 재화 기간에는 숨긴다(`config.test_units`)
static func money_note(wallet: WalletStore, config: Dictionary, units: int) -> String:
	if Protocol.as_bool(config.get("test_units")):
		return ""
	if Protocol.as_int(wallet.catalog.get("micro_per_unit")) <= 0:
		return ""
	return wallet.money_text(units)


static func _row_box(fill: Color, border: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(2)
	return box
