class_name GroundTiles
extends RefCounted

## 칸별 바닥(`room.layout.ground`). 방 바닥(`floor`) 한 가지 위에 길·흙·풀 칸을 덧깐다.
##
## `ground` 는 9 행의 문자열이고 첫 행이 북쪽 끝(cy=8), 각 행의 첫 글자가 서쪽 끝(cx=0)이다.
## 한 글자가 한 칸이다(`CHARS`). `.` 과 모르는 글자는 방 바닥 그대로다. 형식이 틀리면 전부 버린다.
##
## 포장 돌(`=`) 칸은 돌 타일을 깔고, 그 이웃 칸은 꼭짓점이 포장 칸에 닿는 만큼 돌이 걸친 가장자리
## 타일을 깐다(Dungeon 팩의 돌·흙 가장자리). 그래서 포장 칸 n 줄의 길은 화면에서 n+1 칸 폭으로
## 보이고, 한 칸 폭의 샛길도 두 칸 폭의 가는 길로 보인다. 격자 밖은 가장자리 칸이 이어진다고 보아
## 방 경계에서 길이 끊기지 않는다.

const PAVING := "paving"
const DIRT := "dirt"
const GRASS := "grass"
## 행 글자 → 재질
const CHARS := {"=": PAVING, ":": DIRT, ",": GRASS}
## 재질 → 타일. dirs 는 방향별 그림이 조금씩 달라 칸마다 돌려 쓴다
const MATERIALS := {
	PAVING: {"ref": "dungeon/stone", "dirs": ["n", "e", "s", "w"]},
	DIRT: {"ref": "dungeon/dirt", "dirs": ["n", "e", "s", "w"]},
	GRASS: {"ref": "landscape/grass", "dirs": ["s"], "tint": "b3d1b3"},
}
## 꼭짓점 비트. 화면에서 nw 는 위, ne 는 오른쪽, se 는 아래, sw 는 왼쪽 꼭짓점이다
const NW := 1
const NE := 2
const SE := 4
const SW := 8
## 포장 칸에 닿은 꼭짓점 묶음 → 가장자리 타일 후보 [ref, dir]. 대각선 둘(5, 10)과 넷(15)은 온 돌
const EDGES := {
	# 한 꼭짓점(바깥 모서리)
	4: [["dungeon/stoneLeft", "n"], ["dungeon/stoneRight", "w"]],
	8: [["dungeon/stoneLeft", "e"], ["dungeon/stoneRight", "n"]],
	1: [["dungeon/stoneLeft", "s"], ["dungeon/stoneRight", "e"]],
	2: [["dungeon/stoneLeft", "w"], ["dungeon/stoneRight", "s"]],
	# 두 꼭짓점(곧은 가장자리). 넷 중 하나는 고르지 않은 가장자리
	12: [["dungeon/stoneSide", "n"], ["dungeon/stoneSide", "n"], ["dungeon/stoneSide", "n"],
		["dungeon/stoneSideUneven", "n"]],
	9: [["dungeon/stoneSide", "e"], ["dungeon/stoneSide", "e"], ["dungeon/stoneSide", "e"],
		["dungeon/stoneSideUneven", "e"]],
	3: [["dungeon/stoneSide", "s"], ["dungeon/stoneSide", "s"], ["dungeon/stoneSide", "s"],
		["dungeon/stoneSideUneven", "s"]],
	6: [["dungeon/stoneSide", "w"], ["dungeon/stoneSide", "w"], ["dungeon/stoneSide", "w"],
		["dungeon/stoneSideUneven", "w"]],
	# 세 꼭짓점(안쪽 모서리). 빠진 꼭짓점 쪽이 둥글게 패인다
	13: [["dungeon/stoneCorner", "n"]],
	11: [["dungeon/stoneCorner", "e"]],
	7: [["dungeon/stoneCorner", "s"]],
	14: [["dungeon/stoneCorner", "w"]],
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


## 칸에 깔 타일 {ref, dir, tint}. 방 바닥 그대로면 빈 사전.
static func tile_of(ground: Dictionary, cell: Vector2i) -> Dictionary:
	var material: String = ground.get(cell, "")
	var pick := posmod(cell.x * 7 + cell.y * 13, 8)
	if material != PAVING:
		var mask := paved_corners(ground, cell)
		if EDGES.has(mask):
			var options: Array = EDGES[mask]
			var option: Array = options[pick % options.size()]
			return {"ref": option[0], "dir": option[1], "tint": Color.WHITE}
		if mask != 0:
			material = PAVING
	if material.is_empty():
		return {}
	var entry: Dictionary = MATERIALS[material]
	var dirs: Array = entry.get("dirs")
	var tint := Protocol.as_string(entry.get("tint"))
	return {"ref": entry.get("ref"), "dir": dirs[pick % dirs.size()],
		"tint": Color.html(tint) if Color.html_is_valid(tint) else Color.WHITE}


## 포장 칸에 닿은 꼭짓점 비트 합.
static func paved_corners(ground: Dictionary, cell: Vector2i) -> int:
	var mask := 0
	for corner: int in CORNER_CELLS:
		for step: Vector2i in CORNER_CELLS[corner]:
			if is_paved(ground, cell + step):
				mask |= corner
				break
	return mask


## 포장 칸인가. 격자 밖 칸은 가장 가까운 격자 칸을 따른다.
static func is_paved(ground: Dictionary, cell: Vector2i) -> bool:
	var inside := Vector2i(clampi(cell.x, 0, IsoGrid.SIZE - 1), clampi(cell.y, 0, IsoGrid.SIZE - 1))
	return ground.get(inside, "") == PAVING
