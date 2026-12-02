class_name MapMemory
extends RefCounted

## 지나온 방과 둘러본 방의 기억.
##
## 저장 위치를 모른다. 직렬화(`to_dict`, `from_dict`)만 하고 파일 입출력은
## MapMemoryStore 가 한다. 나중에 서버 저장으로 옮길 때 이 형식을 그대로 보내면
## 된다(owner 결정 2026-12-01: 지금은 기기별 로컬 파일, 계정별).
##
## 직렬화 형식(version 1). 칸 필드 이름은 프로토콜 `nearby_rooms` 와 같다.
##   {"version": 1,
##    "rooms": [{"x": 0, "y": 0, "room_type": "forest", "visited": true,
##               "blocked_exits": [], "has_passage": false, "facilities": [],
##               "exits": [...] (서버가 실어 보낸 경우만)}]}

const FORMAT_VERSION := 1

## Vector2i → 칸 딕셔너리(NearbyMap 형태) + "visited": bool
var _cells: Dictionary = {}


func size() -> int:
	return _cells.size()


func has(at: Vector2i) -> bool:
	return _cells.has(at)


func get_cell(at: Vector2i) -> Dictionary:
	return Protocol.as_dict(_cells.get(at))


## 그리기용. 바깥에서 고치지 않는다.
func cells() -> Dictionary:
	return _cells


func is_visited(at: Vector2i) -> bool:
	return Protocol.as_bool(get_cell(at).get("visited"))


## 받은 주변 지도를 기억에 합친다. 무엇이든 바뀌었으면 참을 돌려준다.
##
## 현재 칸은 방문으로 표시한다. 받은 범위 안에서 방이 없다고 확인된 칸은 지운다.
## 세계가 바뀌어 방이 사라진 경우다.
func merge(nearby: NearbyMap) -> bool:
	if not nearby.has_position:
		return false

	var changed := false
	for at: Variant in nearby.cells:
		var key: Vector2i = at
		var cell: Dictionary = Protocol.as_dict(nearby.cells[at]).duplicate(true)
		var old := get_cell(key)
		# 지금 형식은 주변 칸의 출구를 싣지 않는다. 예전에 받은 값을 지우지 않는다
		if not cell.has("exits") and old.has("exits"):
			cell["exits"] = old["exits"]
		cell["visited"] = key == nearby.center or Protocol.as_bool(old.get("visited"))
		if cell != old:
			_cells[key] = cell
			changed = true

	for at: Vector2i in nearby.empty_cells():
		if _cells.erase(at):
			changed = true

	return changed


## 기억한 칸 전체의 좌표 경계. 비어 있으면 크기 0 이다.
func bounds() -> Rect2i:
	var rect := Rect2i()
	var first := true
	for at: Variant in _cells:
		var key: Vector2i = at
		if first:
			rect = Rect2i(key, Vector2i.ONE)
			first = false
		else:
			rect = rect.expand(key).expand(key + Vector2i.ONE)
	return rect


func to_dict() -> Dictionary:
	var rooms: Array = []
	for at: Variant in _cells:
		var key: Vector2i = at
		var cell := get_cell(key)
		var entry := {
			"x": key.x,
			"y": key.y,
			"room_type": cell.get("terrain", Terrain.UNKNOWN),
			"visited": Protocol.as_bool(cell.get("visited")),
			"blocked_exits": Protocol.as_array(cell.get("blocked_exits")),
			"has_passage": Protocol.as_bool(cell.get("has_passage")),
			"facilities": Protocol.as_array(cell.get("facilities")),
		}
		if cell.has("exits"):
			entry["exits"] = cell["exits"]
		rooms.append(entry)
	return {"version": FORMAT_VERSION, "rooms": rooms}


## 형식이 맞지 않는 항목은 건너뛴다. 모르는 버전이면 빈 기억이다.
static func from_dict(data: Dictionary) -> MapMemory:
	var memory := MapMemory.new()
	if Protocol.as_int(data.get("version"), -1) != FORMAT_VERSION:
		return memory

	for value: Variant in Protocol.as_array(data.get("rooms")):
		var entry: Dictionary = Protocol.as_dict(value)
		var x: Variant = entry.get("x")
		var y: Variant = entry.get("y")
		if not (x is int or x is float) or not (y is int or y is float):
			continue
		var cell := NearbyMap.cell_from(entry)
		cell["visited"] = Protocol.as_bool(entry.get("visited"))
		memory._cells[Vector2i(Protocol.as_int(x), Protocol.as_int(y))] = cell
	return memory
