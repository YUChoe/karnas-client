class_name IsoGrid
extends RefCounted

## 방 안 9x9 칸과 아이소 화면 좌표의 변환.
##
## 칸 좌표 `[cx, cy]` 는 cx 동, cy 북이며 0..8 이다(서버 `docs/protocol`
## "방 안 칸"). 화면에서 동은 오른쪽 아래, 북은 오른쪽 위로 간다.
##
## 맵 칸은 Godot `TileMapLayer` 의 `TILE_LAYOUT_DIAMOND_DOWN` 과 같은 축을 쓴다.
## 가로축(gx)이 오른쪽 아래, 세로축(gy)이 왼쪽 아래로 가고 `gx = cx`,
## `gy = 8 - cy` 다(아이소 design 2절). 그림을 TileMapLayer 로 바꿔도 이 파일의
## 변환과 결과가 같다. 방향이 어긋나면 `to_map` 하나만 고친다.

const SIZE := 9
## 마름모 한 칸의 폭과 높이(2:1, 아이소 design 10절)
const TILE_W := 96.0
const TILE_H := 48.0


## 칸 좌표가 격자 안인가.
static func in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < SIZE and cell.y < SIZE


## 칸 좌표 → 맵 칸(gx, gy). 변환은 이 함수에만 둔다.
static func to_map(cell: Vector2i) -> Vector2i:
	return Vector2i(cell.x, SIZE - 1 - cell.y)


## 맵 칸 → 칸 좌표. `to_map` 의 역이다.
static func from_map(map: Vector2i) -> Vector2i:
	return Vector2i(map.x, SIZE - 1 - map.y)


## 칸 중심의 로컬 좌표. 위쪽 모서리 칸 (0, 8) 의 중심이 원점이다.
static func cell_to_local(cell: Vector2i) -> Vector2:
	var map := to_map(cell)
	return Vector2(
		(map.x - map.y) * TILE_W * 0.5,
		(map.x + map.y) * TILE_H * 0.5)


## 로컬 좌표가 놓인 칸. 격자 밖이면 `in_bounds` 가 거짓인 칸을 돌려준다.
static func local_to_cell(point: Vector2) -> Vector2i:
	var u := point.x / (TILE_W * 0.5)
	var v := point.y / (TILE_H * 0.5)
	# u = gx - gy, v = gx + gy. 칸 중심이 정수점이므로 0.5 를 더해 내린다
	var gx := floori((u + v) * 0.5 + 0.5)
	var gy := floori((v - u) * 0.5 + 0.5)
	return from_map(Vector2i(gx, gy))


## 칸 마름모의 네 꼭짓점. 위, 오른쪽, 아래, 왼쪽 순이다.
static func diamond(cell: Vector2i) -> PackedVector2Array:
	var c := cell_to_local(cell)
	var hw := TILE_W * 0.5
	var hh := TILE_H * 0.5
	return PackedVector2Array([
		c + Vector2(0, -hh), c + Vector2(hw, 0),
		c + Vector2(0, hh), c + Vector2(-hw, 0),
	])


## 바닥 마름모 전체를 감싸는 사각형.
static func floor_rect() -> Rect2:
	var width := SIZE * TILE_W
	return Rect2(-width * 0.5, -TILE_H * 0.5, width, SIZE * TILE_H)


## 그리는 순서. 화면 위(뒤)부터 아래(앞)로. 같은 줄은 왼쪽부터다.
static func depth(cell: Vector2i) -> int:
	var map := to_map(cell)
	return (map.x + map.y) * SIZE * 2 + (map.x - map.y) + SIZE


## `[cx, cy]` 배열을 칸으로 읽는다. 형식이 틀리거나 격자 밖이면 null.
static func parse_cell(value: Variant) -> Variant:
	if not (value is Array):
		return null
	var pair: Array = value
	if pair.size() != 2:
		return null
	var x := Protocol.as_int(pair[0], -1)
	var y := Protocol.as_int(pair[1], -1)
	var cell := Vector2i(x, y)
	return cell if in_bounds(cell) else null
