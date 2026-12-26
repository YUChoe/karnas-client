class_name StarButton
extends Button

## 즐겨찾기 별 단추. 글꼴에 별 글자(★)가 없어 도형으로 그린다. 켜면 금빛으로 채우고 끄면 테두리만 그린다.

const POINTS := 5
const GOLD := Color(0.83, 0.66, 0.29)
const OFF := Color(0.62, 0.6, 0.56)

var on := false:
	set(value):
		on = value
		queue_redraw()


func _init(edge: float = 26.0) -> void:
	flat = true
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = Vector2(edge, edge)


func _draw() -> void:
	var centre := size / 2.0
	var outer := minf(size.x, size.y) * 0.38
	var inner := outer * 0.45
	var points := PackedVector2Array()
	for index: int in range(POINTS * 2):
		var radius := outer if index % 2 == 0 else inner
		var angle := -PI / 2.0 + index * PI / POINTS
		points.append(centre + Vector2(cos(angle), sin(angle)) * radius)
	if on:
		draw_colored_polygon(points, GOLD)
	else:
		points.append(points[0])
		draw_polyline(points, OFF, 1.5, true)
