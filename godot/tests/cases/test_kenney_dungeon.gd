extends TestCase

## Dungeon 팩 돌 벽 세트, 돌 바닥, 그림이 없던 서버 키의 대용품 등록.

const TOP := 8
## 그림이 없던 서버 키 35종(조사 survey 3.2). 모두 등록돼 있어야 한다. 석순은 자연 지형을 바위로
## 그리면서(2026-12-29) 마지막으로 그림이 붙었다
const FORMER_GREY: Array[String] = [
	"prop/torch", "prop/counter", "prop/pew", "prop/straw_pallet", "prop/flowerbed",
	"prop/gate_pillar", "prop/shrub", "prop/weapon_rack", "prop/junk_pile", "prop/sarcophagus",
	"prop/stalagmite", "prop/stall", "prop/banner", "prop/barrel", "prop/bench",
	"prop/cloth_bolts", "prop/crystal", "prop/rock", "prop/safe", "prop/altar",
	"prop/altar_stone", "prop/anvil", "prop/cart", "prop/coat_rack", "prop/forge",
	"prop/fountain", "prop/hearth", "prop/puddle", "prop/records_pile",
	"prop/sarcophagus_open", "prop/shield_rack", "prop/signpost", "prop/tack_rack",
	"prop/tool_rack", "prop/wall_carving",
]


static func layout(style: String, floor_key: String = "building", front: String = "low",
		exits: Dictionary = {}) -> RoomLayout:
	return RoomLayout.parse({
		"version": 1, "size": [9, 9], "floor": floor_key,
		"walls": {"style": style, "front": front},
		"exits": exits, "blocked": [], "passage": null, "entry": [4, 4], "props": [],
	})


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


# 돌 벽 세트

func test_돌_벽은_세트가_있고_서버_값_stone_이_그대로_쓴다() -> void:
	assert_true(WallSets.has_set("stone"))
	assert_true(WallSets.has_set("stone_ruin"))
	var l := layout("stone")
	assert_true(l.has_walls())
	assert_true(WallSets.back_pieces(l) != null)
	assert_true(WallSets.front_pieces(l) != null)


func test_돌_벽은_북_서_줄에_조각을_놓고_모서리_조각을_겹친다() -> void:
	var pieces := _pieces(WallSets.back_pieces(layout("stone")))
	assert_eq(pieces.size(), 19, "9 + 9 + 모서리")
	assert_eq(_find(pieces, Vector2i(4, TOP), "n").get("ref"), "dungeon/stoneWall")
	assert_eq(_find(pieces, Vector2i(4, TOP), "n").get("dir"), "s")
	assert_eq(_find(pieces, Vector2i(0, 3), "w").get("dir"), "e")
	var last := pieces[pieces.size() - 1]
	assert_eq(last.get("ref"), "dungeon/stoneWallCorner")
	assert_eq(last.get("cell"), Vector2i(0, TOP))


func test_돌_벽의_출구_칸은_아치이고_성문_바닥이면_대문이다() -> void:
	var exits := {"north": [4, 8], "west": [0, 4]}
	var pieces := _pieces(WallSets.back_pieces(layout("stone", "building", "low", exits)))
	assert_eq(_find(pieces, Vector2i(4, TOP), "n").get("ref"), "dungeon/stoneWallArchway")
	assert_eq(_find(pieces, Vector2i(0, 4), "w").get("ref"), "dungeon/stoneWallArchway")
	pieces = _pieces(WallSets.back_pieces(layout("stone", "gate", "low", exits)))
	assert_eq(_find(pieces, Vector2i(4, TOP), "n").get("ref"), "dungeon/stoneWallGate")


func test_돌_벽의_앞벽은_낮은_돌_벽이고_출구_칸은_비운다() -> void:
	var exits := {"south": [4, 0], "east": [8, 4]}
	for front: String in ["low", "full"]:
		var pieces := _pieces(WallSets.front_pieces(layout("stone", "building", front, exits)))
		assert_eq(pieces.size(), 16, "18 - 출구 둘")
		assert_eq(_find(pieces, Vector2i(2, 0), "s").get("ref"), "dungeon/stoneWallHalf")
		assert_eq(_find(pieces, Vector2i(2, 0), "s").get("dir"), "n")
		assert_eq(_find(pieces, Vector2i(8, 6), "e").get("dir"), "w")
		assert_eq(_find(pieces, Vector2i(4, 0), "s"), {})
		assert_eq(_find(pieces, Vector2i(8, 4), "e"), {})
	assert_eq(WallSets.front_pieces(layout("stone", "building", "none")), null)


func test_stone_ruin_은_부서진_조각을_섞는다() -> void:
	var refs: Array[String] = []
	for piece: Dictionary in _pieces(WallSets.back_pieces(layout("stone_ruin", "ruins"))):
		var ref := Protocol.as_string(piece.get("ref"))
		if not refs.has(ref):
			refs.append(ref)
	assert_true(refs.has("dungeon/stoneWallBroken"))
	assert_true(refs.has("dungeon/stoneWallHole"))
	assert_true(refs.has("dungeon/stoneWallCorner"))
	assert_true(WallSets.front_pieces(layout("stone_ruin", "ruins")) != null)


# 돌 바닥

func test_돌_바닥_값은_Dungeon_타일이다() -> void:
	for key: String in ["building", "stone", "castle", "gate", "archive", "crypt"]:
		assert_eq(KenneyArt.floor_ref(key), "dungeon/stone", key)
	# 동굴 바닥은 칸마다 다른 암반 조각이다
	assert_eq(KenneyArt.floor_ref("cave"), RockWalls.FLOOR)
	assert_eq(KenneyArt.floor_ref("ruins"), "dungeon/stoneUneven")
	assert_true(KenneyArt.texture_of(KenneyArt.floor_ref("building")) != null)


func test_야외_팩이_없는_바닥은_코드로_그린다() -> void:
	for key: String in ["cliff", "harbour", "unknown"]:
		assert_eq(KenneyArt.floor_ref(key), "", key)


# 대용품

func test_그림이_없던_키는_모두_그림이_있다() -> void:
	assert_eq(FORMER_GREY.size(), 35)
	for key: String in FORMER_GREY:
		var entry := KenneyArt.prop_entry(key)
		assert_false(entry.is_empty(), key)
		assert_true(KenneyArt.texture_of(entry.get("ref"), "s") != null, key)


func test_새_키는_방향_접미사로_네_방향을_찾는다() -> void:
	for key: String in ["prop/barrel", "prop/barrels", "prop/barrels_stacked", "prop/chest",
			"prop/chest_open", "prop/pew", "prop/altar", "prop/forge", "prop/table_round_chairs"]:
		for dir: String in ["n", "e", "s", "w"]:
			var entry := KenneyArt.prop_entry("%s_%s" % [key, dir])
			assert_eq(entry.get("dir"), dir, key)
			assert_true(KenneyArt.texture_of(entry.get("ref"), dir) != null, key + dir)
			assert_true(KenneyArt.path_of(entry.get("ref"), dir).ends_with("_%s.png" % dir.to_upper()))
		assert_eq(KenneyArt.prop_entry(key).get("dir"), "s", key)


func test_Dungeon_사물은_object_층이고_웅덩이는_floor_층이다() -> void:
	assert_eq(KenneyArt.prop_entry("prop/barrel_s").get("layer"), "object")
	assert_eq(KenneyArt.prop_entry("prop/chest_open_e").get("layer"), "object")
	assert_eq(KenneyArt.prop_entry("prop/puddle").get("layer"), "floor")
	assert_eq(KenneyArt.prop_entry("prop/stone_window_s").get("layer"), "wall")


func test_대용품_키는_방향_글자로_끝나지_않는다() -> void:
	for key: String in KenneyArt.PROPS:
		assert_false(key.ends_with("_n") or key.ends_with("_e") or key.ends_with("_s")
			or key.ends_with("_w"), key)


func test_분수대는_구운_그림이고_돌기둥은_그대로다() -> void:
	assert_eq(KenneyArt.prop_entry("prop/fountain").get("ref"), "kenney3d/fountain")
	assert_eq(KenneyArt.prop_entry("prop/stone_pillar").get("ref"), "dungeon/stoneColumn")


# 큰 성문

func _gate_layout(cell: Array, sprite: String, style: String = "stone") -> RoomLayout:
	return RoomLayout.parse({
		"version": 1, "size": [9, 9], "floor": "gate", "walls": {"style": style, "front": "low"},
		"exits": {"west": [0, 4], "north": [4, TOP]}, "blocked": [], "passage": null, "entry": [4, 4],
		"ground": [".........", ".........", ".........", "=========", "=========", "=========",
			".........", ".........", "........."],
		"props": [{"id": "g", "sprite": sprite, "cell": cell, "blocks": false}],
	})


func test_큰_성문은_문과_양옆_벽_다섯_칸을_그림_한_장으로_바꾼다() -> void:
	for case: Array in [["prop/great_gate_e", [0, 4], "w", "e"], ["prop/great_gate_s", [4, TOP], "n", "s"]]:
		var l := _gate_layout(case[1], case[0])
		var edge: String = case[2]
		var pieces := _pieces(WallSets.back_pieces(l))
		assert_eq(pieces.size(), 15, "19 - 다섯 칸 + 성문")
		var centre := Vector2i(case[1][0], case[1][1])
		var gate := _find(pieces, centre, edge)
		assert_eq(gate.get("ref"), "gate/greatGate")
		assert_eq(gate.get("dir"), case[3])
		assert_eq(gate.get("foot_tiles"), 4)
		assert_false(gate.has("raise"), "그림이 이미 다 자란 높이다")
		var along := Vector2i(0, 1) if edge == "w" else Vector2i(1, 0)
		for i: int in [-2, -1, 1, 2]:
			assert_eq(_find(pieces, centre + along * i, edge), {}, "성문이 덮은 칸")
		assert_eq(_find(pieces, centre + along * 3, edge).get("ref"), "dungeon/stoneWall")
		assert_eq(WallSets.extra_wall_props(l, true), [] as Array[Dictionary], "겹쳐 그리지 않는다")
		assert_true(KenneyArt.texture_of("gate/greatGate", case[3]) != null)


func test_큰_성문의_통로로_방_안의_길이_밖으로_이어진다() -> void:
	var cells: Array[Vector2i] = []
	for item: Dictionary in WallSets.gate_ground(_gate_layout([0, 4], "prop/great_gate_e")):
		cells.append(item.get("cell"))
		assert_eq(item.get("from"), Vector2i(0, item.get("cell").y), "같은 줄의 방 안 칸을 잇는다")
	assert_eq(cells, [Vector2i(-2, 5), Vector2i(-2, 4), Vector2i(-1, 5), Vector2i(-1, 4), Vector2i(-1, 3)] as Array[Vector2i],
		"통로로 보이는 칸만, 먼 것부터")
	cells.clear()
	for item: Dictionary in WallSets.gate_ground(_gate_layout([4, TOP], "prop/great_gate_s")):
		cells.append(item.get("cell"))
	assert_eq(cells, [Vector2i(3, 10), Vector2i(4, 10), Vector2i(3, 9), Vector2i(4, 9), Vector2i(5, 9)] as Array[Vector2i])
	assert_eq(WallSets.gate_ground(layout("stone")), [] as Array[Dictionary])
