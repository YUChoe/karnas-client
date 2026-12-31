extends TestCase

## Kenney 그림 등록표(`KenneyArt`)와 벽 조각 세트(`WallSets`). 그림 그리기는 캡처로 본다.

const TOP := 8
const MINIATURE_PACKS: Array[String] = ["library", "farm", "dungeon", "kenney3d", "polyhaven", "kaykit", "oga3d", "avramania", "foolsfoundry", "quaternius", "shapes", "ruin"]


static func layout(style: String, floor_key: String = "building", front: String = "low",
		exits: Dictionary = {}, props: Array = []) -> RoomLayout:
	var doc := {
		"version": 1, "size": [9, 9], "floor": floor_key,
		"walls": {"style": style, "front": front},
		"exits": exits, "blocked": [], "passage": null, "entry": [4, 4],
		"props": props,
	}
	return RoomLayout.parse(doc)


static func _prop(sprite: String, cell: Array) -> Dictionary:
	return {"id": "p", "sprite": sprite, "cell": cell, "blocks": false}


func _refs() -> Array[String]:
	var refs: Array[String] = []
	for table: Dictionary in [KenneyArt.PROPS, KenneyArt.FLOORS]:
		for key: String in table:
			refs.append(Protocol.as_string(Protocol.as_dict(table[key]).get("ref")))
	for style: String in WallSets.SETS:
		refs.append_array(WallSets.refs_of(style))
	return refs


func _pieces(value: Variant) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for piece: Variant in Protocol.as_array(value):
		result.append(Protocol.as_dict(piece))
	return result


func _find(pieces: Array[Dictionary], cell: Vector2i, edge: String) -> Dictionary:
	for piece: Dictionary in pieces:
		if piece.get("cell") == cell and piece.get("edge") == edge:
			return piece
	return {}


# 등록표

func test_등록표의_모든_그림_파일이_있고_미니어처는_네_방향이다() -> void:
	for ref: String in _refs():
		var parts := ref.split("/")
		assert_eq(parts.size(), 2, ref)
		# 동굴의 바위는 변마다 한 방향만 굽는다(`test_kobold_den_art` 가 본다)
		if ref.begins_with(RockWalls.PACK + "rock"):
			continue
		assert_false(KenneyArt.pack_dir(parts[0]).is_empty(), ref)
		# 미니어처 팩은 네 방향, 야외 팩은 한 방향(S)뿐이다
		var letters := ["N", "E", "S", "W"] if MINIATURE_PACKS.has(parts[0]) else ["S"]
		for letter: String in letters:
			var path := "%s%s_%s.png" % [KenneyArt.pack_dir(parts[0]), parts[1], letter]
			assert_true(FileAccess.file_exists(path), path)


## 3D 모델을 구운 팩(`tools/prop-render`)은 그림자 받이 바닥의 옅은 알파가 그림 끝에 남지 않아야 한다.
## 남으면 방 화면에서 그림 둘레에 옅은 네모가 보인다
const RENDERED_PACKS: Array[String] = ["kenney3d", "polyhaven", "kaykit", "oga3d", "avramania", "foolsfoundry", "quaternius", "shapes"]


func test_구운_그림의_네_가장자리_알파는_0_이다() -> void:
	for ref: String in _refs():
		var parts := ref.split("/")
		if not RENDERED_PACKS.has(parts[0]):
			continue
		for letter: String in ["N", "E", "S", "W"]:
			var path := "%s%s_%s.png" % [KenneyArt.pack_dir(parts[0]), parts[1], letter]
			var texture := load(path) as Texture2D
			var image := texture.get_image()
			if image.is_compressed():
				image.decompress()
			var w := image.get_width()
			var h := image.get_height()
			var worst := 0.0
			for x: int in range(w):
				worst = maxf(worst, maxf(image.get_pixel(x, 0).a, image.get_pixel(x, h - 1).a))
			for y: int in range(h):
				worst = maxf(worst, maxf(image.get_pixel(0, y).a, image.get_pixel(w - 1, y).a))
			assert_eq(worst, 0.0, path)


func test_사물_키는_sprite_키_형식이다() -> void:
	for key: String in KenneyArt.PROPS:
		assert_true(EntitySprites.is_valid_key(key), key)
		assert_true(key.begins_with("prop/"), key)
		assert_eq(KenneyArt.split_key(key).get("key"), key, "등록 키는 방향 접미사로 끝나지 않는다")


func test_등록표_사물과_바닥의_층은_알려진_값이다() -> void:
	var layers := [KenneyArt.LAYER_FLOOR, KenneyArt.LAYER_OBJECT, KenneyArt.LAYER_WALL]
	for key: String in KenneyArt.PROPS:
		var entry := KenneyArt.prop_entry(key)
		assert_true(layers.has(entry.get("layer")), key)


# 방향 접미사

func test_방향_접미사를_읽는다() -> void:
	for dir: String in ["n", "e", "s", "w"]:
		var parts := KenneyArt.split_key("prop/bookcase_" + dir)
		assert_eq(parts.get("key"), "prop/bookcase")
		assert_eq(parts.get("dir"), dir)


func test_접미사가_없으면_s_다() -> void:
	assert_eq(KenneyArt.split_key("prop/shelf"), {"key": "prop/shelf", "dir": "s"})
	assert_eq(KenneyArt.prop_entry("prop/shelf").get("dir"), "s")


func test_한_글자_조각이_아닌_이름은_방향이_없다() -> void:
	assert_eq(KenneyArt.split_key("prop/carpet_end"), {"key": "prop/carpet_end", "dir": "s"})
	assert_eq(KenneyArt.split_key("prop/carpet_end_w"), {"key": "prop/carpet_end", "dir": "w"})
	assert_eq(KenneyArt.split_key("prop/hay_bales").get("dir"), "s")
	assert_eq(KenneyArt.split_key("prop/carpet_small_e").get("key"), "prop/carpet_small")


func test_방향_파일이_없으면_S_파일이다() -> void:
	assert_true(KenneyArt.path_of("library/bookcaseBooks", "e").ends_with("bookcaseBooks_E.png"))
	assert_true(KenneyArt.path_of("library/bookcaseBooks", "x").ends_with("bookcaseBooks_S.png"))
	assert_eq(KenneyArt.path_of("library/없는그림", "e"), "")


# fallback

func test_등록표에_없으면_빈_정보다() -> void:
	assert_eq(KenneyArt.prop_entry("prop/없는사물"), {})
	assert_eq(KenneyArt.prop_entry("prop/없는사물_e"), {})
	assert_eq(KenneyArt.floor_ref("cliff"), "")
	assert_eq(KenneyArt.floor_ref("unknown"), "")
	assert_eq(KenneyArt.texture_of("library/없는그림"), null)
	assert_eq(KenneyArt.path_of("없는팩/그림", "s"), "")
	assert_eq(RoomArt.object_texture(_prop("prop/없는사물", [1, 1])), null)
	assert_false(RoomArt.is_separate_layer(_prop("prop/없는사물", [1, 1])))


func test_등록표에_없는_벽은_세트가_없다() -> void:
	assert_eq(WallSets.back_pieces(layout("none")), null)
	assert_eq(WallSets.front_pieces(layout("granite")), null)
	assert_false(WallSets.has_set("granite"))


func test_바닥_값_대응() -> void:
	assert_eq(KenneyArt.floor_ref("farmland"), "farm/dirtFarmland")
	assert_eq(KenneyArt.floor_ref("stable"), "farm/dirt")
	assert_eq(KenneyArt.floor_ref("planks"), "farm/planks")
	assert_eq(KenneyArt.floor_ref("planks_old"), "farm/planksOld")
	assert_eq(KenneyArt.floor_ref("dirt"), "farm/dirt")


# 층

func test_floor_층은_깊이_정렬_밖이다() -> void:
	var carpet := _prop("prop/carpet_e", [4, 4])
	assert_true(RoomArt.is_separate_layer(carpet))
	assert_eq(RoomArt.object_texture(carpet), null, "깊이 정렬용 그림이 아니다")
	assert_true(RoomArt.is_separate_layer(_prop("prop/dug_soil", [2, 2])))
	assert_true(RoomArt.is_separate_layer(_prop("prop/wall_window_s", [2, TOP])))


func test_object_층은_깊이_정렬에_들어간다() -> void:
	var chair := _prop("prop/chair_w", [3, 3])
	assert_false(RoomArt.is_separate_layer(chair))
	assert_true(RoomArt.object_texture(chair) != null)


# 판자 벽

func test_wood_벽은_북_서_줄에_조각을_놓고_모서리에_기둥을_겹친다() -> void:
	var pieces := _pieces(WallSets.back_pieces(layout("wood")))
	assert_eq(pieces.size(), 19, "9 + 9 + 모서리 기둥")
	assert_eq(_find(pieces, Vector2i(4, TOP), "n").get("ref"), "farm/woodWall")
	assert_eq(_find(pieces, Vector2i(4, TOP), "n").get("dir"), "s")
	assert_eq(_find(pieces, Vector2i(0, 3), "w").get("ref"), "farm/woodWall")
	assert_eq(_find(pieces, Vector2i(0, 3), "w").get("dir"), "e")
	var last := pieces[pieces.size() - 1]
	assert_eq(last.get("ref"), "farm/woodWallCorner", "기둥이 마지막이라 위에 그려진다")
	assert_eq(last.get("cell"), Vector2i(0, TOP))
	assert_eq(_find(pieces, Vector2i(0, TOP), "w").get("ref"), "farm/woodWall")


func test_wood_벽의_출구_칸은_문이고_마구간_바닥이면_대문이다() -> void:
	var exits := {"north": [4, 8], "west": [0, 4]}
	var pieces := _pieces(WallSets.back_pieces(layout("wood", "planks", "low", exits)))
	assert_eq(_find(pieces, Vector2i(4, TOP), "n").get("ref"), "farm/woodWallDoorway")
	assert_eq(_find(pieces, Vector2i(0, 4), "w").get("ref"), "farm/woodWallDoorway")
	pieces = _pieces(WallSets.back_pieces(layout("wood", "dirt", "low", exits)))
	assert_eq(_find(pieces, Vector2i(4, TOP), "n").get("ref"), "farm/woodWallGateway")


func test_wood_앞벽은_낮은_울타리이고_출구_칸은_비운다() -> void:
	var exits := {"south": [4, 0], "east": [8, 4]}
	for front: String in ["low", "full"]:
		var pieces := _pieces(WallSets.front_pieces(layout("wood", "planks", front, exits)))
		assert_eq(pieces.size(), 16, "18 - 출구 둘")
		assert_eq(_find(pieces, Vector2i(2, 0), "s").get("ref"), "farm/fenceLow")
		assert_eq(_find(pieces, Vector2i(4, 0), "s"), {})
		assert_eq(_find(pieces, Vector2i(8, 4), "e"), {})
		assert_eq(_find(pieces, Vector2i(8, 6), "e").get("ref"), "farm/fenceLow")
	assert_eq(WallSets.front_pieces(layout("wood", "planks", "none")), null)


func test_벽_층_사물은_같은_칸_벽_조각을_대신한다() -> void:
	var props := [_prop("prop/wall_window_s", [2, TOP]), _prop("prop/wall_hole_e", [0, 6]),
		_prop("prop/wall_support_s", [5, 5])]
	var l := layout("wood", "planks", "low", {}, props)
	var pieces := _pieces(WallSets.back_pieces(l))
	assert_eq(_find(pieces, Vector2i(2, TOP), "n").get("ref"), "farm/woodWallWindow")
	assert_eq(_find(pieces, Vector2i(0, 6), "w").get("ref"), "farm/woodWallHole")
	assert_eq(_find(pieces, Vector2i(3, TOP), "n").get("ref"), "farm/woodWall")
	# 벽 줄이 아닌 칸의 것은 대신할 조각이 없어 따로 그린다. 세트가 없으면 전부 따로다
	assert_eq(WallSets.extra_wall_props(l, true).size(), 1)
	assert_eq(WallSets.extra_wall_props(layout("granite", "planks", "low", {}, props), false).size(), 3)


func test_벽_새김은_벽_조각을_두고_그_위에_겹친다() -> void:
	var l := layout("wood", "planks", "low", {}, [_prop("prop/wall_carving_e", [0, 5])])
	assert_eq(_find(_pieces(WallSets.back_pieces(l)), Vector2i(0, 5), "w").get("ref"), "farm/woodWall")
	var extras := WallSets.extra_wall_props(l, true)
	assert_eq(extras.size(), 1)
	assert_eq(extras[0].get("dir"), "e")
	assert_eq(extras[0].get("tiles"), 2)


func test_여러_칸_폭의_그림은_적은_칸_수와_그림_폭이_맞는다() -> void:
	for key: String in ["prop/wall_carving", "prop/water_pool", "prop/cave_pool"]:
		var entry := KenneyArt.prop_entry(key)
		var texture := KenneyArt.texture_of(entry.get("ref"), "s")
		assert_eq(texture.get_width(), 192 * Protocol.as_int(entry.get("tiles")), key)
	assert_eq(KenneyArt.prop_entry("prop/water_pool").get("layer"), KenneyArt.LAYER_FLOOR)
	assert_eq(KenneyArt.prop_entry("prop/water_puddle").get("tiles"), 1)


func test_wood_old_는_구멍_난_벽을_섞는다() -> void:
	var refs: Array[String] = []
	for piece: Dictionary in _pieces(WallSets.back_pieces(layout("wood_old"))):
		var ref := Protocol.as_string(piece.get("ref"))
		if not refs.has(ref):
			refs.append(ref)
	assert_true(refs.has("farm/woodWallHole"))
	assert_true(refs.has("farm/woodWall"))


func test_fence_는_네_면_모두_울타리이고_출구만_비운다() -> void:
	var l := layout("fence", "farmland", "low", {"north": [4, 8], "west": [0, 4]})
	var back := _pieces(WallSets.back_pieces(l))
	assert_eq(back.size(), 16)
	assert_eq(_find(back, Vector2i(4, TOP), "n"), {})
	assert_eq(_find(back, Vector2i(2, TOP), "n").get("ref"), "farm/fenceLow")
	assert_eq(_pieces(WallSets.front_pieces(l)).size(), 18)


# 서재 벽

func test_sandstone_books_모서리_칸은_돌_모서리_조각이_책장_위에_선다() -> void:
	var l := layout("sandstone_books", "archive", "low", {"west": [0, 4], "north": [6, 8]})
	assert_false(WallSets.code_corner(l))
	var pieces := _pieces(WallSets.back_pieces(l))
	assert_eq(_find(pieces, Vector2i(0, TOP), "w").get("ref"), "library/wallBooks")
	assert_eq(_find(pieces, Vector2i(1, TOP), "n").get("ref"), "library/wallBooks")
	assert_eq(_find(pieces, Vector2i(0, TOP - 1), "w").get("ref"), "library/wallBooks")
	assert_eq(pieces.size(), 19, "18 + 모서리 기둥(마지막이라 위에 그려진다)")
	assert_eq(pieces[pieces.size() - 1].get("ref"), "dungeon/stoneWallCorner")
	assert_eq(_find(pieces, Vector2i(6, TOP), "n").get("ref"), "library/wallDoorway")
	assert_eq(_find(pieces, Vector2i(0, 4), "w").get("ref"), "library/wallDoorway")
	assert_eq(WallSets.front_pieces(l), null)


func test_코드_모서리를_쓰는_세트는_없다() -> void:
	for style: String in WallSets.SETS:
		assert_false(WallSets.code_corner(layout(style)), style)
	# 모서리 칸이 출구면 문 조각을 쓴다
	var l := layout("sandstone_books", "archive", "low", {"north": [0, 8]})
	assert_eq(_find(_pieces(WallSets.back_pieces(l)), Vector2i(0, TOP), "n").get("ref"),
		"library/wallDoorway")
