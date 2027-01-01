class_name RockWalls
extends RefCounted

## 동굴의 바위 벽(`walls.style` 이 cave, 덩어리 경계에만 세우는 crag). 굴은 사람이 쌓은 벽처럼 같은 조각을 줄지어 세우지 않는다.
##
## 칸 꼭짓점마다 바위 단면의 종류(0..2, 벽이 끝나면 `END`)를 자리로 정하고, 변마다 양 끝의 종류가 맞는
## 조각을 고른다. 같은 꼭짓점을 쓰는 두 조각은 단면이 같아 곧은 벽, 모서리, 안쪽으로 꺾이는 자리 어디서나
## 틈 없이 이어진다. 그림은 `tools/prop-render/cave_build.py` 가 만들고 이름은 여기와 같다.
##
## - 뒤쪽 벽(북·서 변) `rockWall<왼쪽><오른쪽><변형>`. 이미 다 자란 높이라 `WallSets.WALL_SCALE` 로 늘리지 않는다
## - 출구 `rockMouth<왼쪽><오른쪽>`: 바위에 난 굴 입구. 문에 닿은 꼭짓점은 종류 0 이나 `END` 다
## - 바위 틈(`prop/rock_cleft`): 출구가 아닌 변에 세우는 같은 굴 입구 그림. 지나가는 문은 아니다
## - 벽 새김 `rockCarving<0..2>`: 새김이 걸친 세 칸(`prop/wall_carving`)
## - 앞턱(남·동 변) `rockLedge<왼쪽><오른쪽>`: 낮은 바위. 뒤쪽 벽이 끝나는 꼭짓점에서는 `CAP` 으로 둥글게 닫힌다. 그림의 칸 중심이 아래에서 두 배 위다(`foot_tiles`)
## - 바닥 `rockFloor<동><북>`: 이어진 암반 한 장을 칸마다 자른 것. `FLOOR_CELLS` 칸마다 되풀이한다

const PACK := "den/"
const END := 3
## 앞턱이 뒤쪽 벽의 끝과 만나는 꼭짓점. 두 조각이 모두 화면의 같은 쪽에 있어 그 너머로 이어지는 바위가 없다
const CAP := 4
const KINDS := 3
const VARIANTS := 2
const FLOOR := "den/rockFloor"
const FLOOR_CELLS := 5
const CARVING := "prop/wall_carving"
const CLEFT := "prop/rock_cleft"
const LEDGE_FOOT_TILES := 2

## 변 → 화면 왼쪽·오른쪽 꼭짓점. 칸 (x, y) 의 남서쪽 꼭짓점이 (x, y) 다
const CORNERS := {
	"w": [Vector2i(0, 0), Vector2i(0, 1)],
	"n": [Vector2i(0, 1), Vector2i(1, 1)],
	"s": [Vector2i(0, 0), Vector2i(1, 0)],
	"e": [Vector2i(1, 0), Vector2i(1, 1)],
}


## 북·서 벽 조각(`WallSets.back_pieces` 와 같은 꼴).
static func back_pieces(layout: RoomLayout) -> Array[Dictionary]:
	var edges := _back_edges(layout)
	var touches := _touches(edges)
	var fixed: Dictionary = {}
	var carved := _carved_edges(layout, edges)
	var clefts := _cleft_edges(layout)
	for edge: Dictionary in edges:
		if edge.get("door") or carved.has(_key(edge)) or clefts.has(_key(edge)):
			for corner: Vector2i in _corners(edge):
				fixed[corner] = true
	var pieces: Array[Dictionary] = []
	for edge: Dictionary in edges:
		var ends := ""
		for corner: Vector2i in _corners(edge):
			ends += str(END if touches[corner] == 1 else (0 if fixed.has(corner) else kind_at(corner)))
		var name := "rockWall%s%d" % [ends, 0 if ends.contains(str(END)) else _variant_at(edge.get("cell"))]
		if edge.get("door") or clefts.has(_key(edge)):
			name = "rockMouth" + ends
		elif carved.has(_key(edge)):
			name = "rockCarving%d" % carved[_key(edge)]
		pieces.append(_piece(edge, name))
	return pieces


## 남·동 앞턱 조각. 출구 칸은 비우고, 그 옆 턱은 바닥까지 낮아진다.
static func front_pieces(layout: RoomLayout) -> Array[Dictionary]:
	var edges := RoomShape.edges(layout, RoomShape.FRONT_EDGES).filter(
		func(edge: Dictionary) -> bool: return not edge.get("door"))
	var touches := _touches(edges)
	var walls := _touches(RoomShape.edges(layout, RoomShape.BACK_EDGES))
	var pieces: Array[Dictionary] = []
	for edge: Dictionary in edges:
		var ends := ""
		for corner: Vector2i in _corners(edge):
			if touches[corner] > 1:
				ends += str(kind_at(corner))
			else:
				ends += str(CAP if walls.has(corner) else END)
		pieces.append(_piece(edge, "rockLedge" + ends).merged({"foot_tiles": LEDGE_FOOT_TILES}))
	return pieces


## 벽 새김이 벽 조각 자체로 그려지는가. 새김 칸 양옆이 문이 아닌 곧은 벽일 때다.
static func draws_carving(layout: RoomLayout, cell: Vector2i) -> bool:
	var carved := _carved_edges(layout, _back_edges(layout))
	return carved.get("w:%s" % cell) == 1 or carved.get("n:%s" % cell) == 1


## 바위 틈이 벽 조각 자체로 그려지는가. 놓은 칸의 그 변에 벽이 설 때다.
static func draws_cleft(layout: RoomLayout, cell: Vector2i) -> bool:
	var clefts := _cleft_edges(layout)
	return _back_edges(layout).any(func(edge: Dictionary) -> bool:
		return edge.get("cell") == cell and clefts.has(_key(edge)))


## 칸의 바닥 그림 참조.
static func floor_ref(cell: Vector2i) -> String:
	return "%s%d%d" % [FLOOR, posmod(cell.x, FLOOR_CELLS), posmod(cell.y, FLOOR_CELLS)]


## 꼭짓점의 단면 종류. 자리만으로 정해 볼 때마다 같다.
static func kind_at(corner: Vector2i) -> int:
	return posmod(corner.x * corner.x * 3 + corner.x * 5 + corner.y * 7 + corner.x * corner.y * 11
		+ corner.y * corner.y * 13, 17) % KINDS


## 세트의 조각 이름 전부(시험이 파일을 확인한다).
static func refs() -> Array[String]:
	var result: Array[String] = []
	for a: int in range(END + 1):
		for b: int in range(END + 1):
			for v: int in range(1 if a == END or b == END else VARIANTS):
				result.append("%srockWall%d%d%d" % [PACK, a, b, v])
	for a: int in [0, END]:
		for b: int in [0, END]:
			result.append("%srockMouth%d%d" % [PACK, a, b])
	for part: int in range(3):
		result.append("%srockCarving%d" % [PACK, part])
	return result


static func ledge_refs() -> Array[String]:
	var result: Array[String] = []
	for a: int in range(CAP + 1):
		for b: int in range(CAP + 1):
			result.append("%srockLedge%d%d" % [PACK, a, b])
	return result


## 뒤쪽 벽을 세울 변. `inner_only` 세트(crag)는 막힌 칸 덩어리와의 경계만이다.
static func _back_edges(layout: RoomLayout) -> Array[Dictionary]:
	var edges := RoomShape.edges(layout, RoomShape.BACK_EDGES)
	if not Protocol.as_bool(Protocol.as_dict(WallSets.SETS.get(layout.wall_style)).get("inner_only")):
		return edges
	return edges.filter(func(edge: Dictionary) -> bool: return edge.get("inner"))


static func _variant_at(cell: Vector2i) -> int:
	return posmod(cell.x * 5 + cell.y * 3 + cell.x * cell.y, 7) % VARIANTS


static func _corners(edge: Dictionary) -> Array[Vector2i]:
	var cell: Vector2i = edge.get("cell")
	var offsets: Array = CORNERS[edge.get("edge")]
	return [cell + offsets[0], cell + offsets[1]]


static func _key(edge: Dictionary) -> String:
	return "%s:%s" % [edge.get("edge"), edge.get("cell")]


## 꼭짓점 → 닿은 변의 수. 1 이면 벽이 거기서 끝난다.
static func _touches(edges: Array) -> Dictionary:
	var result: Dictionary = {}
	for edge: Dictionary in edges:
		for corner: Vector2i in _corners(edge):
			result[corner] = Protocol.as_int(result.get(corner)) + 1
	return result


## 바위 틈을 놓은 변 → true. `_s` 는 그 칸의 북 변, `_e` 는 서 변이다.
static func _cleft_edges(layout: RoomLayout) -> Dictionary:
	var result: Dictionary = {}
	for prop: Dictionary in layout.props:
		var parts := KenneyArt.split_key(Protocol.as_string(prop.get("sprite")))
		if parts.get("key") == CLEFT:
			result["%s:%s" % ["w" if parts.get("dir") == WallSets.DIR_WEST_LINE else "n", prop.get("cell")]] = true
	return result


## 새김이 걸친 변 → 조각 번호(화면 왼쪽부터 0..2).
static func _carved_edges(layout: RoomLayout, edges: Array[Dictionary]) -> Dictionary:
	var plain: Dictionary = {}
	for edge: Dictionary in edges:
		if not edge.get("door"):
			plain[_key(edge)] = true
	var touches := _touches(edges)
	var result: Dictionary = {}
	for prop: Dictionary in layout.props:
		var parts := KenneyArt.split_key(Protocol.as_string(prop.get("sprite")))
		if parts.get("key") != CARVING:
			continue
		var cell: Vector2i = prop.get("cell")
		var edge := "w" if parts.get("dir") == WallSets.DIR_WEST_LINE else "n"
		var step := Vector2i(0, 1) if edge == "w" else Vector2i(1, 0)
		var keys: Array[String] = []
		for i: int in range(3):
			var key := "%s:%s" % [edge, cell + step * (i - 1)]
			if plain.has(key) and not result.has(key):
				keys.append(key)
		# 벽이 끝나는 꼭짓점에 닿으면 새김판이 잘리므로 쓰지 않는다
		var from: Vector2i = cell - step + CORNERS[edge][0]
		if keys.size() == 3 and touches[from] > 1 and touches[from + step * 3] > 1:
			for i: int in range(3):
				result[keys[i]] = i
	return result


static func _piece(edge: Dictionary, name: String) -> Dictionary:
	var kind: String = edge.get("edge")
	return {"cell": edge.get("cell"), "edge": kind, "ref": PACK + name, "dir": WallSets.dir_of(kind),
		"inner": edge.get("inner")}
