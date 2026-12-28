class_name PadGlyphs
extends RefCounted

## 패드 버튼 표기(게임패드 design 7절, 8.1). 안내 문구는 Xbox 이름(A, B, X, Y, LB, RB, LT, RT, Menu, View)으로
## 쓰고, 그릴 때 이것으로 고른 그림 종류와 확인·취소 바꾸기에 맞춘다.
##
## 문구의 A 는 "확인 버튼", B 는 "취소 버튼"이다. 바꾸었으면 A 자리에 실제로 누를 버튼(오른쪽)의 각인을 쓴다.
## 그림 대신 글자다(새 아셋 없음). Switch 는 각인 그대로라 아래 버튼이 "B" 다.

const AUTO := "auto"
const XBOX := "xbox"
const PLAYSTATION := "playstation"
const SWITCH := "switch"
const STYLES: Array[String] = [AUTO, XBOX, PLAYSTATION, SWITCH]

## 위치(Xbox 이름) → 종류별 각인
const LABELS := {
	# ○ △ □ 는 내장 글꼴(웹 빌드)에 없어 이름으로 쓴다
	PLAYSTATION: {"A": "Cross", "B": "Circle", "X": "Square", "Y": "Triangle", "LB": "L1", "RB": "R1", "LT": "L2", "RT": "R2",
		"Menu": "Options", "View": "Create"},
	SWITCH: {"A": "B", "B": "A", "X": "Y", "Y": "X", "LB": "L", "RB": "R", "LT": "ZL", "RT": "ZR",
		"Menu": "+", "View": "−"},
}

## 설정에서 고른 종류. `AUTO` 면 연결된 패드 이름으로 정한다
static var style := AUTO

static var _pattern: RegEx = null


## 패드 이름으로 종류를 정한다(design 8.1).
static func detect(joy_name: String) -> String:
	var lower := joy_name.to_lower()
	for word: String in ["ps", "dualsense", "dualshock", "sony"]:
		if lower.contains(word):
			return PLAYSTATION
	for word: String in ["nintendo", "switch", "pro controller", "joy-con"]:
		if lower.contains(word):
			return SWITCH
	return XBOX


## 지금 그릴 종류.
static func current() -> String:
	if style != AUTO:
		return style
	var pads := Input.get_connected_joypads()
	return XBOX if pads.is_empty() else detect(Input.get_joy_name(pads[0]))


## 위치 이름 하나의 각인. 확인·취소를 바꾸었으면 A 와 B 의 자리를 바꾼다.
static func label(name: String, kind: String = current()) -> String:
	var table: Dictionary = LABELS.get(kind, {})
	var at := physical(name)
	return str(table.get(at, at))


## 문구의 버튼 이름(A 는 확인, B 는 취소)이 실제로 가리키는 자리(Xbox 이름).
static func physical(name: String) -> String:
	if PadInput.swapped and name == "A":
		return "B"
	if PadInput.swapped and name == "B":
		return "A"
	return name


## 안내 문구 안의 버튼 이름을 모두 바꾼다. 다른 낱말 안의 글자는 건드리지 않는다.
static func text(source: String, kind: String = current()) -> String:
	if kind == XBOX and not PadInput.swapped:
		return source
	if _pattern == null:
		_pattern = RegEx.create_from_string("(?<![\\p{L}\\p{N}])(LB|RB|LT|RT|Menu|View|A|B|X|Y)(?![\\p{L}\\p{N}])")
	var out := ""
	var at := 0
	for found: RegExMatch in _pattern.search_all(source):
		out += source.substr(at, found.get_start() - at) + label(found.get_string(1), kind)
		at = found.get_end()
	return out + source.substr(at)
