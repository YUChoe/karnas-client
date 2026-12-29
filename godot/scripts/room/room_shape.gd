class_name RoomShape
extends RefCounted

## 막힌 칸 덩어리로 방을 좁혀 그리는 규칙(item 175). 서버 데이터는 `blocked` 그대로다.
##
## - 덩어리: 4방향으로 이어진 막힌 칸이 `MIN_MASS` 칸 이상인 묶음. 외따로 막힌 칸(닫힌 출구,
##   잠긴 문 등)은 덩어리가 아니고 지금처럼 어두운 바닥으로 그린다.
## - 덮인 칸(`footprint`): 여러 칸을 덮는 장식물(`PropScales.tiles_of` 의 광장 분수대, `KenneyArt` 의 `covers` 를 적은 굴 웅덩이) 밑의 막힌 칸은
##   덩어리에 넣지 않고 어둡게 하지도 않는다. 그 장식물이 막힌 까닭을 보여 준다.
## - 채움(`fill`): 벽이 있는 방(`walls.style` 이 none 이 아님)은 `wall` 이다. 덩어리에 바닥을
##   그리지 않고 방 칸과의 경계에 벽 조각을 세운다. 벽이 없는 야외 방은 바닥 값으로 정한다
##   (`OUTDOOR_FILLS`). 표에 없는 바닥(다리 `road`, 마을 `town` 등)은 빈 값이고 덩어리도
##   어두운 바닥이다.
## - 문 칸: `wall` 방에서 양옆(출구 방향에 수직인 두 이웃)이 격자 밖이거나 덩어리인 출구 칸.
##   방 칸이 아니고 안쪽 이웃 칸의 변에 문을 세운다. 북·서 문 칸은 바닥도 그리지 않고, 남·동
##   문 칸은 낮은 앞벽 틈 너머의 문턱으로 바닥만 그린다.

const FILL_NONE := ""
const FILL_WALL := "wall"
const FILL_BUSH := "bush"
const FILL_FENCE := "fence"
## 벽이 없는 방의 바닥 값 → 채움
const OUTDOOR_FILLS := {
	"forest": FILL_BUSH, "wilderness": FILL_BUSH, "hedge": FILL_BUSH, "grassland": FILL_BUSH,
	"trail": FILL_BUSH,
	"pasture": FILL_FENCE, "field": FILL_FENCE, "farmland": FILL_FENCE,
}
const MIN_MASS := 2
const NEIGHBOURS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
## 변 → 이웃 칸 방향과 그 방향의 출구 이름. w·n 은 뒤쪽(높은) 벽, s·e 는 앞쪽 벽이다
const EDGES := {
	"w": {"step": Vector2i(-1, 0), "direction": "west"},
	"n": {"step": Vector2i(0, 1), "direction": "north"},
	"s": {"step": Vector2i(0, -1), "direction": "south"},
	"e": {"step": Vector2i(1, 0), "direction": "east"},
}
const BACK_EDGES: Array[String] = ["w", "n"]
const FRONT_EDGES: Array[String] = ["s", "e"]


## 레이아웃의 `footprint`·`fill`·`solid`·`doors` 를 채운다. `RoomLayout.parse` 가 부른다.
static func classify(layout: RoomLayout) -> void:
	layout.footprint = footprint_of(layout.props)
	layout.fill = fill_of(layout)
	var bare := layout.blocked.duplicate()
	for cell: Vector2i in layout.footprint:
		bare.erase(cell)
	layout.solid = {} if layout.fill == FILL_NONE else mass_of(bare)
	layout.doors = {}
	if layout.fill != FILL_WALL or layout.solid.is_empty():
		return
	for direction: String in layout.exits:
		var cell: Vector2i = layout.exits[direction]
		var side := Vector2i(1, 0) if direction == "north" or direction == "south" else Vector2i(0, 1)
		if _outside(layout, cell + side) and _outside(layout, cell - side):
			layout.doors[cell] = direction


## 여러 칸을 덮는 장식물 밑의 칸 → true. 한 칸짜리는 넣지 않는다.
static func footprint_of(props: Array[Dictionary]) -> Dictionary:
	var result: Dictionary = {}
	for prop: Dictionary in props:
		var sprite := Protocol.as_string(prop.get("sprite"))
		if PropScales.tiles_of(sprite) > 1:
			result.merge(PropScales.footprint_of(sprite, prop.get("cell")))
		result.merge(KenneyArt.covered_cells(sprite, prop.get("cell")))
	return result


static func fill_of(layout: RoomLayout) -> String:
	if layout.has_walls():
		return FILL_WALL
	return Protocol.as_string(OUTDOOR_FILLS.get(layout.floor_key), FILL_NONE)


## 막힌 칸 중 `MIN_MASS` 칸 이상 이어진 묶음에 든 칸 → true.
static func mass_of(blocked: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	var seen: Dictionary = {}
	for start: Variant in blocked:
		if seen.has(start):
			continue
		var group: Array[Vector2i] = [start]
		seen[start] = true
		var i := 0
		while i < group.size():
			for step: Vector2i in NEIGHBOURS:
				var next: Vector2i = group[i] + step
				if blocked.has(next) and not seen.has(next):
					seen[next] = true
					group.append(next)
			i += 1
		if group.size() >= MIN_MASS:
			for cell: Vector2i in group:
				result[cell] = true
	return result


## 방 칸과 방 칸이 아닌 칸 사이의 변. edges 는 `BACK_EDGES` 또는 `FRONT_EDGES` 다.
## {cell, edge, inner, door, index}. inner 는 이웃이 격자 안(덩어리·문 칸)인 변이다.
## door: 격자 둘레 변이면 그 칸이 출구 칸, 안쪽 변이면 이웃이 그 방향의 문 칸이다.
## index 는 조각 순환 번호로, 9x9 방에서는 지금 둘레 벽과 같은 값이다.
static func edges(layout: RoomLayout, kinds: Array[String]) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var top := IsoGrid.SIZE - 1
	for cy: int in range(IsoGrid.SIZE):
		for cx: int in range(IsoGrid.SIZE):
			var cell := Vector2i(cx, cy)
			if not layout.is_room_cell(cell):
				continue
			for edge: String in kinds:
				var info: Dictionary = EDGES[edge]
				var next: Vector2i = cell + info.get("step")
				if layout.is_room_cell(next):
					continue
				var inner := IsoGrid.in_bounds(next)
				var door := not layout.exit_at(cell).is_empty()
				if inner:
					door = layout.doors.get(next, "") == info.get("direction")
				var index: int = {"w": cy + cx, "n": cx + 3 + top - cy, "s": cx + cy,
					"e": cy + 1 + top - cx}[edge]
				result.append({"cell": cell, "edge": edge, "inner": inner, "door": door,
					"index": index})
	return result


static func _outside(layout: RoomLayout, cell: Vector2i) -> bool:
	return not IsoGrid.in_bounds(cell) or layout.solid.has(cell)
