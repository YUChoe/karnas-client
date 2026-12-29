extends TestCase

## 방 사물 크기 배율 표(`PropScales`, item 176). 그림을 실제로 재서 캐릭터 키 대비 높이가 종류 범위에 드는지 본다.

## 배율 1 은 그림을 절반으로 그린 크기이므로 2 를 넘으면 원본보다 크게 늘린다
const MAX_SCALE := 2.0
const MIN_SCALE := 0.4

static var _measured: Dictionary = {}


func _object_keys() -> Array[String]:
	var keys: Array[String] = []
	for key: String in KenneyArt.PROPS:
		if Protocol.as_string(KenneyArt.prop_entry(key).get("layer")) == KenneyArt.LAYER_OBJECT:
			keys.append(key)
	return keys


## 같은 그림을 여러 키가 쓰므로 키마다 한 번만 잰다
func _measure(key: String) -> Dictionary:
	if not _measured.has(key):
		_measured[key] = PropScales.measure(key)
	return _measured[key]


func test_object_층_사물은_모두_배율_표에_있다() -> void:
	for key: String in _object_keys():
		assert_true(PropScales.PROPS.has(key), key)
	for key: String in PropScales.PROPS:
		assert_eq(KenneyArt.prop_entry(key).get("layer"), KenneyArt.LAYER_OBJECT, key + " 는 object 층 사물이다")


func test_종류는_기준_표의_값이고_배율은_범위_안이다() -> void:
	for key: String in PropScales.PROPS:
		var kind := PropScales.kind_of(key)
		assert_true(PropScales.KINDS.has(kind), key)
		var scale := PropScales.scale_of(key)
		assert_true(scale >= MIN_SCALE and scale <= MAX_SCALE, "%s 배율 %.2f" % [key, scale])
		if kind == PropScales.KIND_EDGE:
			assert_eq(scale, 1.0, key + " 가장자리 조각은 키우지 않는다")


func test_방향_접미사와_모르는_키() -> void:
	assert_eq(PropScales.scale_of("prop/barrel_e"), PropScales.scale_of("prop/barrel"))
	assert_eq(PropScales.kind_of("prop/tree_w"), PropScales.KIND_TREE)
	assert_eq(PropScales.scale_of("prop/없는키"), 1.0)
	assert_eq(PropScales.kind_of("prop/없는키"), "")
	# 바닥·벽 층은 표에 없어 늘 1 이다
	assert_eq(PropScales.scale_of("prop/carpet_e"), 1.0)
	assert_eq(PropScales.scale_of("prop/stone_window_s"), 1.0)


func test_배율을_곱한_높이가_종류_범위에_든다() -> void:
	for key: String in PropScales.PROPS:
		var measured := _measure(key)
		assert_false(measured.is_empty(), key)
		if measured.is_empty():
			continue
		var range_: Array = PropScales.KINDS[PropScales.kind_of(key)]
		var ratio := Protocol.as_float(measured.get("ratio"))
		assert_true(ratio >= float(range_[0]) and ratio <= float(range_[1]),
			"%s 키 대비 %.2f, %s 범위 %s" % [key, ratio, PropScales.kind_of(key), range_])


func test_키운_폭은_칸을_크게_넘지_않는다() -> void:
	for key: String in PropScales.PROPS:
		if PropScales.kind_of(key) == PropScales.KIND_TREE:
			continue
		# 여러 칸을 덮는 사물(분수대)은 덮는 칸 수가 상한이다. 옆 칸이 막혀 있어 사람을 덮지 않는다
		var tiles := PropScales.tiles_of(key)
		var limit := IsoGrid.TILE_W * (PropScales.MAX_WIDTH_TILES if tiles == 1 else float(tiles))
		var width := Protocol.as_float(_measure(key).get("width")) * PropScales.scale_of(key)
		assert_true(width <= limit, "%s 폭 %.1f > %.1f" % [key, width, limit])


func test_잰_값_예시() -> void:
	# 고치기 전 캡처에서 작아 보이던 것과 커 보이던 것
	for key: String in ["prop/barrel", "prop/straw_pallet", "prop/wooden_crates", "prop/tree", "prop/stone_pillar"]:
		var measured := _measure(key)
		var before := Protocol.as_float(measured.get("height")) / PropScales.CHARACTER_PX
		assert_true(Protocol.as_float(measured.get("ratio")) > before, key + " 는 키운다")
	var tuft := _measure("prop/grass_tuft")
	assert_true(Protocol.as_float(tuft.get("ratio")) < 0.5, "풀포기는 무릎 높이로 줄인다")
	# 나무는 키의 2배를 넘는다
	assert_true(Protocol.as_float(_measure("prop/tree").get("ratio")) >= 2.0)


func test_배율을_바꿔도_발_기준점이_칸_중심에_머문다() -> void:
	var foot := Vector2(120, 80)
	# 그림 속 칸 중심: 가로 가운데, 아래에서 FOOT_ABOVE_BOTTOM(그린 크기) 위
	for texture_size: Vector2 in [Vector2(192, 384), Vector2(194, 262)]:
		for scale: float in [0.45, 1.0, 1.5, 2.0]:
			for flip: bool in [false, true]:
				var rect := KenneyArt.draw_rect(texture_size, foot, flip, scale)
				var size := Vector2(absf(rect.size.x), rect.size.y)
				assert_eq(size, texture_size * KenneyArt.DRAW_SCALE * scale)
				var anchor := rect.position + Vector2(size.x * 0.5,
					size.y - KenneyArt.FOOT_ABOVE_BOTTOM * scale)
				assert_true(anchor.is_equal_approx(foot), "%s x%.2f flip=%s → %s" % [texture_size, scale, flip, anchor])
	assert_eq(KenneyArt.draw_rect(Vector2(192, 384), foot), KenneyArt.draw_rect(Vector2(192, 384), foot, false, 1.0),
		"배율 기본값은 1")


# 여러 칸을 덮는 사물

func test_분수대만_세_칸을_덮고_나머지는_한_칸이다() -> void:
	for key: String in PropScales.PROPS:
		assert_eq(PropScales.tiles_of(key), 3 if key == "prop/fountain" else 1, key)
	assert_eq(PropScales.tiles_of("prop/없는키"), 1)
	var cells := PropScales.footprint_of("prop/fountain", Vector2i(4, 4))
	assert_eq(cells.size(), 9)
	assert_true(cells.has(Vector2i(3, 3)) and cells.has(Vector2i(5, 5)))
	assert_eq(PropScales.footprint_of("prop/fountain", Vector2i(0, 0)).size(), 4, "격자 밖은 뺀다")
	assert_eq(PropScales.footprint_of("prop/barrel", Vector2i(4, 4)), {Vector2i(4, 4): true})


func test_덮는_칸_수와_그림_폭이_맞다() -> void:
	# 굽기 도구(`tools/prop-render`)는 덮는 칸 수만큼 넓게 굽는다. 어긋나면 발 기준점이 틀어진다
	var texture := KenneyArt.texture_of(Protocol.as_string(KenneyArt.prop_entry("prop/fountain").get("ref")))
	assert_eq(texture.get_width(), 192 * PropScales.tiles_of("prop/fountain"))


func test_여러_칸_그림도_발_기준점이_칸_중심에_머문다() -> void:
	var foot := Vector2(120, 80)
	var rect := KenneyArt.draw_rect(Vector2(576, 384), foot, false, 1.0, 3)
	assert_eq(rect.size, Vector2(288, 192))
	assert_eq(rect.position + Vector2(144, 192 - KenneyArt.FOOT_ABOVE_BOTTOM * 3), foot)


func test_분수대_둘레_열여섯_칸의_앞뒤_순서() -> void:
	# 덮는 자리의 북·서 줄 너머에 선 사람은 먼저(뒤에), 남·동 줄 너머는 나중에(앞에) 그린다.
	# 북동·남서 모서리의 두 줄이 만나는 칸은 화면 옆으로 떨어져 그림과 겹치지 않는다
	var centre := Vector2i(4, 4)
	var art := PropBounds.of_prop({"sprite": "prop/fountain", "cell": centre})
	assert_true(art.has_area())
	for cy: int in range(2, 7):
		for cx: int in range(2, 7):
			var cell := Vector2i(cx, cy)
			if maxi(absi(cx - 4), absi(cy - 4)) != 2:
				continue
			var behind := cx == 2 or cy == 6
			var front := cx == 6 or cy == 2
			var foot := IsoGrid.cell_to_local(cell)
			if behind and front:
				var body := Rect2(foot - Vector2(18, 60), Vector2(36, 60))
				assert_false(art.intersects(body), "%s 는 그림과 겹치지 않는다" % cell)
			else:
				assert_eq(IsoGrid.depth(cell) < IsoGrid.depth(centre), behind, str(cell))
