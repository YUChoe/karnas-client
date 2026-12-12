extends TestCase

## 외형 도형 텍스처 캐시(`FigureCache`). 구운 그림이 잘리지 않는지, 굽지 않는 경우가 바로 그리기로 가는지 본다.


## 머리·수염 윤곽 전부와 몸·팔·다리의 가장 넓은 자리가 굽는 상자 안에 든다(선 두께 여유 1px)
func test_굽는_상자가_모든_모양을_덮는다() -> void:
	var box := FigureCache.BOX.grow(-1.0)
	for id: String in Looks.values("hair"):
		for shape: PackedVector2Array in LookShapes.hair_polygons(id):
			for point: Vector2 in shape:
				assert_true(box.has_point(point), "%s %s" % [id, point])
	for id: String in Looks.values("beard"):
		for shape: PackedVector2Array in LookShapes.beard_polygons(id):
			for point: Vector2 in shape:
				assert_true(box.has_point(point), "%s %s" % [id, point])
	# 팔(부푼 소매 포함) 바깥, 주름 치마 아랫단, 쉬는 다리, 뒤 머리
	for point: Vector2 in [Vector2(-18.3, -33), Vector2(18.3, -17), Vector2(16, -3), Vector2(-15, 0),
			Vector2(12, -26), Vector2(0, 0)]:
		assert_true(box.has_point(point), "%s" % point)


func test_트리_밖이나_반투명이면_굽지_않는다() -> void:
	var cache := FigureCache.new()
	var figure := LookLayers.figure({})
	assert_eq(cache._texture(figure, false, Color.WHITE, true, 1.0), null, "트리 밖")
	assert_eq(cache._texture(figure, false, Color(1, 1, 1, 0.4), true, 2.0), null, "반투명")
	assert_eq(cache.size(), 0)
	cache.free()
