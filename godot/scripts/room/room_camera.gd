class_name RoomCamera
extends RefCounted

## 아이소 방 화면 위치. 내 캐릭터(몸 가운데)를 늘 영역(`RoomView` 가 지도 모서리를 빼고 준다) 가운데에 둔다.
##
## 방에 들어오거나(재접속 포함) 영역 크기가 바뀌면 바로 맞춘다. 걷는 동안은 보간한 발
## 위치에 고정하므로 걸음과 함께 부드럽게 움직인다. 걷지 않는데 내 자리가 바뀌면(서버
## 보정) `FOLLOW_SECONDS` 의 짧은 보간으로 따라간다. 방 가장자리에서도 자르지 않으므로
## 방 밖은 빈 배경이다. 내 캐릭터가 없으면 방 가운데를 둔다.

## 보간 시간 상수(초). 이 시간에 남은 거리의 약 63% 를 간다
const FOLLOW_SECONDS := 0.08
## 남은 거리가 이보다 작으면(px) 바로 맞춘다
const SNAP_PX := 0.5

## 로컬 원점의 화면 좌표
var offset := Vector2.ZERO
## 가야 할 오프셋
var target := Vector2.ZERO

## 다음 `aim` 이 보간 없이 바로 맞춘다
var _snap := true
## 가운데에 둘 로컬 점. 영역 크기가 바뀌면 다시 계산한다
var _point: Variant = null


## 새 방. 다음 `aim` 이 바로 맞춘다.
func reset() -> void:
	_snap = true
	_point = null


## 로컬 점을 가운데에 둘 목표로 정한다. 새 방이거나 `lock` 이면 바로 옮긴다.
func aim(point: Vector2, view: Vector2, lock := false) -> void:
	_point = point
	if view.x <= 0 or view.y <= 0:
		return
	target = IsoCamera.centre_on(point, view)
	if _snap or lock:
		offset = target
		_snap = false


## 영역 크기가 바뀌었다. 보간 없이 다시 맞춘다.
func resized(view: Vector2) -> void:
	if _point is Vector2:
		aim(_point, view, true)


## 목표 쪽으로 보간한다.
func advance(delta: float) -> void:
	if offset.distance_to(target) <= SNAP_PX:
		offset = target
	else:
		offset = offset.lerp(target, 1.0 - exp(-delta / FOLLOW_SECONDS))


func is_moving() -> bool:
	return offset != target


## 가운데에 둘 점. 발이 아니라 몸 가운데다.
static func body_of(foot: Vector2) -> Vector2:
	return foot - Vector2(0, RoomPainter.ACTOR_HEIGHT * 0.5)
