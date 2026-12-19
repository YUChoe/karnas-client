class_name KoboldPainter
extends RefCounted

## 코볼드 넷의 기본 도형(item 173 C5, instance-dungeon R9.10). `RoomPainter.draw_actor` 가 부른다.
##
## 개만 한 비늘 사람형이다. 꼬리, 꺾인 다리, 주둥이, 뒤로 난 뿔은 같고 역할마다 차림과 손에 든
## 것이 다르다. 작은 크기에서도 실루엣으로 가른다.
## - 뒤짐꾼: 등에 큰 자루, 짧은 칼
## - 투석꾼: 머리띠, 머리 위로 돌리는 무릿매
## - 덫꾼: 두건, 어깨에 감은 밧줄, 손에 든 말뚝
## - 우두머리: 머리의 붉은 볏, 뼈 목걸이, 망토, 돌촉 창
## 무기(칼·무릿매·말뚝·창)는 `armed` 일 때만 든다. 좌표는 배율 1 에서 발이 (0, 0) 이고 오른쪽을 본다.

const ROLE_SCAVENGER := "scavenger"
const ROLE_SLINGER := "slinger"
const ROLE_TRAPPER := "trapper"
const ROLE_CHIEF := "chief"
## 도형(`EntitySprites.SHAPE_*`) → 역할. 표에 없는 코볼드 도형은 차림 없는 몸만 그린다
const ROLES := {
	EntitySprites.SHAPE_KOBOLD: "",
	EntitySprites.SHAPE_KOBOLD_SCAVENGER: ROLE_SCAVENGER,
	EntitySprites.SHAPE_KOBOLD_SLINGER: ROLE_SLINGER,
	EntitySprites.SHAPE_KOBOLD_TRAPPER: ROLE_TRAPPER,
	EntitySprites.SHAPE_KOBOLD_CHIEF: ROLE_CHIEF,
}

const EYE := Color("f2d14b")
const HORN := Color("e6dcc4")
const BONE := Color("efe7d2")
const SACK := Color("b89a68")
const ROPE := Color("c9a465")
const WOOD := Color("7a5634")
const STONE := Color("9e9a92")
const BLADE := Color("dfe3e8")
const CREST := Color("e0482a")
## 역할별 옷 색
const CLOTH := {
	ROLE_SCAVENGER: Color("6d5a43"),
	ROLE_SLINGER: Color("5c6b4a"),
	ROLE_TRAPPER: Color("3f4250"),
	ROLE_CHIEF: Color("7a2a22"),
}


static func has_shape(shape: String) -> bool:
	return ROLES.has(shape)


## 코볼드 하나. colour: 비늘 색(도형 고유 색 × 틴트). resting 이면 웅크린다.
static func draw(
	canvas: CanvasItem, foot: Vector2, colour: Color, resting: bool, scale: float, shape: String,
	armed: bool
) -> void:
	var role := Protocol.as_string(ROLES.get(shape))
	var s := scale
	# 배율 1 좌표 → 로컬. up 은 엉덩이 위(웅크리면 낮춘다), low 는 발밑이다
	var low := Transform2D(0.0, Vector2(s, s), 0.0, foot)
	var up := low.translated(Vector2(0, 8.0 * s if resting else 0.0))
	var dark := colour.darkened(0.3)
	var cloth := _cloth(role)
	if role == ROLE_CHIEF:
		_poly(canvas, up, [Vector2(-4, -41), Vector2(-15, -8), Vector2(6, -8), Vector2(4, -41)],
			cloth.darkened(0.2))
	if role == ROLE_SCAVENGER:
		_sack(canvas, up * Vector2(-12, -33), s)
	# 꼬리와 다리
	canvas.draw_polyline(PackedVector2Array([up * Vector2(-7, -20), up * Vector2(-15, -13),
		low * Vector2(-21, -6), low * Vector2(-28, -4)]), dark, 4.0 * s, true)
	for leg: Vector2 in [Vector2(-5, -1), Vector2(4, 6)]:
		var hip := up * Vector2(leg.x, -18)
		if resting:
			canvas.draw_line(hip, low * Vector2(leg.x + 7, -1), dark, 4.0 * s)
		else:
			canvas.draw_polyline(PackedVector2Array([hip, low * Vector2(leg.y, -9), low * Vector2(leg.x + 1, 0)]),
				dark, 4.0 * s, true)
	# 몸통, 배, 옷
	var torso: Array[Vector2] = [Vector2(-8, -17), Vector2(7, -17), Vector2(6, -40), Vector2(-6, -40)]
	_poly(canvas, up, torso, colour)
	_poly(canvas, up, [Vector2(1, -19), Vector2(6, -19), Vector2(5, -36), Vector2(1, -36)], colour.lightened(0.28))
	if CLOTH.has(role):
		_poly(canvas, up, [Vector2(-8, -16), Vector2(7, -16), Vector2(7, -24), Vector2(-8, -24)], cloth)
		if role == ROLE_SLINGER or role == ROLE_TRAPPER:
			canvas.draw_line(up * Vector2(-6, -38), up * Vector2(6, -24), cloth.lightened(0.15), 3.0 * s)
	var outline := up * PackedVector2Array(torso)
	outline.append(outline[0])
	canvas.draw_polyline(outline, RoomPainter.OUTLINE, 1.5, true)
	if role == ROLE_TRAPPER:
		_coil(canvas, up * Vector2(-2, -31), s)
	_head(canvas, up.translated(up.basis_xform(Vector2(2, -47))), colour, role)
	if role == ROLE_CHIEF:
		for i: int in range(5):
			canvas.draw_circle(up * Vector2(-5 + i * 2.6, -39 - absf(i - 2) * 1.2), 1.4 * s, BONE)
	_arms(canvas, up, low, role, armed, dark)


## 머리: 둥근 뒤통수와 긴 주둥이, 뒤로 난 뿔, 노란 눈, 역할별 머리 차림. head 의 원점이 머리 가운데다
static func _head(canvas: CanvasItem, head: Transform2D, colour: Color, role: String) -> void:
	var s := head.get_scale().x
	canvas.draw_line(head * Vector2(-4, -5), head * Vector2(-12, -12), HORN, 3.0 * s)
	_poly(canvas, head, [Vector2(4, -5), Vector2(17, -1), Vector2(16, 4), Vector2(4, 6)], colour.lightened(0.08))
	var centre := head * Vector2.ZERO
	canvas.draw_circle(centre, 8.5 * s, colour)
	canvas.draw_circle(centre, 8.5 * s, RoomPainter.OUTLINE, false, 1.5, true)
	canvas.draw_circle(head * Vector2(5, -2), 2.2 * s, EYE)
	canvas.draw_circle(head * Vector2(5.6, -2), 1.0 * s, Color.BLACK)
	canvas.draw_circle(head * Vector2(15, 0), 0.9 * s, colour.darkened(0.3))
	match role:
		ROLE_SLINGER:
			canvas.draw_line(head * Vector2(-8, -3), head * Vector2(6, -7), _cloth(role).lightened(0.2), 2.5 * s)
		ROLE_TRAPPER:
			_poly(canvas, head, [Vector2(-10, 2), Vector2(-6, -9), Vector2(4, -9), Vector2(-14, -16)], _cloth(role))
		ROLE_CHIEF:
			_crest(canvas, head)


## 팔과 손에 든 것. 앞팔은 몸 앞, 투석꾼은 뒷팔을 머리 위로 든다
static func _arms(
	canvas: CanvasItem, up: Transform2D, low: Transform2D, role: String, armed: bool, dark: Color
) -> void:
	var s := up.get_scale().x
	var hand := up * Vector2(11, -28)
	canvas.draw_line(up * Vector2(4, -37), hand, dark, 4.0 * s)
	if not armed:
		return
	match role:
		ROLE_SLINGER:
			var raised := up * Vector2(2, -60)
			canvas.draw_line(up * Vector2(-2, -37), raised, dark, 4.0 * s)
			canvas.draw_line(raised, up * Vector2(-5, -65), ROPE, 1.5 * s)
			canvas.draw_circle(up * Vector2(-7, -66), 3.2 * s, ROPE, false, 1.5 * s, true)
			canvas.draw_circle(up * Vector2(-7, -66), 1.8 * s, STONE)
		ROLE_TRAPPER:
			canvas.draw_line(up * Vector2(10, -20), up * Vector2(13, -42), WOOD, 3.0 * s)
			canvas.draw_line(up * Vector2(13, -42), up * Vector2(13.5, -46), STONE, 2.0 * s)
		ROLE_CHIEF:
			canvas.draw_line(low * Vector2(11, -2), up * Vector2(14, -64), WOOD, 3.0 * s)
			_poly(canvas, up, [Vector2(12, -63), Vector2(17, -64), Vector2(15, -74)], STONE)
		_:
			canvas.draw_line(hand, up * Vector2(17, -37), BLADE, 2.5 * s)


## 등에 진 자루(뒤짐꾼)
static func _sack(canvas: CanvasItem, centre: Vector2, s: float) -> void:
	var points := RoomPainter.ellipse(centre, 9.0 * s, 10.0 * s, 16)
	canvas.draw_colored_polygon(points, SACK)
	points.append(points[0])
	canvas.draw_polyline(points, RoomPainter.OUTLINE, 1.5, true)
	canvas.draw_line(centre + Vector2(-2, -10) * s, centre + Vector2(3, -13) * s, SACK.darkened(0.4), 2.0 * s)


## 어깨에 감은 밧줄(덫꾼)
static func _coil(canvas: CanvasItem, centre: Vector2, s: float) -> void:
	for i: int in range(2):
		var ring := RoomPainter.ellipse(centre + Vector2(0, i * 2.0) * s, 9.0 * s, 5.0 * s, 16)
		ring.append(ring[0])
		canvas.draw_polyline(ring, ROPE, 1.6 * s, true)


## 우두머리의 붉은 볏: 뒤통수에서 이마까지 솟은 가시 넷
static func _crest(canvas: CanvasItem, head: Transform2D) -> void:
	var points: Array[Vector2] = [Vector2(-9, -2)]
	for i: int in range(4):
		var x := -8.0 + i * 4.5
		points.append(Vector2(x + 1.0, -14.0 - (3.0 - absf(i - 1.5)) * 2.0))
		points.append(Vector2(x + 3.5, -7.0))
	points.append(Vector2(6, -6))
	_poly(canvas, head, points, CREST)
	var line := head * PackedVector2Array(points)
	line.append(line[0])
	canvas.draw_polyline(line, RoomPainter.OUTLINE, 1.2, true)


static func _cloth(role: String) -> Color:
	var cloth: Color = CLOTH.get(role, Color.BLACK)
	return cloth


## 배율 1 점들을 xform 으로 옮겨 채운다
static func _poly(canvas: CanvasItem, xform: Transform2D, points: Array, colour: Color) -> void:
	canvas.draw_colored_polygon(xform * PackedVector2Array(points), colour)
