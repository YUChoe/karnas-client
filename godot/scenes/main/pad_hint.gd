class_name PadHint
extends Control

## 방 화면 위 패드 안내(게임패드 design 4.4, 8절). 고른 대상 아래에 "Ⓐ 말 걸기 · Ⓧ 더 보기"
## 줄을, 출구를 골랐으면 출구 칸 테두리를 그린다. 그림 대신 글자 알약이다(새 아셋 없음).
## 입력을 받지 않는다. 패드를 쓰지 않으면 비운다(`clear`).

const FONT_SIZE := 14
const PILL := 20.0
const GAP := 6.0
const PAD_X := 8.0
const ROW_H := 26.0
const GOLD := Color(0.91, 0.75, 0.31)
const BACK := Color(0.08, 0.06, 0.05, 0.86)
const TEXT := Color(0.96, 0.94, 0.9)
## 버튼 글자 → 알약 색(Xbox 색 관례)
const COLOURS := {
	"A": Color(0.38, 0.69, 0.25), "B": Color(0.82, 0.27, 0.24),
	"X": Color(0.24, 0.47, 0.86), "Y": Color(0.86, 0.7, 0.16),
}

## 안내 줄의 위 가운데(이 컨트롤 좌표). null 이면 줄이 없다
var _anchor: Variant = null
## [[버튼 글자, 문구], ...]
var _items: Array = []
## 고른 출구·통로 칸의 마름모. 비면 그리지 않는다
var _diamond := PackedVector2Array()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func show_hint(anchor: Variant, items: Array, diamond: PackedVector2Array = PackedVector2Array()) -> void:
	if anchor == _anchor and items == _items and diamond == _diamond:
		return
	_anchor = anchor
	_items = items.duplicate(true)
	_diamond = diamond
	queue_redraw()


func clear() -> void:
	show_hint(null, [])


## 지금 그리는 안내 문구. 테스트와 캡처가 쓴다.
func texts() -> Array[String]:
	var out: Array[String] = []
	for item: Variant in _items:
		var pair: Array = item
		out.append("%s %s" % [pair[0], pair[1]])
	return out


func _draw() -> void:
	if _diamond.size() == 4:
		var closed := _diamond.duplicate()
		closed.append(_diamond[0])
		draw_polyline(closed, GOLD, 3.0, true)
	if not (_anchor is Vector2) or _items.is_empty():
		return
	var font := get_theme_default_font()
	var width := PAD_X
	for item: Variant in _items:
		var pair: Array = item
		width += _pill_width(font, PadGlyphs.label(str(pair[0]))) + GAP + font.get_string_size(str(pair[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, TextSize.of(FONT_SIZE)).x + PAD_X * 2.0
	var anchor: Vector2 = _anchor
	var left := clampf(anchor.x - width / 2.0, 4.0, maxf(4.0, size.x - width - 4.0))
	var top := clampf(anchor.y, 4.0, maxf(4.0, size.y - ROW_H - 4.0))
	var box := StyleBoxFlat.new()
	box.bg_color = BACK
	box.border_color = GOLD
	box.set_border_width_all(1)
	box.set_corner_radius_all(6)
	draw_style_box(box, Rect2(left, top, width, ROW_H))
	var x := left + PAD_X
	for item: Variant in _items:
		var pair: Array = item
		x = _draw_pill(font, x, top + (ROW_H - PILL) / 2.0, str(pair[0])) + GAP
		draw_string(font, Vector2(x, top + ROW_H / 2.0 + TextSize.of(FONT_SIZE) * 0.35), str(pair[1]),
			HORIZONTAL_ALIGNMENT_LEFT, -1, TextSize.of(FONT_SIZE), TEXT)
		x += font.get_string_size(str(pair[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, TextSize.of(FONT_SIZE)).x + PAD_X * 2.0


func _pill_width(font: Font, label: String) -> float:
	return maxf(PILL, font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, TextSize.of(FONT_SIZE - 1)).x + 10.0)


## 알약 하나. 오른쪽 끝 x 를 돌려준다.
func _draw_pill(font: Font, x: float, y: float, button: String) -> float:
	var label := PadGlyphs.label(button)
	var width := _pill_width(font, label)
	var pill := StyleBoxFlat.new()
	pill.bg_color = COLOURS.get(PadGlyphs.physical(button), Color(0.36, 0.36, 0.4))
	pill.set_corner_radius_all(int(PILL / 2.0))
	draw_style_box(pill, Rect2(x, y, width, PILL))
	var text_w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, TextSize.of(FONT_SIZE - 1)).x
	draw_string(font, Vector2(x + (width - text_w) / 2.0, y + PILL / 2.0 + TextSize.of(FONT_SIZE - 1) * 0.35), label,
		HORIZONTAL_ALIGNMENT_LEFT, -1, TextSize.of(FONT_SIZE - 1), Color.WHITE)
	return x + width
