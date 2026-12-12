class_name FigurePainter
extends RefCounted

## 외형 1단계 절차 도형(spec.client.char-appearance design 4장, 목업 `figure.js`).
##
## `LookLayers.figure` 가 만든 모습을 그린다. 전체 높이 56, 머리 반지름 10 이고 발이 기준점이다.
## 방 화면 1배, 전투 화면 2배, 미리보기 4배는 호출하는 쪽의 변환 배율이다. 상의·하의 무늬처럼
## 1~2px 가 되는 것은 `detail` 이 참일 때만 그린다. 장비가 가린 부위는 그 장비 색으로 그린다.

const OUTLINE := Color(0, 0, 0, 0.55)
const SHADOW := Color(0, 0, 0, 0.35)
const LINE := 1.2
## 감발(feet_wraps)과 천 감개(hands_wraps)의 천 색, 가죽 손목 색
const WRAP := Color("b8a98c")
const CUFF_CLOTH := Color("cfc6b4")
const CUFF_LEATHER := Color("5a4330")
const VEST_SHIRT := Color("cfc6b4")
## 쉬는 중이면 윗몸을 이만큼 내린다
const SIT_DROP := 14.0
const SKIRTS: Array[String] = ["legs_short_skirt", "legs_long_skirt", "legs_split_skirt", "legs_pleated_skirt", "legs_robe"]
## 소매 id → 어깨에서 내려오는 길이
const SLEEVES := {
	"arms_long": 16.0, "arms_short": 7.0, "arms_bare": 0.0, "arms_rolled": 9.0, "arms_puffed": 10.0,
	"arms_cuffed": 16.0, "arms_wrapped": 16.0, "arms_torn": 11.0,
}

var _canvas: CanvasItem
var _origin := Vector2.ZERO
var _modulate := Color.WHITE


## 발 위치에 인물을 그린다. lift: 걷는 동안 뜨는 높이(그림자는 바닥에 남는다). modulate: 전체에 곱하는 색
static func draw(
	canvas: CanvasItem, foot: Vector2, figure: Dictionary, resting: bool = false, lift: float = 0.0,
	modulate: Color = Color.WHITE, detail: bool = true
) -> void:
	draw_shadow(canvas, foot, modulate)
	foot.y -= lift
	draw_body(canvas, foot, figure, resting, modulate, detail)


## 발밑 그림자. 걸어도 바닥에 남는다
static func draw_shadow(canvas: CanvasItem, foot: Vector2, modulate: Color = Color.WHITE) -> void:
	canvas.draw_colored_polygon(RoomPainter.ellipse(foot, 18.0, 7.0), SHADOW * Color(1, 1, 1, modulate.a))


## 그림자 없이 몸만. `FigureCache` 가 텍스처로 구울 때도 이것을 쓴다
static func draw_body(
	canvas: CanvasItem, foot: Vector2, figure: Dictionary, resting: bool = false,
	modulate: Color = Color.WHITE, detail: bool = true
) -> void:
	var painter := FigurePainter.new()
	painter._canvas = canvas
	painter._modulate = modulate
	painter._paint(foot, figure, resting, detail)


func _paint(foot: Vector2, f: Dictionary, resting: bool, detail: bool) -> void:
	var gear: Dictionary = f.get("gear", {})
	var wide := Protocol.as_string(f.get("body")) == "body_2"
	var top := 9.5 if wide else 12.0
	var low := 11.0 if wide else 10.0
	var hip := 12.0 if wide else 10.0
	var skin: Color = f.get("skin_rgb", Color.WHITE)
	var hair_rgb: Color = f.get("hair_rgb", Color.BLACK)
	var upper := foot + Vector2(0, SIT_DROP if resting else 0.0)
	var helmet: Variant = gear.get("head")

	_origin = upper
	var hair := Protocol.as_string(f.get("hair"))
	if helmet == null and LookShapes.BACK_HAIR.has(hair):
		var bottom: float = LookShapes.BACK_HAIR[hair]
		_poly([Vector2(-11, -40), Vector2(-12, bottom), Vector2(12, bottom), Vector2(11, -40)], hair_rgb)

	_origin = foot
	if resting:
		_draw_seated(f, gear, hip, skin)
	else:
		_draw_legs(f, gear, low, hip, skin, detail)

	_origin = upper
	_draw_arms(f, gear, top, skin, detail)
	_draw_torso(f, gear, top, low, detail)
	_canvas.draw_circle(_at(Vector2(0, -42)), 10.0, _tone(skin))
	_canvas.draw_circle(_at(Vector2(0, -42)), 10.0, _tone(OUTLINE), false, LINE, true)
	var beard := Protocol.as_string(f.get("beard"))
	var beard_colour := Color(hair_rgb, LookShapes.BEARD_OPACITY.get(beard, 1.0))
	for shape: PackedVector2Array in LookShapes.beard_polygons(beard):
		_fill(shape, beard_colour)
	if helmet is Color:
		_draw_helmet(helmet)
		return
	for shape: PackedVector2Array in LookShapes.hair_polygons(hair):
		_poly(shape, hair_rgb, 1.0)


## 신발과 하의. 치마는 사다리꼴 하나, 바지는 두 다리다
func _draw_legs(f: Dictionary, gear: Dictionary, low: float, hip: float, skin: Color, detail: bool) -> void:
	var feet := Protocol.as_string(f.get("feet"))
	var shoe_gear: Variant = gear.get("feet")
	var foot_h := 7.0 if feet == "feet_boots" or shoe_gear != null else 3.5
	var foot_c: Color = f.get("feet_rgb", Color.BLACK)
	if shoe_gear is Color:
		foot_c = shoe_gear
	elif feet == "feet_bare":
		foot_c = skin
	elif feet == "feet_wraps":
		foot_c = WRAP
	_box(Rect2(-(hip - 0.5), -foot_h, hip - 1.5, foot_h), foot_c)
	_box(Rect2(1, -foot_h, hip - 1.5, foot_h), foot_c)

	var legs := Protocol.as_string(f.get("legs"))
	var colour: Color = f.get("legs_rgb", Color.GRAY)
	var leg_gear: Variant = gear.get("legs")
	if leg_gear is Color:
		legs = "legs_trousers"
		colour = leg_gear
	var skirt := SKIRTS.has(legs)
	var bottom := -foot_h
	if legs == "legs_shorts":
		bottom = -10.0
		_box(Rect2(-(hip - 1), -10, hip - 2, 10 - foot_h), skin)
		_box(Rect2(1, -10, hip - 2, 10 - foot_h), skin)
	elif skirt:
		bottom = -9.0 if legs == "legs_short_skirt" else -3.0
	if skirt:
		var hem_flare := 4.0 if legs == "legs_pleated_skirt" else (1.0 if legs == "legs_robe" else 2.5)
		_poly([Vector2(-low, -16), Vector2(low, -16), Vector2(hip + hem_flare, bottom), Vector2(-hip - hem_flare, bottom)], colour)
		if detail and legs == "legs_split_skirt":
			_line(Vector2(0, -12), Vector2(0, bottom), colour.darkened(0.35), 1.4)
		if detail and legs == "legs_pleated_skirt":
			for x: float in [-6.0, -2.0, 2.0, 6.0]:
				_line(Vector2(x * 0.6, -15), Vector2(x, bottom), colour.darkened(0.3), 0.9)
		return
	var flare := 1.5 if legs == "legs_wide" else 0.0
	_poly([Vector2(-low, -16), Vector2(-0.6, -16), Vector2(-0.6, bottom), Vector2(-hip - flare, bottom)], colour)
	_poly([Vector2(low, -16), Vector2(0.6, -16), Vector2(0.6, bottom), Vector2(hip + flare, bottom)], colour)
	if not detail:
		return
	match legs:
		"legs_wrapped":
			for y: float in [-12.0, -9.0, -6.0]:
				_line(Vector2(-hip, y), Vector2(hip, y), colour.lightened(0.35), 0.9)
		"legs_patched", "legs_reinforced":
			_rect(Rect2(-7, -11, 4, 4), colour.lightened(0.25))
			_rect(Rect2(3, -14, 4, 3.5), colour.darkened(0.25))
		"legs_torn":
			for side: float in [-1.0, 1.0]:
				var points: Array[Vector2] = []
				for k: int in 5:
					points.append(Vector2(side * (hip - 2.0 * k), bottom - (3.0 if k % 2 == 1 else 0.0)))
				_strip(points, colour.darkened(0.4), 1.0)


## 쉬는 중: 무릎을 앞으로 접은 하의와 신발만 짧게 그린다
func _draw_seated(f: Dictionary, gear: Dictionary, hip: float, skin: Color) -> void:
	var colour: Color = gear.get("legs", f.get("legs_rgb", Color.GRAY))
	var foot_c: Color = gear.get("feet", skin if Protocol.as_string(f.get("feet")) == "feet_bare" else f.get("feet_rgb", Color.BLACK))
	_poly([Vector2(-hip - 1, -6), Vector2(hip + 1, -6), Vector2(hip + 3, 0), Vector2(-hip - 3, 0)], colour)
	_box(Rect2(-hip - 3, -3, 5, 3), foot_c)
	_box(Rect2(hip - 2, -3, 5, 3), foot_c)


## 팔: 피부 위에 소매(상의 색), 아래에 손목 띠
func _draw_arms(f: Dictionary, gear: Dictionary, top: float, skin: Color, detail: bool) -> void:
	var arms := Protocol.as_string(f.get("arms"))
	var sleeve: float = SLEEVES.get(arms, 16.0)
	var colour: Color = f.get("sleeve_rgb", Color.GRAY)
	var hands := Protocol.as_string(f.get("hands"))
	var cuff: Color = skin
	if gear.get("hands") is Color:
		cuff = gear.get("hands")
	elif hands == "hands_wraps":
		cuff = CUFF_CLOTH
	elif hands == "hands_leather":
		cuff = CUFF_LEATHER
	var arm_x := top + 0.5
	for side: float in [-1.0, 1.0]:
		var x := -arm_x - 5.0 if side < 0.0 else arm_x
		_box(Rect2(x, -33, 5, 16), skin)
		if sleeve > 0.0:
			var puffed := arms == "arms_puffed"
			_box(Rect2(x - (0.8 if puffed else 0.0), -33, 6.6 if puffed else 5.0, sleeve), colour)
			if detail:
				match arms:
					"arms_rolled":
						_rect(Rect2(x, -33 + sleeve - 2, 5, 2), colour.lightened(0.3))
					"arms_cuffed":
						_rect(Rect2(x, -19.5, 5, 2.5), colour.lightened(0.45))
					"arms_wrapped":
						for y: float in [-30.0, -26.0, -22.0]:
							_line(Vector2(x, y), Vector2(x + 5, y + 2), colour.lightened(0.35), 0.9)
					"arms_torn":
						_strip([Vector2(x, -33 + sleeve), Vector2(x + 1.2, -35 + sleeve), Vector2(x + 2.4, -33 + sleeve),
							Vector2(x + 3.6, -35 + sleeve), Vector2(x + 5, -33 + sleeve)], colour.darkened(0.4), 0.9)
		_box(Rect2(x - 0.3, -19, 5.6, 3.4), cuff, 0.9)


## 상의. 장비가 가리면 장비 색의 민무늬 몸통에 허리 띠 하나다
func _draw_torso(f: Dictionary, gear: Dictionary, top: float, low: float, detail: bool) -> void:
	var torso := Protocol.as_string(f.get("torso"))
	var colour: Color = f.get("torso_rgb", Color.GRAY)
	var armour: Variant = gear.get("torso")
	if armour is Color:
		colour = armour
		_poly([Vector2(-top, -34), Vector2(top, -34), Vector2(low + 1, -15), Vector2(-low - 1, -15)], colour)
		if detail:
			_line(Vector2(-low, -19), Vector2(low, -19), colour.darkened(0.35), 2.0)
		return
	var hem := -11.0 if torso == "torso_short_coat" else (-9.0 if torso == "torso_robe" else -15.0)
	var flare := 0.0 if hem < -15.0 else 1.0
	_poly([Vector2(-top, -34), Vector2(top, -34), Vector2(low + flare, hem), Vector2(-low - flare, hem)], colour)
	var dark := colour.darkened(0.3)
	var light := colour.lightened(0.3)
	# 조끼 안 셔츠와 어깨 망토는 1배에서도 보이는 면이다
	if torso == "torso_vest":
		_fill(PackedVector2Array([_at(Vector2(-3, -34)), _at(Vector2(3, -34)), _at(Vector2(2.5, -15)), _at(Vector2(-2.5, -15))]), VEST_SHIRT)
	elif torso == "torso_mantle":
		_fill(PackedVector2Array([_at(Vector2(-top - 1, -34)), _at(Vector2(top + 1, -34)), _at(Vector2(top - 1, -27)), _at(Vector2(-top + 1, -27))]), dark)
	if not detail:
		return
	match torso:
		"torso_tunic":
			_line(Vector2(-low, -20), Vector2(low, -20), dark, 2.0)
		"torso_shirt":
			_strip([Vector2(-4, -34), Vector2(0, -29), Vector2(4, -34)], dark, 1.2)
		"torso_jerkin":
			_line(Vector2(0, -33), Vector2(0, -16), dark, 1.0)
			for y: float in [-30.0, -26.0, -22.0]:
				_line(Vector2(-2, y), Vector2(2, y + 2), light, 0.8)
				_line(Vector2(2, y), Vector2(-2, y + 2), light, 0.8)
		"torso_short_coat":
			_line(Vector2(0, -34), Vector2(0, hem), dark, 1.2)
			_line(Vector2(-low, -20), Vector2(low, -20), dark, 1.2)
		"torso_robe":
			_strip([Vector2(-4, -34), Vector2(0, -26), Vector2(4, -34)], light, 1.4)
		"torso_wrap":
			_line(Vector2(-top, -34), Vector2(low, -18), dark, 1.4)
		"torso_laced":
			for y: float in [-31.0, -27.0, -23.0, -19.0]:
				_line(Vector2(-2.5, y), Vector2(2.5, y + 2.5), dark, 0.8)
				_line(Vector2(2.5, y), Vector2(-2.5, y + 2.5), dark, 0.8)
		"torso_patched":
			_rect(Rect2(-8, -30, 5, 5), light)
			_rect(Rect2(3, -23, 5, 4), dark)
		"torso_torn":
			var points: Array[Vector2] = []
			for k: int in 9:
				points.append(Vector2(-low - 1 + 2.5 * k, -15 - (3.0 if k % 2 == 1 else 0.0)))
			_strip(points, dark, 1.0)
		"torso_padded":
			for y: float in [-30.0, -26.0, -22.0, -18.0]:
				_line(Vector2(-low, y), Vector2(low, y), dark, 0.9)


func _draw_helmet(colour: Color) -> void:
	var dome := SvgPath.polygons("M-11.5,-40 A11.5,11.5 0 0 1 11.5,-40 L11.5,-38 L-11.5,-38Z")
	for shape: PackedVector2Array in dome:
		_poly(shape, colour)
	_fill(PackedVector2Array([_at(Vector2(-1, -53)), _at(Vector2(1, -53)), _at(Vector2(1, -38)), _at(Vector2(-1, -38))]), colour.darkened(0.25))


func _at(point: Vector2) -> Vector2:
	return _origin + point


func _tone(colour: Color) -> Color:
	return colour * _modulate


## 채우고 윤곽을 긋는다. points 는 로컬 좌표(Array[Vector2] 또는 PackedVector2Array)
func _poly(points: Variant, colour: Color, width: float = LINE) -> void:
	var shape := PackedVector2Array()
	for point: Vector2 in points:
		shape.append(_at(point))
	_fill(shape, colour)
	shape.append(shape[0])
	_canvas.draw_polyline(shape, _tone(OUTLINE), width, true)


## 이미 옮긴 좌표의 다각형을 채운다. 삼각형으로 나눌 수 없으면 건너뛴다
func _fill(shape: PackedVector2Array, colour: Color) -> void:
	if shape.size() >= 3 and not Geometry2D.triangulate_polygon(shape).is_empty():
		_canvas.draw_colored_polygon(shape, _tone(colour))


func _box(rect: Rect2, colour: Color, width: float = LINE) -> void:
	var moved := Rect2(_at(rect.position), rect.size)
	_canvas.draw_rect(moved, _tone(colour))
	_canvas.draw_rect(moved, _tone(OUTLINE), false, width)


func _rect(rect: Rect2, colour: Color) -> void:
	_canvas.draw_rect(Rect2(_at(rect.position), rect.size), _tone(colour))


func _line(from: Vector2, to: Vector2, colour: Color, width: float) -> void:
	_canvas.draw_line(_at(from), _at(to), _tone(colour), width, true)


func _strip(points: Array, colour: Color, width: float) -> void:
	var line := PackedVector2Array()
	for point: Vector2 in points:
		line.append(_at(point))
	_canvas.draw_polyline(line, _tone(colour), width, true)
