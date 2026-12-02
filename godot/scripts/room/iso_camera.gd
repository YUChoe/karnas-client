class_name IsoCamera
extends RefCounted

## 아이소 방을 화면에 놓는 배율과 끌기 오프셋.
##
## 배율은 고정이고(타일 원래 크기) 방이 영역보다 크면 끌어서 옮긴다. 오프셋은
## 로컬 원점(`IsoGrid` 의 (0, 8) 칸 중심)이 놓이는 화면 좌표다. 방이 영역보다
## 작은 축은 가운데에 두고, 큰 축은 가장자리가 영역 안쪽으로 `SLACK` 이상
## 들어오지 않게 막는다.

const SCALE := 1.0
## 방 가장자리 밖으로 더 끌 수 있는 여유(px)
const SLACK := 24.0


## 그릴 것 전체의 로컬 사각형. 바닥 마름모에 벽·엔티티 높이를 더한다.
static func content_rect() -> Rect2:
	var top := maxf(RoomPainter.WALL_HEIGHT, RoomPainter.ACTOR_HEIGHT)
	return IsoGrid.floor_rect().grow_individual(0, top, 0, RoomPainter.FRONT_HEIGHT)


static func transform(offset: Vector2) -> Transform2D:
	return Transform2D(0.0, Vector2(SCALE, SCALE), 0.0, offset)


## 오프셋을 허용 범위로 자른다.
static func clamp_offset(offset: Vector2, view: Vector2) -> Vector2:
	var content := content_rect()
	return Vector2(
		_clamp_axis(offset.x, view.x, content.position.x, content.size.x),
		_clamp_axis(offset.y, view.y, content.position.y, content.size.y))


## 로컬 점이 영역 가운데에 오는 오프셋(자른 값).
static func centre_on(point: Vector2, view: Vector2) -> Vector2:
	return clamp_offset(view * 0.5 - point * SCALE, view)


## 로컬 점이 영역 가장자리에서 `margin` 안쪽에 보이는가.
static func shows(point: Vector2, offset: Vector2, view: Vector2, margin: float) -> bool:
	var screen := transform(offset) * point
	return Rect2(Vector2.ZERO, view).grow(-margin).has_point(screen)


static func _clamp_axis(value: float, view: float, start: float, length: float) -> float:
	var scaled := length * SCALE
	if scaled <= view:
		return (view - scaled) * 0.5 - start * SCALE
	var lowest := view - (start + length) * SCALE - SLACK
	var highest := -start * SCALE + SLACK
	return clampf(value, lowest, highest)
