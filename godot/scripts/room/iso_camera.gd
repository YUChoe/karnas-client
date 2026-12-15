class_name IsoCamera
extends RefCounted

## 아이소 방을 화면에 놓는 배율과 오프셋.
##
## 배율은 고정이다(타일 원래 크기). 오프셋은 로컬 원점(`IsoGrid` 의 (0, 8) 칸 중심)이
## 놓이는 화면 좌표다. 자르지 않으므로 방의 어느 점이든 영역 가운데에 둘 수 있다.

const SCALE := 1.0


## 그릴 것 전체의 로컬 사각형. 바닥 마름모에 벽·엔티티 높이를 더한다.
static func content_rect() -> Rect2:
	var top := maxf(RoomPainter.WALL_HEIGHT, RoomPainter.ACTOR_HEIGHT)
	return IsoGrid.floor_rect().grow_individual(0, top, 0, RoomPainter.FRONT_HEIGHT)


static func transform(offset: Vector2) -> Transform2D:
	return Transform2D(0.0, Vector2(SCALE, SCALE), 0.0, offset)


## 로컬 점이 영역 가운데에 오는 오프셋.
static func centre_on(point: Vector2, view: Vector2) -> Vector2:
	return view * 0.5 - point * SCALE
