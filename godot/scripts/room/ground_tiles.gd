class_name GroundTiles
extends RefCounted

## 칸별 바닥(`room.layout.ground`). 방 바닥(`floor`) 한 가지 위에 길·흙·풀 칸을 덧깐다.
##
## `ground` 는 9 행의 문자열이고 첫 행이 북쪽 끝(cy=8), 각 행의 첫 글자가 서쪽 끝(cx=0)이다.
## 한 글자가 한 칸이다(`CHARS`). `.` 과 모르는 글자는 방 바닥 그대로다. 형식이 틀리면 전부 버린다.
##
## 돌길 칸(`=` 노란 큰길, `-` 잿빛 다른 길)은 돌 타일을 깔고, 그 이웃 칸은 제 바닥 위에 꼭짓점이
## 돌길에 닿는 만큼 돌이 걸친 가장자리 조각을 겹친다(`tools/road-art.py`, 흙 부분은 투명). 그래서
## 돌길 n 줄은 화면에서 n+1 칸 폭으로 보인다. 격자 밖은 가장자리 칸이 이어진다고 보아 방 경계에서
## 길이 끊기지 않는다.

const YELLOW := "yellow"
const GREY := "grey"
const DIRT := "dirt"
const GRASS := "grass"
## 행 글자 → 재질
const CHARS := {"=": YELLOW, "-": GREY, ":": DIRT, ",": GRASS}
## 돌길 재질. 앞의 것이 가장자리 조각에서 먼저 그려진다(노란 큰길이 위)
const ROADS: Array[String] = [GREY, YELLOW]
const DIRS: Array[String] = ["n", "e", "s", "w"]
## 재질 → 타일 후보. 칸 좌표로 고르고 방향은 칸마다 돌려 쓴다(반복 무늬를 줄인다)
const MATERIALS := {
	YELLOW: {"refs": ["road/yellow", "road/yellow", "road/yellow", "road/yellow", "road/yellow",
		"road/yellow", "road/yellowWorn", "road/yellowCracked"], "dirs": DIRS},
	GREY: {"refs": ["road/grey", "road/grey", "road/grey", "road/greyWorn"], "dirs": DIRS},
	DIRT: {"refs": ["dungeon/dirt"], "dirs": DIRS},
	GRASS: {"refs": ["landscape/grass"], "dirs": ["s"], "tint": "b3d1b3"},
}
## 꼭짓점 비트. 화면에서 nw 는 위, ne 는 오른쪽, se 는 아래, sw 는 왼쪽 꼭짓점이다
const NW := 1
const NE := 2
const SE := 4
const SW := 8
## 돌길에 닿은 꼭짓점 묶음 → 가장자리 조각 후보 [이름, dir]. 대각선 둘(5, 10)과 넷(15)은 온 돌
const EDGES := {
	# 한 꼭짓점(바깥 모서리)
	4: [["Left", "n"], ["Right", "w"]],
	8: [["Left", "e"], ["Right", "n"]],
	1: [["Left", "s"], ["Right", "e"]],
	2: [["Left", "w"], ["Right", "s"]],
	# 두 꼭짓점(곧은 가장자리). 넷 중 하나는 고르지 않은 가장자리
	12: [["Side", "n"], ["Side", "n"], ["Side", "n"], ["SideUneven", "n"]],
	9: [["Side", "e"], ["Side", "e"], ["Side", "e"], ["SideUneven", "e"]],
	3: [["Side", "s"], ["Side", "s"], ["Side", "s"], ["SideUneven", "s"]],
	6: [["Side", "w"], ["Side", "w"], ["Side", "w"], ["SideUneven", "w"]],
	# 세 꼭짓점(안쪽 모서리). 빠진 꼭짓점 쪽이 둥글게 패인다
	13: [["Corner", "n"]],
	11: [["Corner", "e"]],
	7: [["Corner", "s"]],
	14: [["Corner", "w"]],
}
## 꼭짓점 → 그 꼭짓점을 함께 쓰는 이웃 칸 셋
const CORNER_CELLS := {
	NW: [Vector2i(-1, 0), Vector2i(0, 1), Vector2i(-1, 1)],
	NE: [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)],
	SE: [Vector2i(1, 0), Vector2i(0, -1), Vector2i(1, -1)],
	SW: [Vector2i(-1, 0), Vector2i(0, -1), Vector2i(-1, -1)],
}


## `ground` 행 배열 → 칸 → 재질. 행이 9 개이고 모두 9 글자가 아니면 빈 사전.
static func parse(value: Variant) -> Dictionary:
	var result: Dictionary = {}
	var rows := Protocol.as_array(value)
	if rows.size() != IsoGrid.SIZE:
		return result
	for index: int in range(rows.size()):
		var row := Protocol.as_string(rows[index])
		if row.length() != IsoGrid.SIZE:
			return {}
		for cx: int in range(IsoGrid.SIZE):
			var material: String = CHARS.get(row[cx], "")
			if not material.is_empty():
				result[Vector2i(cx, IsoGrid.SIZE - 1 - index)] = material
	return result


static func is_road(material: String) -> bool:
	return ROADS.has(material)


## 칸에 겹쳐 깔 층 [{ref, dir, tint}]. 첫 층의 ref 가 빈 문자열이면 방 바닥이다.
## 돌길이 아닌 칸은 제 바닥 위에 이웃 돌길의 가장자리 조각을 겹친다.
static func layers_of(ground: Dictionary, cell: Vector2i) -> Array[Dictionary]:
	var material: String = ground.get(cell, "")
	var pick := posmod(cell.x * 7 + cell.y * 13, 8)
	var layers: Array[Dictionary] = []
	if not is_road(material):
		var edges: Array[Dictionary] = []
		for road: String in ROADS:
			var mask := corners_of(ground, cell, road)
			if mask == 0:
				continue
			if not EDGES.has(mask):
				material = road
				edges.clear()
				break
			var options: Array = EDGES[mask]
			var option: Array = options[pick % options.size()]
			edges.append(_layer("road/%s%s" % [road, option[0]], option[1], ""))
		if not is_road(material):
			layers.append(_material_layer(material, pick))
			layers.append_array(edges)
			return layers
	layers.append(_material_layer(material, pick))
	return layers


## 재질 `road` 칸에 닿은 꼭짓점 비트 합.
static func corners_of(ground: Dictionary, cell: Vector2i, road: String) -> int:
	var mask := 0
	for corner: int in CORNER_CELLS:
		for step: Vector2i in CORNER_CELLS[corner]:
			if material_at(ground, cell + step) == road:
				mask |= corner
				break
	return mask


## 칸의 재질. 격자 밖 칸은 가장 가까운 격자 칸을 따른다.
static func material_at(ground: Dictionary, cell: Vector2i) -> String:
	var inside := Vector2i(clampi(cell.x, 0, IsoGrid.SIZE - 1), clampi(cell.y, 0, IsoGrid.SIZE - 1))
	return ground.get(inside, "")


static func _material_layer(material: String, pick: int) -> Dictionary:
	if material.is_empty():
		return _layer("", "s", "")
	var entry: Dictionary = MATERIALS[material]
	var refs: Array = entry.get("refs")
	var dirs: Array = entry.get("dirs")
	return _layer(refs[pick % refs.size()], dirs[(pick + pick % 3) % dirs.size()],
		Protocol.as_string(entry.get("tint")))


static func _layer(ref: String, dir: String, tint: String) -> Dictionary:
	return {"ref": ref, "dir": dir,
		"tint": Color.html(tint) if Color.html_is_valid(tint) else Color.WHITE}
