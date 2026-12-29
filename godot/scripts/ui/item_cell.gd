class_name ItemCell
extends RefCounted

## 소지품 모달의 아이템 칸(장착 판과 소지품 격자가 함께 쓴다, item 114).
##
## 어두운 테두리 상자 안에 Shikashi 아이콘(`ItemIcons`)을 칸에 맞게 nearest 로 키워 그린다.
## 아이콘이 없는 아이템은 이름을 작게 적는다. 고른 칸은 금빛 테두리다(toggle 버튼의 pressed).

const BG := Color(0.055, 0.048, 0.042, 0.95)
const BORDER := Color(0.27, 0.22, 0.15)
const HOVER := Color(0.47, 0.39, 0.25)
const SELECTED := Color(0.83, 0.66, 0.29)
## 아이콘과 테두리 사이 여백
const PAD := 4
## 칸 안의 작은 글자(빈 칸 부위 이름, 개수). 로그·아이소 이름표와 같은 규칙이다
const SMALL_FONT := 11
## 개수 글자 뒤 바탕. 밝은 아이콘 위에서도 읽힌다
const COUNT_BG := Color(0.055, 0.048, 0.042, 0.85)
const DIM := Color(0.91, 0.867, 0.784, 0.35)


## 빈 칸 버튼. 크기는 `custom_minimum_size` 로 정하고 위치는 쓰는 쪽이 정한다.
static func make(edge: Vector2) -> Button:
	var button := Button.new()
	button.toggle_mode = true
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = edge
	button.size = edge
	button.clip_contents = true
	button.add_theme_stylebox_override("normal", _box(BORDER))
	button.add_theme_stylebox_override("hover", _box(HOVER))
	button.add_theme_stylebox_override("pressed", _box(SELECTED))
	button.add_theme_stylebox_override("hover_pressed", _box(SELECTED))
	button.add_theme_stylebox_override("disabled", _box(BORDER))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return button


## 아이템 그림을 칸에 채운다. 아이콘이 없으면 이름을 적는다.
static func fill(button: Button, item: Dictionary, translator: TranslatorService) -> void:
	var number := ItemIcons.number_of_item(item)
	if number > 0:
		var edge := int(minf(button.custom_minimum_size.x, button.custom_minimum_size.y)) - PAD * 2
		var icon := IconSheet.make_rect(number, maxi(edge, 8))
		icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, PAD)
		button.add_child(icon)
		return
	var label := caption(ItemQuality.display_name(item, translator), Color(1, 1, 1, 0.85))
	button.add_child(label)


## 칸 안에 가운데 맞춘 작은 글자(빈 칸의 부위 이름, 아이콘 없는 아이템 이름).
static func caption(text: String, colour: Color = DIM) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.clip_text = true
	label.add_theme_font_size_override("font_size", SMALL_FONT)
	label.add_theme_color_override("font_color", colour)
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 2)
	return label


## 묶음 개수를 어두운 바탕과 함께 오른쪽 아래에 단다. 하나면 달지 않는다.
static func add_count(button: Button, count: int) -> void:
	if count <= 1:
		return
	var label := Label.new()
	label.text = "×%d" % count
	var plate := StyleBoxFlat.new()
	plate.bg_color = COUNT_BG
	plate.content_margin_left = 2
	plate.content_margin_right = 2
	label.add_theme_stylebox_override("normal", plate)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", SMALL_FONT)
	label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 3)
	label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	button.add_child(label)


## 마우스를 올리면 뜨는 글. 이름과 무게(묶음이면 개수), 다음 줄에 등급·피해·방어.
static func tooltip(item: Dictionary, count: int, weight: float,
		translator: TranslatorService) -> String:
	var name := ItemQuality.display_name(item, translator)
	# 서버 조립 이름은 개체 하나의 수량(화폐)을 이미 담는다. 묶음이 그 개체 하나뿐이면 다시 세지 않는다
	var single := count <= 1 or (ItemQuality.has_assembled(item) and count == Items.stack_count(item))
	var text := (translator.t("ui.inventory.row", {"name": name, "weight": weight})
		if single else translator.t("ui.inventory.row_stacked", {
			"name": name, "count": count, "weight": weight}))
	var stats := ItemQuality.detail_text(item, translator)
	return text if stats.is_empty() else text + "\n" + stats


static func _box(border: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = BG
	box.border_color = border
	box.set_border_width_all(2)
	box.set_corner_radius_all(2)
	box.shadow_color = Color(0, 0, 0, 0.4)
	box.shadow_size = 2
	return box
