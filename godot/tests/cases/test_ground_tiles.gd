extends TestCase

## 칸별 바닥(`layout.ground`)과 포장 돌 가장자리 타일 고르기.

const ROAD: Array[String] = [
	".........",
	".........",
	"::::.....",
	"=========",
	"=========",
	"=========",
	".........",
	"....=....",
	"....=....",
]


static func layout(ground: Variant) -> RoomLayout:
	return RoomLayout.parse({
		"version": 1, "size": [9, 9], "floor": "road",
		"walls": {"style": "none", "front": "none"},
		"exits": {}, "blocked": [], "passage": null, "entry": [4, 4], "props": [],
		"ground": ground,
	})


func test_행은_북쪽부터이고_글자마다_재질이다() -> void:
	var ground := layout(ROAD).ground
	assert_eq(ground.get(Vector2i(0, 4)), GroundTiles.PAVING)
	assert_eq(ground.get(Vector2i(0, 6)), GroundTiles.DIRT, "셋째 행은 cy=6")
	assert_eq(ground.get(Vector2i(4, 0)), GroundTiles.PAVING)
	assert_false(ground.has(Vector2i(4, 2)), "점은 방 바닥 그대로")


func test_형식이_틀리면_칸별_바닥을_버린다() -> void:
	assert_true(layout(null).ground.is_empty(), "없는 필드")
	assert_true(layout(ROAD.slice(0, 8)).ground.is_empty(), "8 행")
	var short := ROAD.duplicate()
	short[2] = "::::...."
	assert_true(layout(short).ground.is_empty(), "8 글자 행")
	assert_true(layout("=========").ground.is_empty(), "배열이 아님")


func test_옛_필드만_있는_방은_전과_같다() -> void:
	var l := layout(null)
	assert_true(GroundTiles.tile_of(l.ground, Vector2i(4, 4)).is_empty())


func test_포장_칸은_돌이고_칸마다_방향을_돌려쓴다() -> void:
	var ground := layout(ROAD).ground
	var dirs: Dictionary = {}
	for cx: int in range(9):
		var tile := GroundTiles.tile_of(ground, Vector2i(cx, 4))
		assert_eq(tile.get("ref"), "dungeon/stone")
		dirs[tile.get("dir")] = true
	assert_true(dirs.size() > 1)


func test_큰길_가장자리는_길_쪽_절반이_돌이다() -> void:
	var ground := layout(ROAD).ground
	# 북쪽 가장자리 칸(cy=6): 남쪽 두 꼭짓점이 길에 닿는다 → stoneSide N(남쪽 절반 돌)
	var north := GroundTiles.tile_of(ground, Vector2i(1, 6))
	assert_true(Protocol.as_string(north.get("ref")).begins_with("dungeon/stoneSide"))
	assert_eq(north.get("dir"), "n")
	# 남쪽 가장자리 칸(cy=2): 북쪽 절반 돌 → S
	var south := GroundTiles.tile_of(ground, Vector2i(1, 2))
	assert_eq(south.get("dir"), "s")
	# 길에서 두 칸 떨어진 칸은 길에 닿지 않는다
	assert_eq(GroundTiles.paved_corners(ground, Vector2i(1, 8)), 0)


func test_가장자리_흙_재질은_흙_타일이다() -> void:
	var rows := ROAD.duplicate()
	rows[0] = "::::....."
	var ground := layout(rows).ground
	assert_eq(GroundTiles.tile_of(ground, Vector2i(0, 8)).get("ref"), "dungeon/dirt")
	assert_true(GroundTiles.tile_of(ground, Vector2i(6, 8)).is_empty(), "점 칸은 방 바닥")


func test_샛길과_큰길이_만나는_안쪽_모서리는_세_꼭짓점_타일이다() -> void:
	var ground := layout(ROAD).ground
	# (3, 1): 동쪽 이웃 (4, 1) 이 샛길, 북쪽 이웃 (3, 2)... 는 점. 샛길 옆 칸은 곧은 가장자리
	assert_eq(GroundTiles.paved_corners(ground, Vector2i(3, 1)), GroundTiles.NE | GroundTiles.SE)
	# (3, 2): 남쪽 줄 큰길(cy=3) 위가 아니라 큰길 남쪽 칸이고 동남쪽에 샛길 (4, 1)
	assert_eq(GroundTiles.paved_corners(ground, Vector2i(3, 2)),
		GroundTiles.NW | GroundTiles.NE | GroundTiles.SE)
	assert_eq(GroundTiles.tile_of(ground, Vector2i(3, 2)).get("ref"), "dungeon/stoneCorner")


func test_격자_밖은_가장자리_칸을_잇는다() -> void:
	var ground := layout(ROAD).ground
	# 샛길 끝 (4, 0) 의 옆 칸 (3, 0): 남쪽 격자 밖도 샛길로 보아 곧은 가장자리
	assert_eq(GroundTiles.paved_corners(ground, Vector2i(3, 0)), GroundTiles.NE | GroundTiles.SE)


func test_포장_길이_지나는_돌벽_출구는_아치를_세우지_않는다() -> void:
	var doc := {
		"version": 1, "size": [9, 9], "floor": "road",
		"walls": {"style": "stone", "front": "low"},
		"exits": {"west": [0, 4], "north": [4, 8]}, "blocked": [], "passage": null,
		"entry": [4, 4], "props": [], "ground": ROAD,
	}
	var refs: Dictionary = {}
	for piece: Variant in Protocol.as_array(WallSets.back_pieces(RoomLayout.parse(doc))):
		var p := Protocol.as_dict(piece)
		refs["%s:%s" % [p.get("edge"), p.get("cell")]] = p.get("ref")
	assert_false(refs.has("w:(0, 4)"), "포장 출구는 비운다")
	assert_eq(refs.get("n:(4, 8)"), "dungeon/stoneWallArchway", "흙 출구는 아치 그대로")
	doc.erase("ground")
	var plain: Array = Protocol.as_array(WallSets.back_pieces(RoomLayout.parse(doc)))
	var found := false
	for piece: Variant in plain:
		var p := Protocol.as_dict(piece)
		found = found or (p.get("cell") == Vector2i(0, 4) and p.get("edge") == "w")
	assert_true(found, "ground 가 없으면 전과 같다")


func test_가장자리_타일_그림이_있다() -> void:
	for options: Variant in GroundTiles.EDGES.values():
		for option: Variant in Protocol.as_array(options):
			var pair := Protocol.as_array(option)
			assert_true(KenneyArt.texture_of(Protocol.as_string(pair[0]), Protocol.as_string(pair[1]))
				!= null, "%s_%s" % [pair[0], pair[1]])
	for material: Variant in GroundTiles.MATERIALS.values():
		var entry := Protocol.as_dict(material)
		for dir: Variant in Protocol.as_array(entry.get("dirs")):
			assert_true(KenneyArt.texture_of(Protocol.as_string(entry.get("ref")),
				Protocol.as_string(dir)) != null)
