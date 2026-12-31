class_name RoomLayout
extends RefCounted

## `room_info.room.layout` 을 읽은 결과(서버 `docs/protocol` "방 안 칸").
##
## 서버가 검증한 문서이므로 다시 검증하지 않는다. 형식이 틀린 칸은 버리고, 모르는
## 버전이나 크기면 `parse` 가 null 을 돌려준다. 그때 화면은 아이소를 그리지 않고
## 지금의 목록형 구성만 쓴다.

const VERSION := 1
const DIRECTIONS: Array[String] = ["north", "east", "south", "west"]
const WALLS_NONE := "none"

## 바닥 타일 키. 기본 레이아웃은 `room_type` 과 같다
var floor_key := Terrain.UNKNOWN
## 벽 타일 키. `none` 이면 벽이 없다(야외)
var wall_style := WALLS_NONE
## 앞쪽(남·동) 벽 높이. `low`, `full`, `none`
var front := WALLS_NONE
## 방향 → 출구 칸
var exits: Dictionary = {}
## 통과할 수 없는 칸 → true
var blocked: Dictionary = {}
## `enter` 통로 칸. 없으면 null
var passage: Variant = null
var entry := Vector2i(4, 4)
## 장식물. {id, sprite, cell: Vector2i, blocks}
var props: Array[Dictionary] = []
## 칸별 바닥. 칸 → 재질(`GroundTiles`). 없으면 모든 칸이 `floor_key` 다
var ground: Dictionary = {}
## 막힌 칸을 그리는 방식(`RoomShape.FILL_*`). 빈 값이면 어두운 바닥이다
var fill := RoomShape.FILL_NONE
## 벽·덤불·울타리로 그릴 막힌 칸 덩어리 → true(`RoomShape`)
var solid: Dictionary = {}
## 여러 칸을 덮는 장식물(`PropScales.tiles_of`) 밑의 칸 → true. 막힌 칸이어도 보통 바닥으로 그린다(`RoomShape`)
var footprint: Dictionary = {}
## 문 칸 → 출구 방향. 양옆이 덩어리인 출구 칸이다(`RoomShape`)
var doors: Dictionary = {}
## 칸 → 그 칸에 선 NPC 가 볼 줄. `NpcFacing` 이 처음 물을 때 채운다
var stand_rows: Dictionary = {}


static func parse(value: Variant) -> RoomLayout:
	var doc := Protocol.as_dict(value)
	if Protocol.as_int(doc.get("version"), -1) != VERSION:
		return null
	var size := Protocol.as_array(doc.get("size"))
	if size.size() != 2 or Protocol.as_int(size[0]) != IsoGrid.SIZE \
			or Protocol.as_int(size[1]) != IsoGrid.SIZE:
		return null

	var layout := RoomLayout.new()
	layout.floor_key = Protocol.as_string(doc.get("floor"), Terrain.UNKNOWN)
	var walls := Protocol.as_dict(doc.get("walls"))
	layout.wall_style = Protocol.as_string(walls.get("style"), WALLS_NONE)
	layout.front = Protocol.as_string(walls.get("front"), WALLS_NONE)

	var exits := Protocol.as_dict(doc.get("exits"))
	for direction: String in DIRECTIONS:
		var cell: Variant = IsoGrid.parse_cell(exits.get(direction))
		if cell != null:
			layout.exits[direction] = cell

	for value_cell: Variant in Protocol.as_array(doc.get("blocked")):
		var cell: Variant = IsoGrid.parse_cell(value_cell)
		if cell != null:
			layout.blocked[cell] = true

	layout.passage = IsoGrid.parse_cell(doc.get("passage"))
	var entry: Variant = IsoGrid.parse_cell(doc.get("entry"))
	if entry != null:
		layout.entry = entry

	for value_prop: Variant in Protocol.as_array(doc.get("props")):
		var prop := Protocol.as_dict(value_prop)
		var cell: Variant = IsoGrid.parse_cell(prop.get("cell"))
		if cell == null:
			continue
		layout.props.append({
			"id": Protocol.as_string(prop.get("id")),
			"sprite": Protocol.as_string(prop.get("sprite")),
			"cell": cell,
			"blocks": Protocol.as_bool(prop.get("blocks")),
		})
	layout.ground = GroundTiles.parse(doc.get("ground"))
	RoomShape.classify(layout)
	return layout


## 칸에 있는 출구 방향. 출구가 아니면 빈 문자열.
func exit_at(cell: Vector2i) -> String:
	for direction: String in DIRECTIONS:
		if exits.has(direction) and exits[direction] == cell:
			return direction
	return ""


func is_passage(cell: Vector2i) -> bool:
	return passage != null and passage == cell


## 레이아웃 칸이나 막는 장식물 때문에 설 수 없는 칸인가.
func is_blocked(cell: Vector2i) -> bool:
	if blocked.has(cell):
		return true
	for prop: Dictionary in props:
		if Protocol.as_bool(prop.get("blocks")) and prop.get("cell") == cell:
			return true
	return false


func has_walls() -> bool:
	return not wall_style.is_empty() and wall_style != WALLS_NONE


func has_front_walls() -> bool:
	return has_walls() and not front.is_empty() and front != WALLS_NONE


## 방 안 칸인가. 격자 밖, 덩어리 칸, 문 칸이 아니다. 벽·울타리는 방 칸의 경계에 선다.
func is_room_cell(cell: Vector2i) -> bool:
	return IsoGrid.in_bounds(cell) and not solid.has(cell) and not doors.has(cell)


## 바닥을 그리지 않는 칸. 벽 방의 덩어리 칸과 북·서 문 칸이다(`RoomShape`).
func is_hidden(cell: Vector2i) -> bool:
	if fill != RoomShape.FILL_WALL:
		return false
	var door: String = doors.get(cell, "")
	return solid.has(cell) or door == "north" or door == "west"
