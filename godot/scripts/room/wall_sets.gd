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
## - rock: 참이면 조각을 `RockWalls` 가 고른다(동굴). 다른 필드는 쓰지 않는다
## - inner_only: `rock` 세트에서 참이면 뒤쪽 벽을 막힌 칸 덩어리와의 경계에만 세우고 방 둘레는 비운다
## - low: 참이면 뒤쪽 조각을 `WALL_SCALE` 로 높이지 않는다(울타리)
##
## 뒤쪽 벽(북·서 변, 모서리 기둥, 문)은 캐릭터 키의 약 1.5배가 되게 `WALL_SCALE` 로 높인다(item 175,
## owner 결정). 앞벽(남·동 변)은 엔티티를 가리지 않게 지금 높이 그대로 둔다.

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
## 뒤쪽 벽 조각의 높이 배율. Kenney 벽 조각은 캐릭터 키(60px)의 약 1.03배라 1.5배가 되게 한다
const WALL_SCALE := 1.45
## 문 대신 대문을 쓰는 바닥 값
const GATE_FLOORS: Array[String] = ["stable", "dirt", "gate"]
## 울타리 방(`RoomShape.FILL_FENCE`)의 경계 조각과 덤불 방의 덩어리 칸 그림(item 175)
const FENCE := "farm/fenceLow"
const BUSHES: Array[String] = ["trees/bush", "stylized/shrub", "trees/bush"]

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
		"low": true,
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
	# 동굴의 바위 벽. 조각을 순환하지 않고 `RockWalls` 가 꼭짓점의 단면을 맞춰 고른다
	"cave": {"rock": true},
	# 바위 절벽이 한쪽에만 있는 바깥 방
	"crag": {"rock": true, "inner_only": true},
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
	return Protocol.as_bool(def.get("corner_code")) and layout.exit_at(CORNER).is_empty() 		and layout.is_room_cell(CORNER)


## 세트의 조각 참조 전부. 그림 만들기 도구와 테스트가 쓴다.
static func refs_of(style: String) -> Array[String]:
	var refs: Array[String] = []
	var def := Protocol.as_dict(SETS.get(style))
	if def.has("rock"):
		return RockWalls.refs() + RockWalls.ledge_refs()
	for field: String in ["back", "front"]:
		for ref: Variant in Protocol.as_array(def.get(field)):
			refs.append(Protocol.as_string(ref))
	for field: String in ["corner", "door", "gate"]:
		if def.has(field):
			refs.append(Protocol.as_string(def.get(field)))
	return refs


## 북·서 벽 조각. 세트가 없으면 null. 깊이 순으로 정렬하지 않는다.
## 막힌 칸 덩어리(`RoomShape`)와의 경계 조각은 `inner` 가 참이고 깊이 정렬 안에서 그린다.
static func back_pieces(layout: RoomLayout) -> Variant:
	if not SETS.has(layout.wall_style):
		return null
	var def := Protocol.as_dict(SETS.get(layout.wall_style))
	if def.has("rock"):
		return RockWalls.back_pieces(layout)
	var back := Protocol.as_array(def.get("back"))
	var pieces: Array[Dictionary] = []
	var overrides := _line_overrides(layout)
	var wide := _wide_edges(layout)
	var skip := code_corner(layout)
	var raise := 1.0 if Protocol.as_bool(def.get("low")) else WALL_SCALE
	for edge: Dictionary in RoomShape.edges(layout, RoomShape.BACK_EDGES):
		if skip and edge.get("cell") == CORNER and not edge.get("inner"):
			continue
		var wide_key := "%s:%s" % [edge.get("edge"), edge.get("cell")]
		if wide.has(wide_key):
			# 여러 칸을 대신하는 그림은 다 자란 높이라 늘리지 않는다. 나머지 칸은 비운다
			var gate := Protocol.as_dict(wide[wide_key])
			if not gate.is_empty():
				pieces.append(gate)
			continue
		var piece := _line_piece(layout, def, back, edge, overrides)
		if not piece.is_empty():
			piece["raise"] = raise
			pieces.append(piece)
	# 모서리 조각은 기둥이다. 두 벽 조각 위에 겹쳐 그린다
	if _has_corner(def, layout, CORNER):
		pieces.append(_piece(CORNER, "n", Protocol.as_string(def.get("corner")), DIR_CORNER)
			.merged({"raise": raise, "corner": true}))
	return pieces


## 남·동 앞벽 조각. 세트가 없거나 앞벽 조각이 없으면 null(코드로 그린다).
static func front_pieces(layout: RoomLayout) -> Variant:
	var def := Protocol.as_dict(SETS.get(layout.wall_style))
	if def.has("rock") and layout.has_front_walls():
		return RockWalls.front_pieces(layout)
	var front := Protocol.as_array(def.get("front"))
	if front.is_empty() or not layout.has_front_walls():
		return null
	var pieces: Array[Dictionary] = []
	for edge: Dictionary in RoomShape.edges(layout, RoomShape.FRONT_EDGES):
		if edge.get("door"):
			continue
		var name: String = edge.get("edge")
		var ref := Protocol.as_string(front[Protocol.as_int(edge.get("index")) % front.size()])
		pieces.append(_piece(edge.get("cell"), name, ref, dir_of(name), edge.get("inner")))
	return pieces


## 세트가 없는 벽의 코드 벽 변. ref 가 빈 조각이다. 출구·문 변은 비운다. front 면 남·동 변.
static func code_pieces(layout: RoomLayout, front: bool) -> Array[Dictionary]:
	var pieces: Array[Dictionary] = []
	var kinds := RoomShape.FRONT_EDGES if front else RoomShape.BACK_EDGES
	for edge: Dictionary in RoomShape.edges(layout, kinds):
		if not edge.get("door"):
			var name: String = edge.get("edge")
			pieces.append(_piece(edge.get("cell"), name, "", dir_of(name), edge.get("inner")))
	return pieces


## 깊이 정렬 안에서 그릴 조각(item 175). 벽 방은 덩어리 경계의 벽(세트가 없으면 코드 벽),
## 울타리 방은 경계의 낮은 울타리, 덤불 방은 덩어리 칸마다 덤불이다.
## order: 같은 칸에서 뒤쪽 벽은 엔티티보다 먼저(-1), 앞쪽 벽은 나중(1)에 그린다.
static func sorted_pieces(layout: RoomLayout) -> Array[Dictionary]:
	var pieces: Array[Dictionary] = []
	match layout.fill:
		RoomShape.FILL_WALL:
			var back: Variant = back_pieces(layout)
			var front: Variant = front_pieces(layout)
			if back == null:
				back = code_pieces(layout, false)
			if front == null:
				front = code_pieces(layout, true) if layout.has_front_walls() else []
			for piece: Dictionary in back:
				if piece.get("inner"):
					pieces.append(piece.merged({"order": -1}))
			for piece: Dictionary in front:
				if piece.get("inner"):
					pieces.append(piece.merged({"order": 1}))
		RoomShape.FILL_FENCE:
			# 야외 방은 격자 둘레에 울타리를 세우지 않는다
			for is_front: bool in [false, true]:
				var kinds := RoomShape.FRONT_EDGES if is_front else RoomShape.BACK_EDGES
				for edge: Dictionary in RoomShape.edges(layout, kinds):
					if not edge.get("inner"):
						continue
					var name: String = edge.get("edge")
					pieces.append(_piece(edge.get("cell"), name, FENCE, dir_of(name), true)
						.merged({"order": 1 if is_front else -1}))
		RoomShape.FILL_BUSH:
			for cell: Vector2i in layout.solid:
				var ref: String = BUSHES[posmod(cell.x * 3 + cell.y * 5, BUSHES.size())]
				pieces.append(_piece(cell, "", ref, KenneyArt.DEFAULT_DIR, true).merged(
					{"order": 0, "flip": posmod(cell.x * 5 + cell.y * 3, 7) % 2 == 1}))
	return pieces


## 벽 층 사물({cell, ref, dir}) 중 벽 줄 조각을 대신하지 못하는 것. 세트가 없으면 전부.
static func extra_wall_props(layout: RoomLayout, set_drawn: bool) -> Array[Dictionary]:
	var extras: Array[Dictionary] = []
	var rock := Protocol.as_dict(SETS.get(layout.wall_style)).has("rock")
	for prop: Dictionary in wall_props(layout):
		# 바위 벽의 새김과 틈은 벽 조각으로 그린다
		var cell: Vector2i = prop.get("cell")
		if set_drawn and rock and (RockWalls.draws_carving(layout, cell) or RockWalls.draws_cleft(layout, cell)):
			continue
		if not set_drawn or Protocol.as_string(prop.get("line")).is_empty():
			extras.append(prop)
	return extras


## 벽 층 사물. line 은 대신할 줄(`n` 북, `w` 서)이고 맞는 줄이 없거나 겹쳐 그리는 것(`overlay`)이면 빈 문자열.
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
		if Protocol.as_bool(entry.get("overlay")):
			pass
		elif dir == DIR_NORTH_LINE and cell.y == top:
			line = "n"
		elif dir == DIR_WEST_LINE and cell.x == 0:
			line = "w"
		props.append({"cell": cell, "ref": entry.get("ref"), "dir": dir, "line": line,
			"tiles": entry.get("tiles"), "span": entry.get("span")})
	return props


static func _has_corner(def: Dictionary, layout: RoomLayout, cell: Vector2i) -> bool:
	return def.has("corner") and layout.exit_at(cell).is_empty() and layout.is_room_cell(cell)


static func _piece(
	cell: Vector2i, edge: String, ref: String, dir: String, inner: bool = false
) -> Dictionary:
	return {"cell": cell, "edge": edge, "ref": ref, "dir": dir, "inner": inner}


## 변 → 조각 방향
static func dir_of(edge: String) -> String:
	return {"w": DIR_WEST_LINE, "n": DIR_NORTH_LINE, "s": DIR_SOUTH_LINE, "e": DIR_EAST_LINE}[edge]


## 뒤쪽 벽 변 하나의 조각. 출구·문 변은 문(없으면 비움), 벽 층 사물이 있으면 그것으로 바꾼다.
static func _line_piece(
	layout: RoomLayout, def: Dictionary, back: Array, edge_info: Dictionary, overrides: Dictionary
) -> Dictionary:
	var cell: Vector2i = edge_info.get("cell")
	var edge: String = edge_info.get("edge")
	var dir := dir_of(edge)
	var inner: bool = edge_info.get("inner")
	if edge_info.get("door"):
		# 포장 길이 지나는 출구는 아치 없이 틔운다(큰길). 대문(`GATE_FLOORS`)은 그대로 둔다
		if not GATE_FLOORS.has(layout.floor_key) and _paved_exit(layout, cell, edge, inner):
			return {}
		var door := _door_ref(def, layout)
		return _piece(cell, edge, door, dir, inner) if not door.is_empty() else {}
	var key := "%s:%d:%d" % [edge, cell.x, cell.y]
	if overrides.has(key):
		return _piece(cell, edge, Protocol.as_string(overrides[key]), dir, inner)
	if back.is_empty():
		return {}
	var index := Protocol.as_int(edge_info.get("index"))
	return _piece(cell, edge, Protocol.as_string(back[index % back.size()]), dir, inner)


## 문 변의 출구 칸이 포장 칸인가. 둘레 변이면 그 칸, 안쪽 변이면 이웃 문 칸이 출구다.
static func _paved_exit(layout: RoomLayout, cell: Vector2i, edge: String, inner: bool) -> bool:
	var exit_cell := cell
	if inner:
		var step: Vector2i = Protocol.as_dict(RoomShape.EDGES.get(edge)).get("step")
		exit_cell += step
	return GroundTiles.is_road_cell(layout.ground, exit_cell)


static func _door_ref(def: Dictionary, layout: RoomLayout) -> String:
	if GATE_FLOORS.has(layout.floor_key) and def.has("gate"):
		return Protocol.as_string(def.get("gate"))
	return Protocol.as_string(def.get("door"))


## 벽 여러 칸을 그림 한 장으로 바꾸는 사물(`span`, 큰 성문). `변:칸` → 가운데 칸은 조각, 나머지 칸은 빈 사전.
static func _wide_edges(layout: RoomLayout) -> Dictionary:
	var result: Dictionary = {}
	for prop: Dictionary in wall_props(layout):
		var line := Protocol.as_string(prop.get("line"))
		var reach := Protocol.as_int(prop.get("span"), 1) / 2
		if line.is_empty() or reach < 1:
			continue
		var cell: Vector2i = prop.get("cell")
		var step := Vector2i(0, 1) if line == "w" else Vector2i(1, 0)
		for i: int in range(-reach, reach + 1):
			result["%s:%s" % [line, cell + step * i]] = {}
		result["%s:%s" % [line, cell]] = _piece(cell, line, Protocol.as_string(prop.get("ref")), dir_of(line)).merged(
			{"foot_tiles": prop.get("tiles")})
	return result


## 큰 성문의 통로로 내다보이는 바깥 길 {cell, from, far}. 방 안의 길(`from` 칸)이 문밖으로 이어진다. 먼 것부터.
static func gate_ground(layout: RoomLayout) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for piece: Dictionary in _wide_edges(layout).values():
		if piece.is_empty():
			continue
		var out: Vector2i = Protocol.as_dict(RoomShape.EDGES.get(piece.get("edge"))).get("step")
		var side := Vector2i(absi(out.y), absi(out.x))
		# 보는 방향이 벽에 비스듬해 한 칸 멀어질 때마다 통로 너머의 칸이 화면 위쪽 변으로 한 칸 밀린다. 안 보이는 칸은 벽 위로 삐져나온다
		var away := 1 if out.x < 0 else -1
		for far: int in [2, 1]:
			for i: int in range(1, far - 3, -1):
				var from: Vector2i = piece.get("cell") + side * i * away
				result.append({"cell": from + out * far, "from": from, "far": far})
	return result


static func _line_overrides(layout: RoomLayout) -> Dictionary:
	var result: Dictionary = {}
	for prop: Dictionary in wall_props(layout):
		var line := Protocol.as_string(prop.get("line"))
		if not line.is_empty():
			var cell: Vector2i = prop.get("cell")
			result["%s:%d:%d" % [line, cell.x, cell.y]] = prop.get("ref")
	return result
