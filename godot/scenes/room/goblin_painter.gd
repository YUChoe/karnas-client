class_name GoblinPainter
extends RefCounted

## 고블린 굴 고블린 넷의 역할 차림(item 193, instance-dungeon R9.10). `RoomPainter.draw_actor` 가 사람형 몸을
## 그린 다음 이 차림을 얹는다. 몸은 수풀 고블린과 같아서 한 무리로 보이고, 손에 든 것과 머리로 가른다.
## - 굴 고블린: 녹슨 단검, 손목에 감은 매듭 끈
## - 창잡이: 머리 위로 솟은 긴 나무창
## - 돌팔매꾼: 머리띠, 머리 위로 도는 무릿매, 허리 자루
## - 두목: 붉은 천을 단 녹슨 투구, 이 빠진 도끼
## 무기(단검·창·도끼)는 `armed` 일 때만 든다. 머리 차림은 늘 그린다. 좌표는 배율 1 에서 발이 (0, 0).

const ROLE_WARREN := "warren"
const ROLE_SPEARMAN := "spearman"
const ROLE_SLINGER := "slinger"
const ROLE_BOSS := "boss"
## 도형(`EntitySprites.SHAPE_*`) → 역할
const ROLES := {
	EntitySprites.SHAPE_GOBLIN_WARREN: ROLE_WARREN,
	EntitySprites.SHAPE_GOBLIN_SPEARMAN: ROLE_SPEARMAN,
	EntitySprites.SHAPE_GOBLIN_SLINGER: ROLE_SLINGER,
	EntitySprites.SHAPE_GOBLIN_BOSS: ROLE_BOSS,
}

const WOOD := Color("7a5634")
const IRON := Color("8d8f94")
const RUST := Color("9a5b3c")
const CORD := Color("c9a465")
const CLOTH_RED := Color("c23a2a")
const BAND := Color("5a4636")


static func has_shape(shape: String) -> bool:
	return ROLES.has(shape)


## 역할 차림. foot: 발, resting: 웅크림(몸이 낮아진다), scale: 도형 배율(몸과 같다)
static func draw_gear(
	canvas: CanvasItem, foot: Vector2, resting: bool, scale: float, shape: String, armed: bool
) -> void:
	var role := Protocol.as_string(ROLES.get(shape))
	var s := scale
	var body_h := (18.0 if resting else RoomPainter.BODY_SIZE.y) * s
	var head := foot + Vector2(0, -body_h - RoomPainter.HEAD_RADIUS * s + 2.0 * s)
	var hand := foot + Vector2(RoomPainter.BODY_SIZE.x * 0.5 * s + 1.0 * s, -body_h * 0.45)
	match role:
		ROLE_WARREN:
			_cord_wrist(canvas, hand, s)
			if armed:
				_knife(canvas, hand, s)
		ROLE_SPEARMAN:
			if armed:
				_spear(canvas, hand, s)
		ROLE_SLINGER:
			_headband(canvas, head, s)
			_sling(canvas, head, hand, s)
		ROLE_BOSS:
			_helm(canvas, head, s)
			if armed:
				_axe(canvas, hand, s)


static func _cord_wrist(canvas: CanvasItem, hand: Vector2, s: float) -> void:
	for i: int in 3:
		var at := hand + Vector2(-1.5 + i * 1.5, 2.0 + i * 1.5) * s
		canvas.draw_circle(at, 1.6 * s, CORD)
		canvas.draw_circle(at, 1.6 * s, RoomPainter.OUTLINE, false, 1.0, true)


static func _knife(canvas: CanvasItem, hand: Vector2, s: float) -> void:
	var tip := hand + Vector2(6, -15) * s
	canvas.draw_line(hand, tip, RoomPainter.OUTLINE, 4.0 * s)
	canvas.draw_line(hand, tip, RUST, 2.5 * s)
	canvas.draw_line(hand + Vector2(-3, -2) * s, hand + Vector2(3, 1) * s, WOOD, 2.5 * s)


static func _spear(canvas: CanvasItem, hand: Vector2, s: float) -> void:
	var butt := hand + Vector2(-1, 10) * s
	var top := hand + Vector2(3, -52) * s
	canvas.draw_line(butt, top, RoomPainter.OUTLINE, 4.0 * s)
	canvas.draw_line(butt, top, WOOD, 2.5 * s)
	var tip := PackedVector2Array([top + Vector2(-3, 1) * s, top + Vector2(3, 1) * s, top + Vector2(0.5, -9) * s])
	canvas.draw_colored_polygon(tip, IRON)
	canvas.draw_polyline(PackedVector2Array([tip[0], tip[1], tip[2], tip[0]]), RoomPainter.OUTLINE, 1.0, true)
	# 창대에 감은 매듭 끈
	canvas.draw_line(top + Vector2(-2, 7) * s, top + Vector2(3, 5) * s, CORD, 1.5 * s)


static func _headband(canvas: CanvasItem, head: Vector2, s: float) -> void:
	var r := RoomPainter.HEAD_RADIUS * s
	canvas.draw_line(head + Vector2(-r, -2.0 * s), head + Vector2(r, -2.0 * s), BAND, 3.0 * s)


## 머리 위에서 도는 무릿매와 허리 자루
static func _sling(canvas: CanvasItem, head: Vector2, hand: Vector2, s: float) -> void:
	var centre := head + Vector2(7, -15) * s
	canvas.draw_arc(centre, 7.0 * s, 0.0, TAU, 20, RoomPainter.OUTLINE, 3.0 * s, true)
	canvas.draw_arc(centre, 7.0 * s, 0.0, TAU, 20, CORD, 1.5 * s, true)
	canvas.draw_circle(centre + Vector2(7, 0) * s, 2.2 * s, IRON)
	canvas.draw_line(hand + Vector2(-1, 2) * s, centre + Vector2(0, 6) * s, CORD, 1.0 * s)
	canvas.draw_circle(hand + Vector2(-13, 8) * s, 3.4 * s, BAND)


## 붉은 천을 단 녹슨 투구
static func _helm(canvas: CanvasItem, head: Vector2, s: float) -> void:
	var r := RoomPainter.HEAD_RADIUS * s
	var dome := PackedVector2Array()
	for i: int in 13:
		var a := PI + PI * float(i) / 12.0
		dome.append(head + Vector2(cos(a) * (r + 1.5 * s), sin(a) * (r + 1.5 * s) + 1.0 * s))
	canvas.draw_colored_polygon(dome, RUST)
	canvas.draw_polyline(dome, RoomPainter.OUTLINE, 1.5, true)
	canvas.draw_line(head + Vector2(-r - 1.5 * s, 1.0 * s), head + Vector2(r + 1.5 * s, 1.0 * s), CLOTH_RED, 2.5 * s)
	for dx: float in [-1.0, 1.0]:
		var at := head + Vector2(dx * (r + 1.0 * s), 2.0 * s)
		canvas.draw_line(at, at + Vector2(dx * 2.0, 9.0) * s, CLOTH_RED, 2.0 * s)


static func _axe(canvas: CanvasItem, hand: Vector2, s: float) -> void:
	var top := hand + Vector2(5, -26) * s
	canvas.draw_line(hand + Vector2(-1, 5) * s, top, RoomPainter.OUTLINE, 4.0 * s)
	canvas.draw_line(hand + Vector2(-1, 5) * s, top, WOOD, 2.5 * s)
	var blade := PackedVector2Array([top + Vector2(0, -2) * s, top + Vector2(9, -6) * s,
		top + Vector2(10, 5) * s, top + Vector2(0, 3) * s])
	canvas.draw_colored_polygon(blade, IRON)
	canvas.draw_polyline(PackedVector2Array([blade[0], blade[1], blade[2], blade[3], blade[0]]),
		RoomPainter.OUTLINE, 1.2, true)
