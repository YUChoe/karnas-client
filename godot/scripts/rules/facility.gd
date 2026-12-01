class_name Facility
extends RefCounted

## 지도에 표시하는 고정 시설의 기호와 색.
##
## 서버가 `nearby_rooms[].facilities` 에 시설 값 배열을 싣는다. 값은 계약
## (server-to-client.md `room_info`)의 `respawn`, `sanctuary`, `shop` 이다.
## 계약대로 모르는 값은 무시한다. 퀘스트 목표는 시설이 아니며 지도에 넣지 않는다
## (owner 결정 2026-12-01).

const RESPAWN := "respawn"
const SANCTUARY := "sanctuary"
const SHOP := "shop"
const NAME_KEY_PREFIX := "ui.map.facility."

## 그리는 순서가 곧 우선순위다. 칸이 작아 표식 하나만 그릴 때 앞의 것을 고른다
const TYPES := {
	RESPAWN: {"glyph": "✚", "color": "e57373"},
	SANCTUARY: {"glyph": "✦", "color": "fff59d"},
	SHOP: {"glyph": "$", "color": "ffd54f"},
}


static func is_known(facility: String) -> bool:
	return TYPES.has(facility)


## 방 페이로드에서 시설 배열을 뽑는다. 모르는 값과 중복을 버리고 우선순위로 정렬한다.
static func from_room(room: Dictionary) -> Array[String]:
	var found: Array[String] = []
	for value: Variant in Protocol.as_array(room.get("facilities")):
		var id := Protocol.as_string(value)
		if is_known(id) and not found.has(id):
			found.append(id)
	found.sort_custom(func(a: String, b: String) -> bool:
		return _rank(a) < _rank(b))
	return found


static func glyph_of(facility: String) -> String:
	return Protocol.as_string(Protocol.as_dict(TYPES.get(facility)).get("glyph"))


static func color_of(facility: String) -> Color:
	return Color.html(Protocol.as_string(
		Protocol.as_dict(TYPES.get(facility)).get("color"), "e0e0e0"))


static func name_key(facility: String) -> String:
	return NAME_KEY_PREFIX + facility


static func _rank(facility: String) -> int:
	return TYPES.keys().find(facility)
