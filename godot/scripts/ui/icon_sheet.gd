class_name IconSheet
extends RefCounted

## Shikashi's Fantasy Icons Pack v2 시트(`assets/icons/shikashi/icons.png`, 512x867).
##
## 32x32 칸 16열이다. 칸마다 파일로 자르지 않고 한 장을 `AtlasTexture` 로 자른다.
## 아이콘 번호는 시트 문서의 1~284 이며 분류마다 새 줄에서 시작하므로 줄마다 칸 수가 다르다
## (`ROW_LENGTHS`). 번호에서 (줄, 열)을 계산한다. 픽셀 아트라 화면에는 nearest 로 그린다.
##
## 시트에 없는 그림(죽은 쥐, 리넨 옷)은 이 프로젝트가 같은 규격(32x32)으로 만든 낱장 파일이다(`EXTRAS`,
## `tools/item-art.py`). 번호는 `EXTRA_BASE` 부터라 시트 번호(서버 정의 `icon` 의 범위)와 겹치지 않는다.

const SHEET := "res://assets/icons/shikashi/icons.png"
const CELL := 32
const COLUMNS := 16
## 줄마다 담긴 아이콘 수. 합이 마지막 번호(284)다
const ROW_LENGTHS: Array[int] = [
	11, 5, 7, 16, 9, 16, 12, 16, 10, 16, 16, 16, 16, 16, 16, 15, 15, 11, 6, 12, 13, 14,
]
## 아이소 방 그림은 선형 필터로 줄여 그린다. 2배로 키워 두면 픽셀이 번지지 않는다
const ROOM_SCALE := 2
## 시트 밖 아이콘의 첫 번호와 파일(번호 순서)
const EXTRA_BASE := 1001
const EXTRAS: Array[String] = [
	"res://assets/items/deadRatIcon.png",
	"res://assets/items/linenShirtIcon.png",
	"res://assets/items/linenTrousersIcon.png",
]
const DEAD_RAT := EXTRA_BASE
const LINEN_SHIRT := EXTRA_BASE + 1
const LINEN_TROUSERS := EXTRA_BASE + 2

static var _sheet: Texture2D = null
static var _atlas: Dictionary[int, AtlasTexture] = {}
static var _room: Dictionary[int, Texture2D] = {}
static var _blank: Texture2D = null


## 마지막 아이콘 번호
static func count() -> int:
	var total := 0
	for length: int in ROW_LENGTHS:
		total += length
	return total


## 번호(1부터)의 시트 안 영역. 범위 밖이면 빈 영역(크기 0).
static func region_of(number: int) -> Rect2i:
	if number < 1:
		return Rect2i()
	var left := number - 1
	for row: int in range(ROW_LENGTHS.size()):
		if left < ROW_LENGTHS[row]:
			return Rect2i(left * CELL, row * CELL, CELL, CELL)
		left -= ROW_LENGTHS[row]
	return Rect2i()


static func sheet() -> Texture2D:
	if _sheet == null and ResourceLoader.exists(SHEET):
		_sheet = load(SHEET) as Texture2D
	return _sheet


## 시트 밖 아이콘 번호인가
static func is_extra(number: int) -> bool:
	return number >= EXTRA_BASE and number < EXTRA_BASE + EXTRAS.size()


## 번호의 아이콘. 범위 밖이거나 시트(낱장)를 못 읽으면 null.
static func texture_of(number: int) -> Texture2D:
	if is_extra(number):
		var path := EXTRAS[number - EXTRA_BASE]
		return load(path) as Texture2D if ResourceLoader.exists(path) else null
	if _atlas.has(number):
		return _atlas[number]
	var region := region_of(number)
	var base := sheet()
	if region.size == Vector2i.ZERO or base == null:
		return null
	var atlas := AtlasTexture.new()
	atlas.atlas = base
	atlas.region = Rect2(region)
	_atlas[number] = atlas
	return atlas


## 아이소 방에 그릴 아이콘. 칸을 nearest 로 2배 키운 그림이다.
static func room_texture_of(number: int) -> Texture2D:
	if _room.has(number):
		return _room[number]
	var cell := _cell_image(number)
	if cell == null:
		return null
	cell.resize(CELL * ROOM_SCALE, CELL * ROOM_SCALE, Image.INTERPOLATE_NEAREST)
	var texture := ImageTexture.create_from_image(cell)
	_room[number] = texture
	return texture


## 번호의 칸 그림(32x32 Image). 없으면 null
static func _cell_image(number: int) -> Image:
	if is_extra(number):
		var texture := texture_of(number)
		return texture.get_image() if texture != null else null
	var region := region_of(number)
	var base := sheet()
	if region.size == Vector2i.ZERO or base == null:
		return null
	var image := base.get_image()
	return image.get_region(region) if image != null else null


## 칸 크기의 투명 그림. 아이콘 없는 줄이 같은 자리를 비워 둘 때 쓴다.
static func blank() -> Texture2D:
	if _blank == null:
		var image := Image.create_empty(CELL, CELL, false, Image.FORMAT_RGBA8)
		_blank = ImageTexture.create_from_image(image)
	return _blank


## 글자 옆에 두는 아이콘 칸. 번호가 없으면 같은 크기의 빈 칸이라 줄이 어긋나지 않는다.
static func make_rect(number: int, edge: int = CELL) -> TextureRect:
	var rect := TextureRect.new()
	rect.custom_minimum_size = Vector2(edge, edge)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rect.texture = texture_of(number)
	return rect
