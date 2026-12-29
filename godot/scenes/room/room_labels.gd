class_name RoomLabels
extends RefCounted

## 아이소 방의 이름표. 화면 배율과 무관한 글자 크기로 화면 좌표에 그린다.
##
## 앞에 있는 것부터 자리를 잡고, 앞서 놓은 이름표와 겹치면 한 줄씩 올린다.

const WIDTH := 160.0
const OUTLINE := Color(0, 0, 0, 0.8)
const SELECTED := Color("fff176")


## 이름표 글자 크기. 테마의 Label 크기보다 4 작고 11 아래로는 줄이지 않는다.
## 로그 본문(`EventLog`)도 이 크기를 쓴다
static func font_size_of(control: Control) -> int:
	return maxi(11, control.get_theme_font_size("font_size", "Label") - 4)


## items: {text, anchor: Vector2(로컬, 머리 위), selected: bool, mark: `ChaseMark`}. 앞에서 뒤 순서다.
## 느낌표는 이름표를 다 그린 뒤에 그려 다른 이름표가 덮지 않는다.
static func draw(canvas: Control, items: Array[Dictionary], xform: Transform2D) -> void:
	var font := canvas.get_theme_font("font", "Label")
	var font_size := RoomLabels.font_size_of(canvas)
	var line := font.get_height(font_size)
	var taken: Array[Rect2] = []
	var marks: Array[Dictionary] = []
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
		if mark != ChaseMark.NONE:
			var mark_box := ChaseMark.box_of(font, mark, font_size, box)
			taken.append(mark_box)
			marks.append({"mark": mark, "box": mark_box})
		var origin := Vector2(anchor.x - WIDTH * 0.5, box.end.y - 2.0)
		var skin: Variant = item.get("colour")
		var colour: Color = SELECTED if Protocol.as_bool(item.get("selected")) else (
			skin if skin is Color else Color.WHITE)
		canvas.draw_string_outline(font, origin, text, HORIZONTAL_ALIGNMENT_CENTER,
			WIDTH, font_size, 4, OUTLINE)
		canvas.draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_CENTER,
			WIDTH, font_size, colour)
	for entry: Dictionary in marks:
		var at: Rect2 = entry.get("box")
		ChaseMark.draw(canvas, font, Protocol.as_int(entry.get("mark")), font_size, at)
