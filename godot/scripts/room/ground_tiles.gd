class_name GroundTiles
extends RefCounted

## 칸별 바닥(`room.layout.ground`). 방 바닥(`floor`) 한 가지 위에 길·흙·풀 칸을 덧깐다.
##
## `ground` 는 9 행의 문자열이고 첫 행이 북쪽 끝(cy=8), 각 행의 첫 글자가 서쪽 끝(cx=0)이다.
## 한 글자가 한 칸이다(`CHARS`). `.` 과 모르는 글자는 방 바닥 그대로다. 형식이 틀리면 전부 버린다.
##
## 돌길 칸(`=` 노란 큰길, `#` 보통 돌 포장)은 칸을 꽉 채우는 판석 타일이라 길 가장자리가 칸 경계를
## 따라 곧다(`tools/road-art.py`). 판석 타일은 두께가 있어 길가보다 조금 높은 연석처럼 보인다.

const YELLOW := "yellow"
const PAVING := "paving"
const DIRT := "dirt"
const GRASS := "grass"
## 행 글자 → 재질
const CHARS := {"=": YELLOW, "#": PAVING, ":": DIRT, ",": GRASS}
const ROADS: Array[String] = [YELLOW, PAVING]
const DIRS: Array[String] = ["n", "e", "s", "w"]
## 재질 → 타일 후보. 칸 좌표로 고르고 방향은 칸마다 돌려 쓴다(반복 무늬를 줄인다).
## 노란 길은 8 칸에 한 칸꼴로 닳거나 들뜬 판석이 섞인다
const MATERIALS := {
	YELLOW: {"refs": ["road/yellow", "road/yellow", "road/yellow", "road/yellow", "road/yellow",
		"road/yellow", "road/yellowWorn", "road/yellowCracked"], "dirs": DIRS},
	PAVING: {"refs": ["road/paving", "road/paving", "road/paving", "road/pavingWorn"], "dirs": DIRS},
	DIRT: {"refs": ["dungeon/dirt"], "dirs": DIRS},
	GRASS: {"refs": ["landscape/grass"], "dirs": ["s"], "tint": "b3d1b3"},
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


## 칸이 돌길인가.
static func is_road_cell(ground: Dictionary, cell: Vector2i) -> bool:
	return is_road(Protocol.as_string(ground.get(cell, "")))


## 칸에 깔 타일 {ref, dir, tint}. ref 가 빈 문자열이면 방 바닥이다.
static func tile_of(ground: Dictionary, cell: Vector2i) -> Dictionary:
	var material: String = ground.get(cell, "")
	if material.is_empty():
		return {"ref": "", "dir": "s", "tint": Color.WHITE}
	var pick := posmod(cell.x * 7 + cell.y * 13, 8)
	var entry: Dictionary = MATERIALS[material]
	var refs: Array = entry.get("refs")
	var dirs: Array = entry.get("dirs")
	var tint := Protocol.as_string(entry.get("tint"))
	return {"ref": refs[pick % refs.size()], "dir": dirs[(pick + pick % 3) % dirs.size()],
		"tint": Color.html(tint) if Color.html_is_valid(tint) else Color.WHITE}
