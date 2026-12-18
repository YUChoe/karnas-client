class_name WallSets
extends RefCounted

## `walls.style` → 벽 조각 세트, 그리고 방 둘레에 놓일 조각 목록(그림 없이 계산한다).
##
## 조각은 칸 한 변을 따라 서는 판이다. `walls.style` 값이 세트에 없으면 `RoomPainter` 가
## 지금의 코드 벽을 그린다. 조각 {cell, edge, ref, dir}. edge 는 칸의 어느 변인가
## (`n` 북동, `w` 북서, `s` 남서, `e` 남동 변)이고 `dir` 은 쓸 Kenney 방향이다.
##
## 세트 필드(참조는 `KenneyArt` 와 같은 `팩/파일`):
## - back: 북·서 벽 칸에 줄 번호 순환으로 놓는 조각
## - corner: 모서리 (0, 8) 에 두 벽 조각 위로 겹쳐 놓는 기둥 조각
## - corner_code: 참이면 모서리 칸의 두 벽을 조각 대신 코드 벽으로 그린다
## - door: 출구 칸 조각. gate: 마구간처럼 `GATE_FLOORS` 바닥에서 door 대신 쓴다. 둘 다
##   없으면 출구 칸을 비운다
## - front: 남·동 앞벽 칸에 순환으로 놓는 조각. 없으면 앞벽은 코드로 그린다

## 벽 줄에서 조각이 향하는 방향(앞면이 보는 쪽). 북 줄은 S, 서 줄은 E 가 칸 안쪽을 본다
const DIR_NORTH_LINE := "s"
const DIR_WEST_LINE := "e"
## 앞벽(남·동 줄) 조각 방향. 남서 변·남동 변에 서는 쪽이다(캡처로 확인)
const DIR_SOUTH_LINE := "n"
const DIR_EAST_LINE := "w"
## 모서리 조각 방향
const DIR_CORNER := "s"
## 북 벽 줄과 서 벽 줄이 만나는 칸
const CORNER := Vector2i(0, 8)
## 문 대신 대문을 쓰는 바닥 값
const GATE_FLOORS: Array[String] = ["stable", "dirt", "gate"]

const SETS := {
	"wood": {
		"back": ["farm/woodWall"],
		"corner": "farm/woodWallCorner",
		"door": "farm/woodWallDoorway",
		"gate": "farm/woodWallGateway",
		"front": ["farm/fenceLow"],
	},
	"wood_old": {
		"back": ["farm/woodWall", "farm/woodWallHole", "farm/woodWall", "farm/woodWallEmpty"],
		"corner": "farm/woodWallCorner",
		"door": "farm/woodWallDoorway",
		"gate": "farm/woodWallGateway",
		"front": ["farm/fenceLow", "farm/fenceLowBroken"],
	},
	"fence": {
		"back": ["farm/fenceLow"],
		"front": ["farm/fenceLow"],
	},
	# 돌 벽(Dungeon 팩 사암). walls.style "stone" 은 서버 데이터 그대로 이 세트를 쓴다
	"stone": {
		"back": ["dungeon/stoneWall"],
		"corner": "dungeon/stoneWallCorner",
		"door": "dungeon/stoneWallArchway",
		"gate": "dungeon/stoneWallGate",
		"front": ["dungeon/stoneWallHalf"],
	},
	# 무너진 돌 벽(폐허용). 온전한 조각과 부서진 조각을 섞는다
	"stone_ruin": {
		"back": ["dungeon/stoneWallAged", "dungeon/stoneWallBroken", "dungeon/stoneWall",
			"dungeon/stoneWallHole", "dungeon/stoneWallAgedRight", "dungeon/stoneWallBrokenRight"],
		"corner": "dungeon/stoneWallCorner",
		"door": "dungeon/stoneWallArchway",
		"gate": "dungeon/stoneWallGate",
		"front": ["dungeon/stoneWallTop", "dungeon/stoneWallHalf", "dungeon/stoneWallBrokenLeft"],
	},
	# 동굴 벽(코볼드 굴). 동굴 벽 세트가 없어 무너진 돌 벽 조각을 임시로 쓴다(C1). C5 에서 바꾼다
	"cave": {
		"back": ["dungeon/stoneWallAged", "dungeon/stoneWallBroken", "dungeon/stoneWallAgedRight",
			"dungeon/stoneWallBrokenRight"],
		"corner": "dungeon/stoneWallCorner",
		"door": "dungeon/stoneWallArchway",
		"front": ["dungeon/stoneWallBrokenLeft", "dungeon/stoneWallTop"],
	},
	"sandstone_books": {
		"back": ["library/wallBooks"],
		"door": "library/wallDoorway",
		# 책장은 모서리에 두지 않는다(owner). 책장 벽의 뒷면(_N·_W)은 칸의 남서·남동 변에 서서
		# 북·서 변을 채우지 못한다. 모서리 칸은 돌 벽 세트의 모서리 조각을 쓴다
		"corner": "dungeon/stoneWallCorner",
	},
}


static func has_set(style: String) -> bool:
	return SETS.has(style)


## 모서리 칸 (0, 8) 의 양쪽 벽을 코드 벽으로 그리는 세트인가. 출구가 있는 칸은 제외한다.
static func code_corner(layout: RoomLayout) -> bool:
	var def := Protocol.as_dict(SETS.get(layout.wall_style))
	return Protocol.as_bool(def.get("corner_code")) and layout.exit_at(CORNER).is_empty()


## 세트의 조각 참조 전부. 그림 만들기 도구와 테스트가 쓴다.
static func refs_of(style: String) -> Array[String]:
	var refs: Array[String] = []
	var def := Protocol.as_dict(SETS.get(style))
	for field: String in ["back", "front"]:
		for ref: Variant in Protocol.as_array(def.get(field)):
			refs.append(Protocol.as_string(ref))
	for field: String in ["corner", "door", "gate"]:
		if def.has(field):
			refs.append(Protocol.as_string(def.get(field)))
	return refs


## 북·서 벽 조각. 세트가 없으면 null. 깊이 순으로 정렬하지 않는다.
static func back_pieces(layout: RoomLayout) -> Variant:
	if not SETS.has(layout.wall_style):
		return null
	var def := Protocol.as_dict(SETS.get(layout.wall_style))
	var back := Protocol.as_array(def.get("back"))
	var pieces: Array[Dictionary] = []
	var top := IsoGrid.SIZE - 1
	var overrides := _line_overrides(layout)
	for i: int in range(IsoGrid.SIZE):
		var west := Vector2i(0, i)
		var north := Vector2i(i, top)
		var skip := code_corner(layout)
		if not (skip and west == CORNER):
			pieces.append(_line_piece(layout, def, back, west, "w", DIR_WEST_LINE, i, overrides))
		if not (skip and north == CORNER):
			pieces.append(_line_piece(layout, def, back, north, "n", DIR_NORTH_LINE, i + 3,
				overrides))
	# 모서리 조각은 기둥이다. 두 벽 조각 위에 겹쳐 그린다
	var corner := Vector2i(0, top)
	if _has_corner(def, layout, corner):
		pieces.append(_piece(corner, "n", Protocol.as_string(def.get("corner")), DIR_CORNER))
	return pieces.filter(func(p: Dictionary) -> bool: return not p.is_empty())


## 남·동 앞벽 조각. 세트가 없거나 앞벽 조각이 없으면 null(코드로 그린다).
static func front_pieces(layout: RoomLayout) -> Variant:
	var def := Protocol.as_dict(SETS.get(layout.wall_style))
	var front := Protocol.as_array(def.get("front"))
	if front.is_empty() or not layout.has_front_walls():
		return null
	var pieces: Array[Dictionary] = []
	for i: int in range(IsoGrid.SIZE):
		var south := Vector2i(i, 0)
		var east := Vector2i(IsoGrid.SIZE - 1, i)
		if layout.exit_at(south).is_empty():
			pieces.append(_piece(south, "s", Protocol.as_string(front[i % front.size()]),
				DIR_SOUTH_LINE))
		if layout.exit_at(east).is_empty():
			pieces.append(_piece(east, "e", Protocol.as_string(front[(i + 1) % front.size()]),
				DIR_EAST_LINE))
	return pieces


## 벽 층 사물({cell, ref, dir}) 중 벽 줄 조각을 대신하지 못하는 것. 세트가 없으면 전부.
static func extra_wall_props(layout: RoomLayout, set_drawn: bool) -> Array[Dictionary]:
	var extras: Array[Dictionary] = []
	for prop: Dictionary in wall_props(layout):
		if not set_drawn or Protocol.as_string(prop.get("line")).is_empty():
			extras.append(prop)
	return extras


## 벽 층 사물. line 은 대신할 줄(`n` 북, `w` 서)이고 맞는 줄이 없으면 빈 문자열.
static func wall_props(layout: RoomLayout) -> Array[Dictionary]:
	var props: Array[Dictionary] = []
	var top := IsoGrid.SIZE - 1
	for prop: Dictionary in layout.props:
		var entry := KenneyArt.prop_entry(Protocol.as_string(prop.get("sprite")))
		if Protocol.as_string(entry.get("layer")) != KenneyArt.LAYER_WALL:
			continue
		var cell: Vector2i = prop.get("cell")
		var dir := Protocol.as_string(entry.get("dir"))
		var line := ""
		if dir == DIR_NORTH_LINE and cell.y == top:
			line = "n"
		elif dir == DIR_WEST_LINE and cell.x == 0:
			line = "w"
		props.append({"cell": cell, "ref": entry.get("ref"), "dir": dir, "line": line})
	return props


static func _has_corner(def: Dictionary, layout: RoomLayout, cell: Vector2i) -> bool:
	return def.has("corner") and layout.exit_at(cell).is_empty()


static func _piece(cell: Vector2i, edge: String, ref: String, dir: String) -> Dictionary:
	return {"cell": cell, "edge": edge, "ref": ref, "dir": dir}


## 한 줄의 조각. 출구 칸은 문(없으면 비움), 벽 층 사물이 있으면 그것으로 바꾼다.
static func _line_piece(
	layout: RoomLayout, def: Dictionary, back: Array, cell: Vector2i, edge: String,
	dir: String, index: int, overrides: Dictionary
) -> Dictionary:
	if not layout.exit_at(cell).is_empty():
		var door := _door_ref(def, layout)
		return _piece(cell, edge, door, dir) if not door.is_empty() else {}
	var key := "%s:%d:%d" % [edge, cell.x, cell.y]
	if overrides.has(key):
		return _piece(cell, edge, Protocol.as_string(overrides[key]), dir)
	if back.is_empty():
		return {}
	return _piece(cell, edge, Protocol.as_string(back[index % back.size()]), dir)


static func _door_ref(def: Dictionary, layout: RoomLayout) -> String:
	if GATE_FLOORS.has(layout.floor_key) and def.has("gate"):
		return Protocol.as_string(def.get("gate"))
	return Protocol.as_string(def.get("door"))


static func _line_overrides(layout: RoomLayout) -> Dictionary:
	var result: Dictionary = {}
	for prop: Dictionary in wall_props(layout):
		var line := Protocol.as_string(prop.get("line"))
		if not line.is_empty():
			var cell: Vector2i = prop.get("cell")
			result["%s:%d:%d" % [line, cell.x, cell.y]] = prop.get("ref")
	return result
