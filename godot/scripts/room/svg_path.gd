class_name SvgPath
extends RefCounted

## SVG 경로 문자열(`d`)을 다각형으로 바꾼다. 외형 도형(`FigurePainter`)의 머리·수염 모양을
## 목업(`figure.js`)과 같은 문자열로 적기 위해 쓴다.
##
## 명령은 M L H V Q A Z(소문자 상대 좌표 포함)만 안다. 곡선과 호는 짧은 선분으로 나눈다.
## 하위 경로(M … Z) 하나가 다각형 하나다.

const CURVE_STEPS := 8
const TOKEN := r"[MmLlHhVvQqAaZz]|[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?"
## 명령 → 인자 수
const ARITY := {"M": 2, "L": 2, "H": 1, "V": 1, "Q": 4, "A": 7, "Z": 0}

static var _regex: RegEx = null


static func polygons(d: String) -> Array[PackedVector2Array]:
	if _regex == null:
		_regex = RegEx.create_from_string(TOKEN)
	var tokens: Array[String] = []
	for match: RegExMatch in _regex.search_all(d):
		tokens.append(match.get_string())
	var out: Array[PackedVector2Array] = []
	var points := PackedVector2Array()
	var pen := Vector2.ZERO
	var start := Vector2.ZERO
	var command := ""
	var i := 0
	while i < tokens.size():
		if tokens[i].length() == 1 and ARITY.has(tokens[i].to_upper()):
			command = tokens[i]
			i += 1
		var upper := command.to_upper()
		var relative := command != upper
		if upper == "Z":
			if points.size() >= 3:
				out.append(points)
			points = PackedVector2Array()
			pen = start
			command = ""
			continue
		var count: int = ARITY.get(upper, 0)
		if count == 0 or i + count > tokens.size():
			break
		var args: Array[float] = []
		for k: int in count:
			args.append(tokens[i + k].to_float())
		i += count
		var base := pen if relative else Vector2.ZERO
		match upper:
			"M":
				if points.size() >= 3:
					out.append(points)
				pen = base + Vector2(args[0], args[1])
				start = pen
				points = PackedVector2Array([pen])
				# 이어지는 좌표 쌍은 L 이다
				command = "l" if relative else "L"
			"L":
				pen = base + Vector2(args[0], args[1])
				points.append(pen)
			"H":
				pen = Vector2((pen.x if relative else 0.0) + args[0], pen.y)
				points.append(pen)
			"V":
				pen = Vector2(pen.x, (pen.y if relative else 0.0) + args[0])
				points.append(pen)
			"Q":
				var control := base + Vector2(args[0], args[1])
				var end := base + Vector2(args[2], args[3])
				for s: int in range(1, CURVE_STEPS + 1):
					var t := float(s) / CURVE_STEPS
					points.append(pen.lerp(control, t).lerp(control.lerp(end, t), t))
				pen = end
			"A":
				var end := base + Vector2(args[5], args[6])
				points.append_array(arc(pen, Vector2(args[0], args[1]), args[3] != 0.0, args[4] != 0.0, end))
				pen = end
	if points.size() >= 3:
		out.append(points)
	return out


## 끝점 표기 호(SVG 1.1 F.6.5, 기울기 0)를 선분 점으로. 시작점은 빼고 끝점은 넣는다
static func arc(from: Vector2, radii: Vector2, large: bool, sweep: bool, to: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	var rx := absf(radii.x)
	var ry := absf(radii.y)
	if rx == 0.0 or ry == 0.0 or from == to:
		out.append(to)
		return out
	var half := (from - to) * 0.5
	var scale := (half.x * half.x) / (rx * rx) + (half.y * half.y) / (ry * ry)
	if scale > 1.0:
		rx *= sqrt(scale)
		ry *= sqrt(scale)
	var num := rx * rx * ry * ry - rx * rx * half.y * half.y - ry * ry * half.x * half.x
	var den := rx * rx * half.y * half.y + ry * ry * half.x * half.x
	var coef := sqrt(maxf(0.0, num / den)) if den > 0.0 else 0.0
	if large == sweep:
		coef = -coef
	var centre_local := Vector2(coef * rx * half.y / ry, -coef * ry * half.x / rx)
	var centre := centre_local + (from + to) * 0.5
	var u := Vector2((half.x - centre_local.x) / rx, (half.y - centre_local.y) / ry)
	var v := Vector2((-half.x - centre_local.x) / rx, (-half.y - centre_local.y) / ry)
	var theta := u.angle()
	var delta := u.angle_to(v)
	if not sweep and delta > 0.0:
		delta -= TAU
	elif sweep and delta < 0.0:
		delta += TAU
	var steps := maxi(4, int(ceil(absf(delta) / TAU * 24.0)))
	for s: int in range(1, steps + 1):
		var t := theta + delta * s / steps
		out.append(centre + Vector2(cos(t) * rx, sin(t) * ry))
	out[out.size() - 1] = to
	return out
