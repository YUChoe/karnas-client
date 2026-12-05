extends TestCase

## 야외 바닥(Kenney Isometric Landscape)과 자연물(OpenGameArt CC0) 등록, 한 방향 그림의 반전.

## 서버 자동 꾸미기와 맞춘 야외 사물 키(이름 고정)
const OUTDOOR_KEYS: Array[String] = [
	"prop/tree", "prop/bush", "prop/grass_tuft", "prop/rock", "prop/shrub", "prop/crystal",
]
## 야외 바닥 값 → 타일
const OUTDOOR_FLOORS := {
	"grassland": "landscape/grass", "pasture": "landscape/grass", "hedge": "landscape/grass",
	"forest": "landscape/grass", "wilderness": "landscape/grass", "field": "landscape/sand",
	"coast": "landscape/sand", "town": "landscape/sand", "road": "landscape/dirt",
	"trail": "landscape/dirt", "water": "landscape/water",
}


static func _layout_prop(sprite: String, cell: Array) -> Dictionary:
	var layout := RoomLayout.parse({
		"version": 1, "size": [9, 9], "floor": "grassland",
		"walls": {"style": "none", "front": "none"},
		"exits": {}, "blocked": [], "passage": null, "entry": [4, 4],
		"props": [{"id": "p", "sprite": sprite, "cell": cell, "blocks": true}],
	})
	return layout.props[0]


# 새 키

func test_야외_사물_키는_한_방향_그림이_있고_object_층이다() -> void:
	for key: String in OUTDOOR_KEYS:
		var entry := KenneyArt.prop_entry(key)
		assert_false(entry.is_empty(), key)
		assert_eq(entry.get("layer"), KenneyArt.LAYER_OBJECT, key)
		assert_true(Protocol.as_bool(Protocol.as_dict(KenneyArt.PROPS[key]).get("mirror")), key)
		var ref := Protocol.as_string(entry.get("ref"))
		assert_true(KenneyArt.texture_of(ref) != null, key)
		# 방향 파일이 없어 어느 방향이든 S 그림이다
		for dir: String in ["n", "e", "s", "w"]:
			assert_true(KenneyArt.path_of(ref, dir).ends_with("_S.png"), key + dir)


func test_방향_접미사가_붙어도_같은_그림을_찾는다() -> void:
	for key: String in OUTDOOR_KEYS:
		for dir: String in ["e", "w"]:
			var entry := KenneyArt.prop_entry("%s_%s" % [key, dir])
			assert_eq(entry.get("ref"), KenneyArt.prop_entry(key).get("ref"), key + dir)
			assert_eq(entry.get("dir"), dir)


func test_야외_사물은_깊이_정렬에_들어간다() -> void:
	for key: String in OUTDOOR_KEYS:
		var prop := _layout_prop(key, [3, 3])
		assert_false(RoomArt.is_separate_layer(prop), key)
		assert_true(RoomArt.object_texture(prop) != null, key)


func test_그림_규격은_칸_폭_이상이고_발이_아래_가운데다() -> void:
	for key: String in OUTDOOR_KEYS:
		var texture := KenneyArt.texture_of(Protocol.as_string(KenneyArt.prop_entry(key).get("ref")))
		var size := texture.get_size()
		assert_true(size.x >= 192.0, key)
		assert_eq(int(size.x) % 2, 0, key + " 폭이 짝수라 가운데가 정수 픽셀이다")


# 반전

func test_e_는_원본이고_w_는_반전이다() -> void:
	for key: String in OUTDOOR_KEYS:
		for cell: Vector2i in [Vector2i(0, 0), Vector2i(3, 5), Vector2i(8, 8)]:
			assert_false(KenneyArt.is_flipped(key + "_e", cell), key)
			assert_true(KenneyArt.is_flipped(key + "_w", cell), key)


func test_접미사가_없으면_칸_좌표로_정해지고_양쪽이_다_나온다() -> void:
	var flipped := 0
	for cy: int in range(IsoGrid.SIZE):
		for cx: int in range(IsoGrid.SIZE):
			var cell := Vector2i(cx, cy)
			var value := KenneyArt.is_flipped("prop/tree", cell)
			assert_eq(KenneyArt.is_flipped("prop/tree", cell), value, "같은 칸은 늘 같다")
			assert_eq(KenneyArt.is_flipped("prop/rock_s", cell), value, "n·s 접미사도 칸 좌표다")
			if value:
				flipped += 1
	assert_true(flipped > 20 and flipped < 61, "반전 %d/81 이 한쪽으로 치우치지 않는다" % flipped)


func test_미니어처_그림은_반전하지_않는다() -> void:
	for sprite: String in ["prop/barrel", "prop/barrel_w", "prop/bookcase_e", "prop/carpet_end_w"]:
		for cell: Vector2i in [Vector2i(0, 0), Vector2i(1, 2), Vector2i(5, 3)]:
			assert_false(KenneyArt.is_flipped(sprite, cell), sprite)
	assert_false(KenneyArt.is_flipped("prop/없는키_w", Vector2i(1, 1)))


func test_RoomArt_는_레이아웃_사물의_칸으로_반전을_정한다() -> void:
	assert_true(RoomArt.is_flipped(_layout_prop("prop/bush_w", [2, 2])))
	assert_false(RoomArt.is_flipped(_layout_prop("prop/bush_e", [2, 2])))
	for cell: Array in [[1, 1], [2, 5], [6, 3]]:
		assert_eq(RoomArt.is_flipped(_layout_prop("prop/bush", cell)),
			KenneyArt.is_flipped("prop/bush", Vector2i(cell[0], cell[1])))
	assert_false(RoomArt.is_flipped({"sprite": "prop/bush_w"}), "칸이 없으면 반전하지 않는다")


# 바닥

func test_야외_바닥_값은_Landscape_타일이다() -> void:
	for key: String in OUTDOOR_FLOORS:
		assert_eq(KenneyArt.floor_ref(key), OUTDOOR_FLOORS[key], key)
		var texture := KenneyArt.texture_of(KenneyArt.floor_ref(key))
		assert_true(texture != null, key)
		assert_eq(texture.get_size(), Vector2(192, 96), key + " 윗면 마름모만 담는다")


func test_바닥_tint_는_값마다_다르고_없으면_흰색이다() -> void:
	assert_eq(KenneyArt.floor_tint("grassland"), Color.WHITE)
	assert_eq(KenneyArt.floor_tint("building"), Color.WHITE)
	assert_eq(KenneyArt.floor_tint("없는값"), Color.WHITE)
	assert_eq(KenneyArt.floor_tint("forest"), Color.html("8ccca6"))
	assert_true(KenneyArt.floor_tint("wilderness") != KenneyArt.floor_tint("grassland"))
	assert_true(KenneyArt.floor_tint("field") != KenneyArt.floor_tint("coast"))
	assert_true(KenneyArt.floor_tint("road") != KenneyArt.floor_tint("trail"))
	for key: String in KenneyArt.FLOORS:
		var tint := Protocol.as_string(Protocol.as_dict(KenneyArt.FLOORS[key]).get("tint"))
		assert_true(tint.is_empty() or Color.html_is_valid(tint), key)


func test_미니어처_그림_크기는_그대로_96x192_로_그린다() -> void:
	var texture := KenneyArt.texture_of("dungeon/barrel")
	assert_eq(texture.get_size() * KenneyArt.DRAW_SCALE, Vector2(96, 192))
	assert_eq(KenneyArt.FOOT_ABOVE_BOTTOM, 24.0, "원본 (128, 448) 이 칸 중심")


func test_반전은_같은_자리에서_폭만_음수다() -> void:
	# Godot 는 폭이 음수면 위치를 그대로 두고 좌우만 뒤집는다. 위치를 옮기면 폭만큼 밀린다
	var foot := Vector2(100, 50)
	for key: String in OUTDOOR_KEYS:
		var size := KenneyArt.texture_of(
			Protocol.as_string(KenneyArt.prop_entry(key).get("ref"))).get_size()
		var plain := KenneyArt.draw_rect(size, foot, false)
		var flipped := KenneyArt.draw_rect(size, foot, true)
		assert_eq(flipped.position, plain.position, key)
		assert_eq(flipped.size, Vector2(-plain.size.x, plain.size.y), key)
		# 원본의 가운데가 칸 중심이라 반전도 칸 중심에 온다
		assert_eq(plain.get_center().x, foot.x, key)
	var barrel := KenneyArt.draw_rect(Vector2(192, 384), foot)
	assert_eq(barrel, Rect2(foot - Vector2(48, 168), Vector2(96, 192)), "미니어처는 전과 같다")


func test_그림의_발이_칸_중심에_온다() -> void:
	# 불투명한 부분의 아래 끝이 칸 중심(아래에서 48) 바로 아래이고, 가로 가운데가 그림 가운데다.
	# 시트의 옅은 픽셀이나 바위 더미의 작은 조각에 기준점이 끌려가면 칸 밖으로 밀린다
	for key: String in OUTDOOR_KEYS:
		var texture := KenneyArt.texture_of(Protocol.as_string(KenneyArt.prop_entry(key).get("ref")))
		var image := texture.get_image()
		assert_true(image != null, key)
		if image == null:
			continue
		if image.is_compressed():
			image.decompress()
		var used := _solid_rect(image)
		var centre_y := image.get_height() - 48
		assert_true(used.end.y >= centre_y and used.end.y <= centre_y + 12,
			"%s 아래 끝 %d, 칸 중심 %d" % [key, used.end.y, centre_y])
		# 나무는 줄기에 맞추므로 수관이 조금 기울 수 있다
		var slack := 10.0 if key == "prop/tree" else 2.0
		assert_true(absf(used.get_center().x - image.get_width() * 0.5) <= slack,
			"%s 가로 가운데 %.1f, 그림 가운데 %.1f" % [key, used.get_center().x, image.get_width() * 0.5])


## 알파가 32 를 넘는(눈에 보이는) 픽셀의 범위. `get_used_rect` 는 알파 1 도 넣는다
static func _solid_rect(image: Image) -> Rect2i:
	var low := Vector2i(image.get_width(), image.get_height())
	var high := Vector2i(-1, -1)
	for y: int in range(image.get_height()):
		for x: int in range(image.get_width()):
			if image.get_pixel(x, y).a8 > 32:
				low = Vector2i(mini(low.x, x), mini(low.y, y))
				high = Vector2i(maxi(high.x, x), maxi(high.y, y))
	return Rect2i(low, high - low + Vector2i.ONE)
