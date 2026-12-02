class_name Terrain
extends RefCounted

## 지형 22종의 아이콘, 색상, 미니맵 기호.
##
## 목록에 없는 값은 `unknown` 으로 처리한다. 서버가 지형을 추가해도 클라이언트가
## 깨지지 않게 하려는 것이다.
##
## 이모지(`icon`)는 어드민 맵이 쓴다. 이모지는 글리프 고유색이 있어 지형색을 입힐
## 수 없으므로(GL Compatibility + 컬러 이모지 폰트) 게임 미니맵은 단색 기호
## (`glyph`)를 지형색 바탕 위에 그린다. 기호는 이모지 표현이 기본인 코드 포인트를
## 피했다.
##
## 사본 데이터베이스의 방 519개가 모두 `room_type = 'unknown'` 이다. 컬럼은
## 있으나 채워지지 않았고 서버가 값을 설정하는 경로는 어드민 `create_room` 뿐이다.
## 따라서 이 매핑은 당분간 전부 `unknown` 으로 그려진다. `unknown` 은 기호가
## 없고 이름도 표시하지 않는다. 눈에 띄지 않는 것이 목적이다.

const UNKNOWN := "unknown"
## 지형 이름 번역 키 접두어. `ui.terrain.forest` 처럼 쓴다
const NAME_KEY_PREFIX := "ui.terrain."

## `hedge` 가 `grassland` 와 같은 아이콘인 것은 design.md 의 표를 따른 것이다.
const TYPES := {
	"forest": {"icon": "🌲", "color": "2e7d32", "glyph": "♣"},
	"grassland": {"icon": "🌿", "color": "7cb342", "glyph": "″"},
	"coast": {"icon": "🏖️", "color": "d6c187", "glyph": "~"},
	"road": {"icon": "🛤️", "color": "8d6e63", "glyph": "="},
	"castle": {"icon": "🏰", "color": "78909c", "glyph": "♜"},
	"field": {"icon": "🌾", "color": "c0a83a", "glyph": ","},
	"pasture": {"icon": "🐄", "color": "9ccc65", "glyph": "ω"},
	"wilderness": {"icon": "🌳", "color": "33691e", "glyph": "♠"},
	"town": {"icon": "🏘️", "color": "bcaaa4", "glyph": "⌂"},
	"water": {"icon": "💧", "color": "1e88e5", "glyph": "≈"},
	"hedge": {"icon": "🌿", "color": "558b2f", "glyph": "∷"},
	"trail": {"icon": "🚶", "color": "a1887f", "glyph": ":"},
	"cave": {"icon": "🕳️", "color": "424242", "glyph": "Ω"},
	"crypt": {"icon": "💀", "color": "5d4037", "glyph": "†"},
	"building": {"icon": "🏛️", "color": "b0bec5", "glyph": "▣"},
	"harbour": {"icon": "⚓", "color": "0277bd", "glyph": "⊥"},
	"cliff": {"icon": "🧗", "color": "6d4c41", "glyph": "▲"},
	"stable": {"icon": "🐴", "color": "a1662f", "glyph": "∩"},
	"ruins": {"icon": "🏚️", "color": "757575", "glyph": "※"},
	"gate": {"icon": "🚪", "color": "8d6e63", "glyph": "Π"},
	"farmland": {"icon": "🌱", "color": "9e9d24", "glyph": "#"},
	UNKNOWN: {"icon": "❓", "color": "4a4a4a", "glyph": ""},
}


static func type_count() -> int:
	return TYPES.size()


static func is_known(room_type: String) -> bool:
	return TYPES.has(room_type)


## 목록에 없는 값, 빈 값, 문자열이 아닌 값을 `unknown` 으로 바꾼다.
static func normalize(value: Variant) -> String:
	var room_type := Protocol.as_string(value, UNKNOWN)
	return room_type if TYPES.has(room_type) else UNKNOWN


static func icon_of(room_type: String) -> String:
	return Protocol.as_string(_entry(room_type).get("icon"), "❓")


static func color_of(room_type: String) -> Color:
	return Color.html(Protocol.as_string(_entry(room_type).get("color"), "4a4a4a"))


## 미니맵 단색 기호. `unknown` 은 빈 문자열이다.
static func glyph_of(room_type: String) -> String:
	return Protocol.as_string(_entry(room_type).get("glyph"))


## 지형 이름 번역 키. 모르는 값은 `unknown` 의 키다.
static func name_key(room_type: String) -> String:
	return NAME_KEY_PREFIX + normalize(room_type)


static func _entry(room_type: String) -> Dictionary:
	if TYPES.has(room_type):
		return Protocol.as_dict(TYPES[room_type])
	return Protocol.as_dict(TYPES[UNKNOWN])
