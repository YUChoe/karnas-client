extends TestCase

## 만들기·바꾸기 미리보기의 실시간 3D 한 명(`Look3DLive`)과 미리보기(`LookPreview`)의 대체 그리기.


func test_자산이_없으면_실시간_3D_를_쓰지_않는다() -> void:
	Look3DAssets.use_manifest({})
	var preview := LookPreview.new()
	preview._ready()
	preview.show_figures({}, LookLayers.figure({}))
	assert_true(not preview.is_live(), "도형으로 그린다")
	assert_eq(preview.live(), null)
	preview.free()


func test_돌리고_앞으로_되돌린다() -> void:
	var live := Look3DLive.new()
	var front := Look3DStudio.yaw_of(Look3DLive.FRONT)
	live._yaw = front
	live.turn(0.5)
	assert_true(absf(live.yaw() - wrapf(front - 0.5, -PI, PI)) < 0.0001)
	live.turn(10.0)
	assert_true(live.yaw() >= -PI and live.yaw() <= PI, "각은 -PI~PI 로 감는다")
	live.face_front()
	assert_true(absf(live.yaw() - front) < 0.0001)
	live.free()


func test_앞은_화면_남서를_본다() -> void:
	assert_eq(Look3DLive.FRONT, Look3DStudio.DIAGONALS[Look3DStudio.SOUTH_WEST])
