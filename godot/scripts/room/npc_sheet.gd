class_name NpcSheet
extends RefCounted

## 미리 구운 NPC 그림 한 장(item 174)의 짜임과 그리기.
##
## 플레이어는 실행 중에 3D 로 굽지만(`Look3DBaker`), NPC 는 도구(`tools/npc_bake`)가 같은 굽기 코드로 미리 구워
## `assets/npc_sheets/` 에 둔다. 한 장에는 방 칸(대각선 4줄)과 전투 칸(남동·남서 2줄)이 위아래로 이어지고, 줄마다
## 서기 `FRAMES` 장이 가로로 놓인다. 칸 크기와 줄은 `Look3DBaker.LAYOUTS` 를 따르므로 굽기 규격이 바뀌면 다시 구워야
## 한다(시험이 그림 크기로 확인한다). 걷기·쉬기·전투 동작은 없다. 키는 플레이어와 같다(`Look3DSprites.SIZE`).

## 줄마다 서기 장 수(플레이어의 서기와 같은 장 수, `Look3DBaker.LAYOUTS` 의 `idle`)
const FRAMES := 2
## 서기 한 바퀴 초(플레이어와 같다)
const SECONDS := 1.6
## 한 장에 놓는 묶음 순서(위에서 아래)
const SETS: Array[String] = [Look3DBaker.ROOM, Look3DBaker.COMBAT]


## 묶음의 줄 수
static func row_count(set_name: String) -> int:
	return Protocol.as_array(Protocol.as_dict(Look3DBaker.LAYOUTS.get(set_name)).get("rows")).size()


## 묶음 한 칸의 그림 크기(px)
static func cell_of(set_name: String) -> Vector2i:
	return Look3DBaker.cell_size(set_name)


## 한 장의 크기(px)
static func sheet_size() -> Vector2i:
	var width := 0
	var height := 0
	for set_name: String in SETS:
		var cell := cell_of(set_name)
		width = maxi(width, cell.x * FRAMES)
		height += cell.y * row_count(set_name)
	return Vector2i(width, height)


## 묶음의 row 번째 줄 frame 번째 장이 놓인 곳(px)
static func region_of(set_name: String, row: int, frame: int) -> Rect2:
	var top := 0
	for earlier: String in SETS:
		if earlier == set_name:
			break
		top += cell_of(earlier).y * row_count(earlier)
	var cell := cell_of(set_name)
	return Rect2(Vector2(frame * cell.x, top + row * cell.y), Vector2(cell))


## 서기 장. 엔티티마다 어긋나게(phase 0~1) 시계로 고른다
static func frame_of(clock: float, phase: float) -> int:
	return posmod(int(floor((clock + phase * SECONDS) / SECONDS * FRAMES)), FRAMES)


## 그림 한 장의 한 칸을 발 위치에 그린다. diagonal: `Look3DStudio` 의 대각선 번호(묶음에 없으면 가까운 줄)
static func draw(
	canvas: CanvasItem, foot: Vector2, sheet: Texture2D, set_name: String, diagonal: int, frame: int,
	modulate: Color = Color.WHITE
) -> void:
	var row := Look3DSprites.row_index(set_name, diagonal)
	FigurePainter.draw_shadow(canvas, foot, modulate)
	var at := foot - Vector2(Look3DSprites.SIZE.x * 0.5, Look3DSprites.SIZE.y - Look3DStudio.FOOT * 0.5)
	canvas.draw_texture_rect_region(sheet, Rect2(at, Look3DSprites.SIZE), region_of(set_name, row, frame), modulate)
