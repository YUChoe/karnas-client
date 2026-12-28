class_name BeastPainter
extends RefCounted

## 들개·멧돼지의 기본 도형. `RoomPainter.draw_actor` 가 부른다(작은 쥐·동굴 잠복자는 `RoomPainter._draw_beast`).
##
## 쥐(낮고 둥근 몸, 가는 꼬리)와 실루엣으로 갈리게 한다.
## - 들개: 긴 다리로 높이 선 마른 몸, 선 귀, 긴 주둥이, 위로 말린 꼬리
## - 멧돼지: 낮고 두꺼운 몸, 짧고 굵은 다리, 등의 갈기, 흰 엄니, 몽툭한 코
## 좌표는 배율 1 에서 발이 (0, 0) 이고 오른쪽을 본다. resting 이면 다리를 접고 엎드린다.

const OUTLINE := Color(0, 0, 0, 0.55)
const TUSK := Color("efe7d2")
const NOSE := Color("3a2a22")


static func has_shape(shape: String) -> bool:
	return shape == EntitySprites.SHAPE_FERAL_DOG or shape == EntitySprites.SHAPE_WILD_BOAR


static func draw(
	canvas: CanvasItem, foot: Vector2, colour: Color, resting: bool, scale: float, shape: String
) -> void:
	if shape == EntitySprites.SHAPE_WILD_BOAR:
		_draw_boar(canvas, foot, colour, resting, scale)
	else:
		_draw_dog(canvas, foot, colour, resting, scale)


static func _draw_dog(canvas: CanvasItem, foot: Vector2, colour: Color, resting: bool, s: float) -> void:
	var dark := colour.darkened(0.3)
	var light := colour.lightened(0.12)
	var centre := foot + Vector2(0, (-5.0 if resting else -13.0) * s)
	if not resting:
		for x: float in [-7.0, -4.5, 5.0, 7.5]:
			canvas.draw_line(centre + Vector2(x, 2.0) * s, Vector2(centre.x + x * s, foot.y), dark, 1.8 * s)
	# 위로 말린 꼬리
	var tail := PackedVector2Array([centre + Vector2(-9, -1) * s, centre + Vector2(-13, -6) * s,
		centre + Vector2(-12, -10) * s])
	canvas.draw_polyline(tail, dark, 2.2 * s, true)
	var body := RoomPainter.ellipse(centre, 10.0 * s, 4.2 * s)
	canvas.draw_colored_polygon(body, colour)
	canvas.draw_polyline(_closed(body), OUTLINE, 1.5, true)
	# 목을 세운 머리와 긴 주둥이, 선 귀
	var head := centre + Vector2(10, -6) * s
	canvas.draw_line(centre + Vector2(7, -1) * s, head, colour, 4.0 * s)
	canvas.draw_colored_polygon(PackedVector2Array([head + Vector2(-2, -3) * s, head + Vector2(0, -9) * s,
		head + Vector2(2, -3) * s]), dark)
	canvas.draw_colored_polygon(PackedVector2Array([head + Vector2(1, -2) * s, head + Vector2(9, 0) * s,
		head + Vector2(8, 2) * s, head + Vector2(1, 3) * s]), light)
	canvas.draw_circle(head, 3.4 * s, light)
	canvas.draw_circle(head, 3.4 * s, OUTLINE, false, 1.5, true)
	canvas.draw_circle(head + Vector2(9, 1) * s, 0.9 * s, NOSE)
	canvas.draw_circle(head + Vector2(1.5, -1) * s, 0.8 * s, OUTLINE)


static func _draw_boar(canvas: CanvasItem, foot: Vector2, colour: Color, resting: bool, s: float) -> void:
	var dark := colour.darkened(0.35)
	var light := colour.lightened(0.1)
	var centre := foot + Vector2(0, (-6.0 if resting else -9.0) * s)
	if not resting:
		for x: float in [-7.0, -3.0, 4.0, 7.5]:
			canvas.draw_line(centre + Vector2(x, 3.0) * s, Vector2(centre.x + x * s, foot.y), dark, 3.0 * s)
	canvas.draw_line(centre + Vector2(-11, -1) * s, centre + Vector2(-14, 2) * s, dark, 1.2 * s)
	var body := RoomPainter.ellipse(centre, 12.0 * s, 6.5 * s)
	canvas.draw_colored_polygon(body, colour)
	canvas.draw_polyline(_closed(body), OUTLINE, 1.5, true)
	# 등의 갈기
	for i: int in 6:
		var x := -7.0 + i * 3.0
		var base := centre + Vector2(x, -5.5 + absf(x) * 0.08) * s
		canvas.draw_line(base, base + Vector2(0.8, -3.0) * s, dark, 1.6 * s)
	# 낮게 내민 머리, 몽툭한 코, 흰 엄니
	var head := centre + Vector2(12, 0) * s
	canvas.draw_colored_polygon(PackedVector2Array([head + Vector2(-4, -6) * s, head + Vector2(6, -2) * s,
		head + Vector2(6, 3) * s, head + Vector2(-4, 4) * s]), light)
	canvas.draw_polyline(PackedVector2Array([head + Vector2(-4, -6) * s, head + Vector2(6, -2) * s,
		head + Vector2(6, 3) * s, head + Vector2(-4, 4) * s]), OUTLINE, 1.5, true)
	canvas.draw_rect(Rect2(head + Vector2(5, -2) * s, Vector2(2.5, 4.5) * s), NOSE)
	canvas.draw_polyline(PackedVector2Array([head + Vector2(3, 2) * s, head + Vector2(5, -1) * s,
		head + Vector2(4, -4) * s]), TUSK, 1.4 * s, true)
	canvas.draw_colored_polygon(PackedVector2Array([head + Vector2(-3, -6) * s, head + Vector2(-2, -10) * s,
		head + Vector2(0, -5) * s]), dark)
	canvas.draw_circle(head + Vector2(1, -2.5) * s, 0.9 * s, OUTLINE)


static func _closed(points: PackedVector2Array) -> PackedVector2Array:
	var result := points.duplicate()
	result.append(points[0])
	return result
