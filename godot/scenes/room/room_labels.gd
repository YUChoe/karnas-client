class_name RoomLabels
extends RefCounted

## 아이소 방의 이름표. 화면 배율과 무관한 글자 크기로 화면 좌표에 그린다.
##
## 앞에 있는 것부터 자리를 잡고, 앞서 놓은 이름표와 겹치면 한 줄씩 올린다.

const WIDTH := 160.0
const OUTLINE := Color(0, 0, 0, 0.8)
## 글자 뒤 바탕. 이름표가 다른 인물의 몸이나 사물 위에 놓여도 읽힌다
const PLATE := Color(0, 0, 0, 0.5)
const PLATE_PAD := 4.0
const SELECTED := Color("fff176")


## 이름표 글자 크기. 테마의 Label 크기보다 4 작고 11 아래로는 줄이지 않는다.
## 로그 본문(`EventLog`)도 이 크기를 쓴다
static func font_size_of(control: Control) -> int:
	return maxi(11, control.get_theme_font_size("font_size", "Label") - 4)


## items: {id, text, anchor: Vector2(로컬, 머리 위), selected: bool, mark: `ChaseMark`}. 앞에서 뒤 순서다.
## 바탕을 모두 그린 뒤 글자를, 느낌표는 맨 나중에 그려 이웃 이름표가 글자와 느낌표를 덮지 않는다.
## 그린 이름표의 상자(느낌표 포함)를 {id: Rect2} 로 돌려준다. 말과 표현(`RoomSpeech`)이 그 위에 뜬다.
static func draw(canvas: Control, items: Array[Dictionary], xform: Transform2D) -> Dictionary:
	var plates: Dictionary = {}
	var font := canvas.get_theme_font("font", "Label")
	var font_size := RoomLabels.font_size_of(canvas)
	var line := font.get_height(font_size)
	var taken: Array[Rect2] = []
	var marks: Array[Dictionary] = []
	var texts: Array[Dictionary] = []
	for item: Dictionary in items:
		var text := Protocol.as_string(item.get("text"))
		if text.is_empty():
			continue
		var local: Vector2 = item.get("anchor")
		var anchor := xform * local
		var text_width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var box := Rect2(anchor - Vector2(text_width * 0.5, line), Vector2(text_width, line))
		for _try: int in range(3):
			if not taken.any(func(other: Rect2) -> bool: return other.intersects(box)):
				break
			box.position.y -= line
		taken.append(box)
		var mark := Protocol.as_int(item.get("mark"))
		var mark_box := Rect2()
		if mark != ChaseMark.NONE:
			mark_box = ChaseMark.box_of(font, mark, font_size, box)
			taken.append(mark_box)
			marks.append({"mark": mark, "box": mark_box})
		var skin: Variant = item.get("colour")
		var colour: Color = SELECTED if Protocol.as_bool(item.get("selected")) else (
			skin if skin is Color else Color.WHITE)
		var origin := Vector2(anchor.x - WIDTH * 0.5, box.end.y - 2.0)
		var plate := plate_of(font, font_size, text_width, origin)
		canvas.draw_rect(plate, PLATE)
		plates[Protocol.as_string(item.get("id"))] = plate.merge(mark_box) if mark != ChaseMark.NONE else plate
		texts.append({"text": text, "origin": origin, "colour": colour})
	for entry: Dictionary in texts:
		var origin: Vector2 = entry.get("origin")
		var text := Protocol.as_string(entry.get("text"))
		canvas.draw_string_outline(font, origin, text, HORIZONTAL_ALIGNMENT_CENTER,
			WIDTH, font_size, 4, OUTLINE)
		canvas.draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_CENTER,
			WIDTH, font_size, entry.get("colour"))
	for entry: Dictionary in marks:
		var at: Rect2 = entry.get("box")
		ChaseMark.draw(canvas, font, Protocol.as_int(entry.get("mark")), font_size, at)
	return plates


## 이름표 바탕. `origin` 은 폭 `WIDTH` 글줄의 왼쪽 끝 기준선이다. 글자 높이만 덮어 위아래로 쌓인 이름표가 맞닿지 않는다
static func plate_of(font: Font, font_size: int, text_width: float, origin: Vector2) -> Rect2:
	var width := minf(text_width, WIDTH) + PLATE_PAD * 2.0
	var top := origin.y - font_size
	return Rect2(origin.x + (WIDTH - width) * 0.5, top, width, origin.y + font.get_descent(font_size) - 1.0 - top)
