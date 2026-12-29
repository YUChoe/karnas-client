class_name PropBounds
extends RefCounted

## 방 사물 그림으로 그리는 고정 사물의 화면 사각형. 누름 영역과 이름표 높이가 쓴다(`RoomView`).
##
## 그림 전체 사각형(`KenneyArt.draw_rect`)은 위쪽이 거의 비어 있으므로, 알파가 `PropScales.SOLID_ALPHA` 를
## 넘는 부분(`PropScales.solid_rect`)만 남긴다. 투명한 여백과 옅은 그림자가 뒤에 선 사람이나 옆 칸을 덮지 않게 한다.
## 같은 칸 장식에 가려 자기 그림을 그리지 않는 사물(`covered`)은 그 장식의 사각형을 쓴다.

## 그림 → 불투명한 부분(원본 px). 한 번 재고 붙잡아 둔다
static var _solid: Dictionary[int, Rect2i] = {}


## 엔티티 항목(`RoomActors.build`)의 사물 그림 사각형(방 로컬 좌표). 사물 그림이 없으면 빈 사각형.
static func of_actor(actor: Dictionary) -> Rect2:
	var bounds: Variant = actor.get("bounds")
	return of_prop(bounds) if bounds is Dictionary else Rect2()


## 사물 하나(`RoomPainter.draw_prop` 이 그리는 것)의 불투명한 사각형. 그림이 없으면 빈 사각형.
static func of_prop(prop: Dictionary) -> Rect2:
	var cell: Variant = prop.get("cell")
	var texture := RoomArt.object_texture(prop)
	if texture == null or not cell is Vector2i:
		return Rect2()
	var solid := solid_of(texture)
	if solid.size == Vector2i.ZERO:
		return Rect2()
	var foot := IsoGrid.cell_to_local(cell)
	var offset: Variant = prop.get("offset")
	if offset is Vector2:
		foot += offset
	var size := texture.get_size()
	var sprite := Protocol.as_string(prop.get("sprite"))
	var full := KenneyArt.draw_rect(size, foot, false, PropScales.scale_of(sprite), PropScales.tiles_of(sprite))
	var k := full.size / size
	var left := float(solid.position.x)
	if RoomArt.is_flipped(prop):
		left = size.x - solid.position.x - solid.size.x
	return Rect2(full.position + Vector2(left, solid.position.y) * k, Vector2(solid.size) * k)


## 그림의 불투명한 부분(원본 px). 읽을 수 없으면 빈 사각형.
static func solid_of(texture: Texture2D) -> Rect2i:
	var key := texture.get_instance_id()
	if _solid.has(key):
		return _solid[key]
	var image := texture.get_image()
	var solid := PropScales.solid_rect(image) if image != null else Rect2i()
	_solid[key] = solid
	return solid
