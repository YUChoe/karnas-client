class_name RoomCamera
extends RefCounted

## 아이소 방 화면 위치(끌기 오프셋)와 내 캐릭터 맞추기.
##
## 방에 들어오면 내 칸을 가운데에 둔다. 걷는 동안(`following`)은 보간한 내 위치를
## 늘 가운데에 고정한다. 끌면 따라가기를 멈추고, 내 다음 걸음이 오면 다시 따라간다.
## 걷지 않을 때 내 칸이 바뀌어 영역 밖이면 그 칸을 가운데로 맞춘다.

## 내 칸이 영역 가장자리에서 이만큼 안쪽에 없으면 다시 맞춘다
const SELF_MARGIN := 32.0

## 로컬 원점의 화면 좌표
var offset := Vector2.ZERO
## 내 걸음을 따라 가운데에 고정하는 중
var following := false

## 이 방에서 아직 내 칸에 맞추지 않았다
var _needs_centre := false
## 마지막으로 맞춘 내 칸. 바뀌었을 때만 화면 밖인지 본다
var _last_self: Variant = null


## 새 방. 다음 `settle` 이 내 칸을 가운데에 둔다.
func reset() -> void:
	_needs_centre = true
	_last_self = null
	following = false


## 방에 들어왔거나 내 칸이 바뀌어 영역 밖이면 내 칸을 가운데로. 칸이 없으면 방 가운데.
func settle(self_cell: Variant, view: Vector2) -> void:
	if view.x <= 0 or view.y <= 0:
		return
	var moved: bool = self_cell != _last_self
	_last_self = self_cell
	if self_cell is Vector2i:
		var cell: Vector2i = self_cell
		var body := RoomCamera.body_of(IsoGrid.cell_to_local(cell))
		if _needs_centre or (moved and not following
				and not IsoCamera.shows(body, offset, view, SELF_MARGIN)):
			offset = IsoCamera.centre_on(body, view)
	elif _needs_centre:
		offset = IsoCamera.centre_on(IsoCamera.content_rect().get_center(), view)
	_needs_centre = false


## 걷는 동안 내 발 위치(보간)를 가운데에 둔다.
func follow(foot: Vector2, view: Vector2) -> void:
	if following and view.x > 0 and view.y > 0:
		offset = IsoCamera.centre_on(RoomCamera.body_of(foot), view)


func resized(self_cell: Variant, view: Vector2) -> void:
	if _needs_centre:
		settle(self_cell, view)
	offset = IsoCamera.clamp_offset(offset, view)


## 끌었다. 따라가기를 멈춘다.
func drag(to: Vector2, view: Vector2) -> void:
	following = false
	offset = IsoCamera.clamp_offset(to, view)


## 가운데에 둘 점. 발이 아니라 몸 가운데다.
static func body_of(foot: Vector2) -> Vector2:
	return foot - Vector2(0, RoomPainter.ACTOR_HEIGHT * 0.5)
