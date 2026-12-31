extends TestCase

## 상태 화면·장비 판의 내 초상(owner item 137): 초상 굽기 묶음, 내 모습(서버 `gear_look` 의 장비 가림), 자산 없을 때 도형.


func before_each() -> void:
	Look3DAssets.use_manifest({})


func test_초상은_정면과_남서_사이_한_장을_2배로() -> void:
	assert_eq(Look3DBaker.angle_of(Look3DBaker.PORTRAIT, 0), 112.5)
	assert_eq(Look3DBaker.cell_size(Look3DBaker.PORTRAIT), Vector2i(288, 384))
	assert_eq(Look3DBaker.column_count(Look3DBaker.PORTRAIT), 1)
	assert_eq(Look3DBaker.angle_of(Look3DBaker.ROOM, 1), Look3DStudio.DIAGONALS[Look3DStudio.SOUTH_WEST], "다른 묶음은 대각선")


func test_내_모습은_서버가_보낸_gear_look_으로_가린다() -> void:
	var player := {"id": "me", "display_name": "하얀서리", "look": {"torso": "torso_tunic"}, "gear_look": {"chest": "metal"}}
	var figure := LookLayers.self_figure(player)
	assert_eq(figure.get("torso"), "torso_tunic")
	assert_eq(Protocol.as_dict(figure.get("gear")).get("torso"), LookLayers.GEAR_COLOURS[LookLayers.METAL])
	assert_eq(LookLayers.self_figure({"id": "me"}), {}, "외형이 없으면 빈 모습")


func test_자산이_없으면_도형으로_그린다() -> void:
	var portrait := LookPortrait.new()
	portrait.set_figure(LookLayers.figure({}))
	assert_true(not portrait.is_baked())
	portrait.free()


func test_얼굴은_256_한_장이다() -> void:
	assert_eq(Look3DBaker.cell_size(Look3DBaker.FACE), Vector2i(256, 256))
	assert_eq(Look3DBaker.column_count(Look3DBaker.FACE), 1)
	assert_eq(Look3DBaker.columns_of(Look3DBaker.FACE, "idle"), Vector2i(0, 1))


func test_얼굴_굽기에만_목_살갗을_깔고_머리와_옷깃을_민다() -> void:
	Look3DAssets.reload()
	var spec := Look3DParts.resolve(LookLayers.figure({"body": "body_1", "hair": "hair_buzz"}))
	var far := Look3DCharacter.build(spec)
	var near := Look3DCharacter.build(spec, true)
	var count := func(character: Look3DCharacter) -> int:
		return character.find_children("*", "MeshInstance3D", true, false).size()
	assert_eq(int(count.call(near)), int(count.call(far)) + 1, "목·가슴 살갗 하나")
	for node: Node in near.find_children("*", "MeshInstance3D", true, false):
		assert_eq((node as MeshInstance3D).custom_aabb, Look3DCharacter.BOUNDS, "다른 인물의 자세로 잰 범위에 잘리지 않는다")
	far.free()
	near.free()


func test_모습이_바뀌면_앞_얼굴을_지운다() -> void:
	var face := FaceView.new(128.0)
	face._texture = PlaceholderTexture2D.new()
	face.set_figure(LookLayers.figure({}))
	assert_true(not face.is_baked(), "다른 모습의 그림이 남지 않는다")
	face._texture = PlaceholderTexture2D.new()
	face.set_figure(LookLayers.figure({}))
	assert_true(face.is_baked(), "같은 모습이면 그대로")
	face.set_figure(LookLayers.figure({}, {"chest": "metal"}))
	assert_true(not face.is_baked(), "갑옷을 입으면 다시")
	assert_eq(face.custom_minimum_size, Vector2(128, 128), "그림이 없어도 자리는 같다")
	face.free()


## 앞으로 내디딘 오른발은 칸 위에서 376px 까지 내려온다(체형 둘, 맨발·장화·신발·천 감개를 구워 잰 값)
func test_온몸_초상은_발끝까지_담고_늘이지_않는다() -> void:
	assert_true(LookPortrait.FULL_REGION.end.y >= 376.0, "오른발이 잘린다")
	assert_true(LookPortrait.FULL_REGION.position.y <= 104.0, "머리가 잘린다")
	assert_true(LookPortrait.FULL_REGION.end.y <= Look3DBaker.cell_size(Look3DBaker.PORTRAIT).y)
	assert_eq(LookPortrait.FULL_REGION.size, EquipmentPanel.PORTRAIT_RECT.size)
