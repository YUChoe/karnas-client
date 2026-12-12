class_name LookShapes
extends RefCounted

## 외형 1단계 도형의 머리 모양 24·수염 10 윤곽(목업 `mockups/src/figure.js` 와 같은 경로).
##
## 좌표는 발이 (0, 0), 머리 중심이 (0, -42), 머리 반지름 10 인 56px 인물 기준이다. 목업의 옆 밀어 올림과
## 바람 머리는 윤곽이 스스로 겹쳐 삼각형으로 나눌 수 없어 겹치지 않게 고쳤다.
## `FigurePainter` 가 배율을 곱해 그린다. 다각형은 처음 쓸 때 만들어 둔다.

const CAP := "M-10.8,-41 A10.8,10.8 0 0 1 10.8,-41 Q6,-46 0,-45 Q-6,-46 -10.8,-41Z"
const THIN := "M-10.2,-44 A10.2,10.2 0 0 1 10.2,-44 Q0,-49 -10.2,-44Z"
## 어깨 아래로 내려오는 머리. 몸 뒤에 먼저 그린다. id → 아래 끝 y
const BACK_HAIR := {"hair_shoulder": -33.0, "hair_long": -26.0, "hair_long_straight": -26.0}
## 수염 id → 불투명도. 없는 id 는 1
const BEARD_OPACITY := {"beard_stubble": 0.5}

static var _hair_cache: Dictionary = {}
static var _beard_cache: Dictionary = {}


static func hair_polygons(id: String) -> Array[PackedVector2Array]:
	if not _hair_cache.has(id):
		_hair_cache[id] = SvgPath.polygons(hair_path(id))
	var out: Array[PackedVector2Array] = []
	out.assign(_hair_cache[id])
	return out


static func beard_polygons(id: String) -> Array[PackedVector2Array]:
	if not _beard_cache.has(id):
		_beard_cache[id] = SvgPath.polygons(beard_path(id))
	var out: Array[PackedVector2Array] = []
	out.assign(_beard_cache[id])
	return out


static func _bun(x: float, y: float, r: float) -> String:
	return " M%s,%s a%s,%s 0 1 0 %s,0 a%s,%s 0 1 0 %s,0Z" % [x - r, y, r, r, 2.0 * r, r, r, -2.0 * r]


static func _braid(x: float) -> String:
	return _bun(x, -38, 3.0) + _bun(x, -33, 2.7) + _bun(x, -28, 2.4)


static func hair_path(id: String) -> String:
	match id:
		"hair_none":
			return ""
		"hair_buzz":
			return "M-10,-45 A10,10 0 0 1 10,-45 Q0,-48.5 -10,-45Z"
		"hair_crop":
			return THIN
		"hair_short":
			return CAP
		"hair_side_part":
			return "M-11,-41 A11,11 0 0 1 11,-41 Q7,-47 -2,-45 Q-7,-44 -11,-41Z"
		"hair_swept":
			return "M-11,-38 A11,11 0 0 1 10.8,-43 Q4,-46 -4,-43 Q-8,-41 -11,-38Z"
		"hair_messy":
			return "M-11.5,-40 L-10,-47 L-7,-45 L-5,-52 L-1,-48 L2,-54 L4,-48 L8,-51 L8,-46 L11.5,-46 L11,-40 Q5,-45 0,-44 Q-5,-45 -11.5,-40Z"
		"hair_curls":
			return CAP + _bun(-8, -48, 3) + _bun(-2, -52, 3) + _bun(5, -51, 3) + _bun(9, -46, 3)
		"hair_bob":
			return "M-11.5,-41 A11.5,11.5 0 0 1 11.5,-41 L11.5,-36 L9,-37 L8,-42 Q0,-46 -8,-42 L-9,-37 L-11.5,-36Z"
		"hair_shoulder":
			return "M-11.5,-41 A11.5,11.5 0 0 1 11.5,-41 L11.5,-33 L8,-34 L7.5,-41 Q0,-46 -7.5,-41 L-8,-34 L-11.5,-33Z"
		"hair_long":
			return "M-11.5,-41 A11.5,11.5 0 0 1 11.5,-41 L12,-27 L7.5,-28 L7.2,-41 Q0,-46 -7.2,-41 L-7.5,-28 L-12,-27Z"
		"hair_long_straight":
			return "M-11,-43 A11,11 0 0 1 11,-43 L11.5,-25 L8,-26 L7.5,-43 Q0,-47 -7.5,-43 L-8,-26 L-11.5,-25Z"
		"hair_tail":
			return CAP + " M-2,-50 L2,-50 L3,-40 L-3,-40Z"
		"hair_low_tail":
			return CAP + _bun(0, -33, 2.8)
		"hair_bun":
			return CAP + _bun(0, -55, 4.5)
		"hair_top_knot":
			return CAP + _bun(0, -56, 3) + " M-1.5,-53 L1.5,-53 L1,-51 L-1,-51Z"
		"hair_twin_buns":
			return CAP + _bun(-9, -51, 3.5) + _bun(9, -51, 3.5)
		"hair_braid":
			return CAP + _braid(10)
		"hair_twin_braids":
			return CAP + _braid(10) + _braid(-10)
		"hair_crown_braid":
			return CAP + " M-11,-45 Q0,-53 11,-45 L11,-43 Q0,-50 -11,-43Z"
		"hair_side_shave":
			return "M-6,-44 Q-6,-50 -4,-53 Q0,-56 4,-53 Q6,-50 6,-44 Q0,-47 -6,-44Z"
		"hair_tonsure":
			return "M-11,-40 A11,11 0 0 1 -6,-50 L-5,-44 Q-9,-43 -11,-40Z M11,-40 A11,11 0 0 0 6,-50 L5,-44 Q9,-43 11,-40Z"
		"hair_mane":
			return "M-12.5,-38 L-12,-47 L-8,-52 L-3,-55 L3,-55 L8,-52 L12,-47 L12.5,-38 L9,-42 L6,-45 Q0,-46 -6,-45 L-9,-42Z"
		"hair_windswept":
			return "M-11.5,-41 A11.5,11.5 0 0 1 11.5,-41 L14,-37 L9,-41 Q0,-46 -9,-43Z M-10,-45 L-14,-45 L-11,-48Z"
	return CAP


static func beard_path(id: String) -> String:
	match id:
		"beard_stubble":
			return "M-8.5,-39 Q0,-29 8.5,-39 Q0,-33 -8.5,-39Z"
		"beard_moustache":
			return "M-5,-37.5 Q0,-39 5,-37.5 L5,-36 Q0,-37 -5,-36Z"
		"beard_goatee":
			return "M-3,-34 Q0,-35 3,-34 L2,-29 Q0,-28 -2,-29Z"
		"beard_chinstrap":
			return "M-10,-41 Q-9,-31 0,-30 Q9,-31 10,-41 L8.5,-41 Q7,-33 0,-32.5 Q-7,-33 -8.5,-41Z"
		"beard_short":
			return "M-9.6,-38 Q-8,-30 0,-29.5 Q8,-30 9.6,-38 Q0,-34 -9.6,-38Z"
		"beard_full":
			return "M-10,-40 Q-10,-27 0,-25 Q10,-27 10,-40 Q6,-35 0,-35 Q-6,-35 -10,-40Z"
		"beard_long":
			return "M-10,-40 Q-10,-30 -4,-22 L0,-19 L4,-22 Q10,-30 10,-40 Q6,-35 0,-35 Q-6,-35 -10,-40Z"
		"beard_braided":
			return "M-9,-39 Q-8,-31 -2,-30 L-1.5,-22 L1.5,-22 L2,-30 Q8,-31 9,-39 Q0,-34 -9,-39Z"
		"beard_sideburns":
			return "M-10.5,-44 L-8.5,-44 L-8,-37 L-10,-37Z M10.5,-44 L8.5,-44 L8,-37 L10,-37Z"
	return ""
