class_name BeastPainter
extends RefCounted

## 들개·멧돼지·동굴 잠복자의 기본 도형. `RoomPainter.draw_actor` 가 부른다(작은 쥐는 `RoomPainter._draw_beast`).
##
## 쥐(낮고 둥근 몸, 가는 꼬리)와 실루엣으로 갈리게 한다.
## - 들개: 긴 다리로 높이 선 마른 몸, 선 귀, 긴 주둥이, 위로 말린 꼬리
## - 멧돼지: 낮고 두꺼운 몸, 짧고 굵은 다리, 등의 갈기, 흰 엄니, 몽툭한 코
## - 동굴 잠복자: 길고 낮게 웅크린 몸, 허연 눈, 굵은 앞발톱, 어깨 살에 박힌 쇠붙이
## 좌표는 배율 1 에서 발이 (0, 0) 이고 오른쪽을 본다. resting 이면 다리를 접고 엎드린다.

const OUTLINE := Color(0, 0, 0, 0.55)
const TUSK := Color("efe7d2")
const NOSE := Color("3a2a22")
## 잠복자의 윤곽(배율 1). 어깨가 가장 높고 머리는 바닥 가까이 내민다
const LURKER_BODY: Array[Vector2] = [
	Vector2(-14, -2.5), Vector2(-14.5, -7.6), Vector2(-9, -9), Vector2(-3, -10.5), Vector2(2, -14),
	Vector2(7, -14.5), Vector2(11, -11.5), Vector2(12, -7), Vector2(8, -3.5), Vector2(0, -2.4),
	Vector2(-10, -1.2),
]
const LURKER_HAUNCH: Array[Vector2] = [
	Vector2(-17, -3), Vector2(-15, -7.9), Vector2(-9.6, -8.8), Vector2(-5.5, -5),
	Vector2(-6.5, -1), Vector2(-11, 0), Vector2(-15.5, -0.3),
]
const LURKER_ARM: Array[Vector2] = [
	Vector2(-2.6, -9), Vector2(-0.5, -13), Vector2(5, -14.8), Vector2(10, -12.5),
	Vector2(10.2, -8), Vector2(8, -4), Vector2(9.4, -2.6), Vector2(9, 0), Vector2(2.5, 0),
	Vector2(1.8, -3.2), Vector2(-1.2, -5.6),
]
const LURKER_FAR_ARM: Array[Vector2] = [
	Vector2(8, -8), Vector2(13, -7), Vector2(16, -3.6), Vector2(17, -1), Vector2(13, -0.2),
	Vector2(10, -3),
]
const LURKER_HEAD: Array[Vector2] = [
	Vector2(8, -12.5), Vector2(13, -13), Vector2(18, -10.8), Vector2(21.5, -7.6),
	Vector2(20.5, -5.4), Vector2(15, -4.8), Vector2(9.5, -6),
]
const LURKER_MOUTH: Array[Vector2] = [
	Vector2(20.6, -6.6), Vector2(17.5, -6.6), Vector2(14.5, -5.9),
]
const LURKER_CLAW: Array[Vector2] = [
	Vector2(-1.2, -2), Vector2(0.4, -3.2), Vector2(2.6, -2.4), Vector2(4.2, 1.4),
	Vector2(1.4, -0.6), Vector2(-0.8, -0.2),
]
## 어깨에 박힌 쇠붙이와 그 가장자리를 넘어온 살(쇠붙이 가운데에서 잰 자리)
const LURKER_PLATE: Array[Vector2] = [
	Vector2(-5.4, -1.9), Vector2(4, -3.9), Vector2(5.2, 1.8), Vector2(-4.3, 3.9),
]
const LURKER_RIM: Array[Vector2] = [
	Vector2(-5.6, -2.1), Vector2(-2, -2.3), Vector2(0.7, -3.5), Vector2(4.3, -4.1),
	Vector2(4, -1.1), Vector2(5.4, 2.1), Vector2(1.8, 2.5), Vector2(-0.9, 3.8), Vector2(-4.6, 4.1),
	Vector2(-4.5, 1.1),
]
const LURKER_PLATE_AT := Vector2(4, -9.8)
const LURKER_EYE_AT := Vector2(15.4, -9.4)
const IRON := Color("8b98a4")
const CLAW := Color("e6dcc4")
const BLIND_EYE := Color("f4f6ee")


static func has_shape(shape: String) -> bool:
	return shape in [EntitySprites.SHAPE_FERAL_DOG, EntitySprites.SHAPE_WILD_BOAR,
		EntitySprites.SHAPE_CAVE_LURKER]


static func draw(
	canvas: CanvasItem, foot: Vector2, colour: Color, resting: bool, scale: float, shape: String
) -> void:
	if shape == EntitySprites.SHAPE_WILD_BOAR:
		_draw_boar(canvas, foot, colour, resting, scale)
	elif shape == EntitySprites.SHAPE_CAVE_LURKER:
		_draw_lurker(canvas, foot, colour, resting, scale)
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


static func _draw_lurker(canvas: CanvasItem, foot: Vector2, colour: Color, resting: bool, s: float) -> void:
	var dark := colour.darkened(0.35)
	var light := colour.lightened(0.12)
	# 쉴 때는 다리를 둔 채 몸만 바닥에 붙인다
	var body := foot + Vector2(0, 1.6 * s if resting else 0.0)
	_blob(canvas, LURKER_FAR_ARM, foot, dark, s)
	_claws(canvas, foot + Vector2(20.2 * s, 0), CLAW.darkened(0.3), 2, s)
	_blob(canvas, LURKER_BODY, body, colour, s)
	_blob(canvas, LURKER_HAUNCH, body, colour.darkened(0.12), s)
	_blob(canvas, LURKER_ARM, foot, light, s)
	var plate_at := body + LURKER_PLATE_AT * s
	canvas.draw_colored_polygon(_placed(LURKER_PLATE, plate_at, s), IRON)
	canvas.draw_line(plate_at + Vector2(-3.4, -0.8) * s, plate_at + Vector2(3, -2.2) * s, IRON.lightened(0.5), s)
	var rim := _closed(_smooth(_placed(LURKER_RIM, plate_at, s)))
	canvas.draw_polyline(_closed(_smooth(_placed(LURKER_RIM, plate_at, s * 0.9))), OUTLINE, 1.7 * s, true)
	canvas.draw_polyline(rim, light, 1.7 * s, true)
	_blob(canvas, LURKER_HEAD, body, light, s)
	canvas.draw_polyline(_placed(LURKER_MOUTH, body, s), dark, 0.9 * s, true)
	canvas.draw_circle(body + LURKER_EYE_AT * s, 1.8 * s, dark)
	canvas.draw_circle(body + LURKER_EYE_AT * s, 1.3 * s, BLIND_EYE)
	_claws(canvas, foot + Vector2(8.5 * s, 0), CLAW, 3, s)


static func _claws(canvas: CanvasItem, at: Vector2, colour: Color, count: int, s: float) -> void:
	for i: int in count:
		var claw := _placed(LURKER_CLAW, at + Vector2(-3.6 + i * 3.4, 0) * s, s)
		canvas.draw_colored_polygon(claw, colour)
		canvas.draw_polyline(_closed(claw), OUTLINE, 0.8, true)


static func _blob(canvas: CanvasItem, points: Array[Vector2], at: Vector2, colour: Color, s: float) -> void:
	var outline := _smooth(_placed(points, at, s))
	canvas.draw_colored_polygon(outline, colour)
	canvas.draw_polyline(_closed(outline), OUTLINE, 1.5, true)


static func _placed(points: Array[Vector2], at: Vector2, s: float) -> PackedVector2Array:
	var result := PackedVector2Array()
	for point: Vector2 in points:
		result.append(at + point * s)
	return result


## 닫힌 윤곽의 꺾인 곳을 둥글린다
static func _smooth(points: PackedVector2Array) -> PackedVector2Array:
	var result := PackedVector2Array()
	var count := points.size()
	for i: int in count:
		for step: int in 5:
			result.append(points[i].cubic_interpolate(points[(i + 1) % count], points[i - 1],
				points[(i + 2) % count], step / 5.0))
	return result


static func _closed(points: PackedVector2Array) -> PackedVector2Array:
	var result := points.duplicate()
	result.append(points[0])
	return result
