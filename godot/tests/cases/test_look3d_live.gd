extends TestCase

## 만들기·바꾸기 미리보기의 실시간 3D 한 명(`Look3DLive`)과 미리보기(`LookPreview`)의 대체 그리기.

const PHOTO_STAGE := preload("res://scenes/photo/photo_stage.gd")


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


func test_얼굴은_고르는_값마다_바로_그리고_굽지_않는다() -> void:
	Look3DAssets.reload()
	if not Look3DAssets.available():
		return
	var preview := LookPreview.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(preview)
	var baker := Faces.shared(Engine.get_main_loop() as SceneTree).baker
	var before := baker.size()
	for hair: String in ["hair_short", "hair_long", "hair_bun"]:
		preview.show_figures({}, LookLayers.figure({"hair": hair}))
		assert_true(preview.face().is_baked(), "그리는 중에도 자리가 비지 않는다")
	assert_eq(baker.size(), before, "고르는 모습은 굽기에 쌓이지 않는다")
	preview.free()


func test_바꾸기는_두_얼굴이_겹치지_않고_칸_안이다() -> void:
	var preview := LookPreview.new()
	preview.compare = true
	(Engine.get_main_loop() as SceneTree).root.add_child(preview)
	preview.size = Vector2(300, 420)
	var faces: Array[Rect2] = []
	for child: Node in preview.get_children():
		if child is FaceView:
			assert_true((child as FaceView).visible)
			assert_eq((child as FaceView).focus_mode, Control.FOCUS_NONE, "고르는 차례에 끼지 않는다")
			faces.append((child as FaceView).get_rect())
	assert_eq(faces.size(), 2)
	assert_false(faces[0].intersects(faces[1]))
	for rect: Rect2 in faces:
		assert_true(Rect2(Vector2.ZERO, preview.size).encloses(rect), str(rect))
	preview.free()


func test_포토_모드의_찍기는_얼굴을_다_구울_때까지_기다린다() -> void:
	var faces := Faces.shared(Engine.get_main_loop() as SceneTree)
	var shared := faces.baker
	faces.baker = Look3DBaker.new()
	var stage := PHOTO_STAGE.new()
	var boot := Node.new()
	stage.add_child(boot)
	stage.set("_boot", boot)
	(Engine.get_main_loop() as SceneTree).root.add_child(stage)
	assert_true(Protocol.as_bool(stage.call("_drawn")))
	faces.baker.rows_of(Look3DBaker.FACE, {"key": "photo"})
	assert_false(Protocol.as_bool(stage.call("_drawn")), "얼굴을 굽는 중에는 찍지 않는다")
	stage.free()
	faces.baker.free()
	faces.baker = shared
