class_name NearbyMap
extends RefCounted

## `room_info` 의 현재 방과 `nearby_rooms` 를 지도 칸으로 바꾼다.
##
## 두 형식을 모두 받는다.
##
## - 지금 형식: 칸마다 `{x, y, room_type}` 만 있고 서버가 유클리드 거리 2 이내(원형
##   13칸)만 보낸다. 원 밖 칸은 "안 받음" 이라 방이 있는지 모른다.
## - 새 형식: 서버가 `nearby_radius`(정사각 반경) 안의 방을 모두 보내고 칸마다
##   `exits`, `blocked_exits`, `has_passage`, `facilities` 를 싣는다. 창 안에서
##   목록에 없는 좌표는 방이 없는 칸이다. `nearby_radius` 가 숫자이면 새 형식이다.
##   그 필드가 빠져도 칸에 `exits` 키가 있으면 새 형식으로 본다(현재 방은 늘 목록에
##   있으므로 새 형식이면 적어도 한 칸이 이 키를 갖는다).
##
## 판정 결과는 칸마다 세 가지다. 방이 있다(ROOM), 받은 범위 안인데 방이 없다
## (EMPTY), 받은 범위 밖이라 모른다(UNSEEN). 지금까지 `·` 하나로 그리던 뒤의 둘을
## 나눈다(결함 D1).
##
## 칸 딕셔너리 형태는 프로토콜 필드 이름을 그대로 쓴다. 지도 기억(MapMemory)도
## 같은 형태로 저장한다.
##   {"terrain": String, "blocked_exits": Array, "exits": Array(새 형식만),
##    "has_passage": bool, "facilities": Array[String]}

enum CellState { ROOM, EMPTY, UNSEEN }

## 미니맵이 그리는 격자 반경. 늘 (2r+1)² 격자를 현재 위치 중심으로 그린다.
## 아이소 spec design 9.4 의 5x5 와 같다. 서버 반경이 더 커져도 미니맵은 5x5 다
const RADIUS := 2
const DIRECTIONS: Array[String] = ["north", "south", "east", "west"]
## 방향 → 좌표 변화. 북쪽이 y 증가다
const STEP := {
	"north": Vector2i(0, 1),
	"south": Vector2i(0, -1),
	"east": Vector2i(1, 0),
	"west": Vector2i(-1, 0),
}

## Vector2i → 칸 딕셔너리
var cells: Dictionary = {}
## 현재 위치. `has_position` 이 거짓이면 의미가 없다
var center := Vector2i.ZERO
## 현재 방에 좌표가 있는가. 없으면 지도에 위치를 그리지 않는다(결함 D4)
var has_position := false
## 정사각 형식(새 형식)인가
var square := false
## 서버가 보낸 범위의 반경. 지금 형식은 원형 2 다
var radius := RADIUS


## nearby_radius: `room_info.nearby_radius`. 지금 형식이면 없다(null).
static func parse(
	nearby_rooms: Array, room: Dictionary, nearby_radius: Variant = null
) -> NearbyMap:
	var result := NearbyMap.new()
	result.has_position = _is_number(room.get("x")) and _is_number(room.get("y"))
	if result.has_position:
		result.center = Vector2i(
			Protocol.as_int(room.get("x")), Protocol.as_int(room.get("y")))
	if _is_number(nearby_radius):
		result.square = true
		result.radius = maxi(0, Protocol.as_int(nearby_radius))

	for value: Variant in nearby_rooms:
		var entry: Dictionary = Protocol.as_dict(value)
		# 좌표가 없는 칸은 그릴 수 없다. 0 으로 떨어뜨리면 (0,0) 에 잘못 그린다
		if not _is_number(entry.get("x")) or not _is_number(entry.get("y")):
			continue
		if entry.has("exits"):
			result.square = true
		var at := Vector2i(
			Protocol.as_int(entry.get("x")), Protocol.as_int(entry.get("y")))
		result.cells[at] = cell_from(entry)

	# 현재 방은 출구·막힌 길·통로를 늘 싣는다. 지금 형식에서도 가운데 칸만은
	# 막힌 길을 그릴 수 있다
	if result.has_position and not room.is_empty():
		var current := cell_from(room)
		current["exits"] = _strings(room.get("exits"))
		# 시설은 현재 방 페이로드에 없을 수 있다. 목록의 같은 칸 값을 쓴다
		var known: Dictionary = Protocol.as_dict(result.cells.get(result.center))
		var own: Array = Protocol.as_array(current.get("facilities"))
		if own.is_empty() and known.has("facilities"):
			current["facilities"] = known["facilities"]
		result.cells[result.center] = current

	return result


## 방 페이로드 하나를 칸 딕셔너리로 바꾼다. `exits` 는 실려 있을 때만 담는다.
static func cell_from(entry: Dictionary) -> Dictionary:
	var cell := {
		"terrain": Terrain.normalize(entry.get("room_type")),
		"blocked_exits": _strings(entry.get("blocked_exits")),
		"has_passage": Protocol.as_bool(entry.get("has_passage")),
		"facilities": Facility.from_room(entry),
	}
	if entry.has("exits"):
		cell["exits"] = _strings(entry.get("exits"))
	return cell


## 칸 하나의 판정.
func state_at(at: Vector2i) -> CellState:
	if cells.has(at):
		return CellState.ROOM
	if has_position and is_received(at):
		return CellState.EMPTY
	return CellState.UNSEEN


## 서버가 보낸 범위 안인가. 그 안에서 빠진 칸은 방이 없는 칸이다.
func is_received(at: Vector2i) -> bool:
	var d := at - center
	if square:
		return maxi(absi(d.x), absi(d.y)) <= radius
	return d.x * d.x + d.y * d.y <= radius * radius


## 받은 범위 안에서 방이 없다고 확인된 칸. 지도 기억에서 지울 때 쓴다.
func empty_cells() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if not has_position:
		return result
	for dy: int in range(-radius, radius + 1):
		for dx: int in range(-radius, radius + 1):
			var at := center + Vector2i(dx, dy)
			if state_at(at) == CellState.EMPTY:
				result.append(at)
	return result


static func _strings(value: Variant) -> Array[String]:
	var result: Array[String] = []
	for item: Variant in Protocol.as_array(value):
		var text := Protocol.as_string(item)
		if DIRECTIONS.has(text) and not result.has(text):
			result.append(text)
	return result


static func _is_number(value: Variant) -> bool:
	return value is int or value is float
