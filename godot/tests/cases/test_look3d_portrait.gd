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


## 앞으로 내디딘 오른발은 칸 위에서 376px 까지 내려온다(체형 둘, 맨발·장화·신발·천 감개를 구워 잰 값)
func test_온몸_초상은_발끝까지_담고_늘이지_않는다() -> void:
	assert_true(LookPortrait.FULL_REGION.end.y >= 376.0, "오른발이 잘린다")
	assert_true(LookPortrait.FULL_REGION.position.y <= 104.0, "머리가 잘린다")
	assert_true(LookPortrait.FULL_REGION.end.y <= Look3DBaker.cell_size(Look3DBaker.PORTRAIT).y)
	assert_eq(LookPortrait.FULL_REGION.size, EquipmentPanel.PORTRAIT_RECT.size)
	assert_eq(LookPortrait.BUST_REGION, Rect2(84, 86, 120, 120), "상태 창은 그대로")
