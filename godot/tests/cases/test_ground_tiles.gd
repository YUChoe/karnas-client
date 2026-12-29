extends TestCase

## 칸별 바닥(`layout.ground`): 노란 큰길, 보통 돌 포장, 돌길이 지나는 벽.

const ROAD: Array[String] = [
	".........",
	".........",
	"::::.....",
	"=========",
	"=========",
	"=========",
	".........",
	"....#....",
	"....#....",
]


static func layout(ground: Variant, style: String = "none", exits: Dictionary = {},
		blocked: Array = []) -> RoomLayout:
	return RoomLayout.parse({
		"version": 1, "size": [9, 9], "floor": "road",
		"walls": {"style": style, "front": "low" if style != "none" else "none"},
		"exits": exits, "blocked": blocked, "passage": null, "entry": [4, 4], "props": [],
		"ground": ground,
	})


func _keys(pieces: Variant) -> Dictionary:
	var keys: Dictionary = {}
	for piece: Variant in Protocol.as_array(pieces):
		var p := Protocol.as_dict(piece)
		keys["%s:%s" % [p.get("edge"), p.get("cell")]] = p.get("ref")
	return keys


func test_행은_북쪽부터이고_글자마다_재질이다() -> void:
	var ground := layout(ROAD).ground
	assert_eq(ground.get(Vector2i(0, 4)), GroundTiles.YELLOW)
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


func test_노란_큰길은_노란_판석이고_닳은_판석이_조금_섞인다() -> void:
	var ground := layout(ROAD).ground
	var refs: Dictionary = {}
	for cx: int in range(9):
		for cy: int in range(3, 6):
			var ref := Protocol.as_string(GroundTiles.tile_of(ground, Vector2i(cx, cy)).get("ref"))
			refs[ref] = Protocol.as_int(refs.get(ref)) + 1
	assert_true(Protocol.as_int(refs.get("road/yellow")) > 18, "노란 판석이 먼저")
	assert_true(refs.size() > 1, "닳거나 들뜬 판석이 섞인다")
	for ref: Variant in refs:
		assert_true(Protocol.as_string(ref).begins_with("road/yellow"))


func test_샛길은_보통_돌이고_길가는_제_바닥이다() -> void:
	var ground := layout(ROAD).ground
	assert_true(Protocol.as_string(GroundTiles.tile_of(ground, Vector2i(4, 0)).get("ref"))
		.begins_with("road/paving"))
	assert_eq(GroundTiles.tile_of(ground, Vector2i(0, 6)).get("ref"), "dungeon/dirt")
	assert_eq(GroundTiles.tile_of(ground, Vector2i(0, 2)).get("ref"), "", "방 바닥")


func test_옛_필드만_있는_방은_전과_같다() -> void:
	var l := layout(null)
	assert_true(l.ground.is_empty())
	assert_eq(GroundTiles.tile_of(l.ground, Vector2i(4, 4)).get("ref"), "")


func test_돌길이_지나는_돌벽_출구는_아치를_세우지_않는다() -> void:
	var exits := {"west": [0, 4], "north": [4, 8]}
	var keys := _keys(WallSets.back_pieces(layout(ROAD, "stone", exits)))
	assert_false(keys.has("w:(0, 4)"), "돌길 출구는 비운다")
	assert_eq(keys.get("n:(4, 8)"), "dungeon/stoneWallArchway", "흙 출구는 아치 그대로")
	assert_true(_keys(WallSets.back_pieces(layout(null, "stone", exits))).has("w:(0, 4)"),
		"ground 가 없으면 전과 같다")


func test_돌길_칸의_둘레에는_벽을_세우지_않는다() -> void:
	# 세 칸 출구: 서쪽 (0, 3)..(0, 5), 동쪽 (8, 3)..(8, 5) 가 모두 걸을 수 있는 돌길 칸
	var exits := {"west": [0, 4], "east": [8, 4]}
	var l := layout(ROAD, "stone", exits)
	var back := _keys(WallSets.back_pieces(l))
	for cy: int in [3, 4, 5]:
		assert_false(back.has("w:(0, %d)" % cy))
	assert_true(back.has("w:(0, 6)"), "길 밖은 벽")
	var front := _keys(WallSets.front_pieces(l))
	for cy: int in [3, 4, 5]:
		assert_false(front.has("e:(8, %d)" % cy))
	assert_true(front.has("e:(8, 2)"))


func test_막힌_출구에_닿은_돌길은_벽을_그대로_둔다() -> void:
	# 서쪽 출구가 blocked_exits 로 닫히면 서버는 exits 에서 빼고 그 칸을 blocked 에 넣는다
	var wide := layout(ROAD, "stone", {"east": [8, 4]}, [[0, 4]])
	var back := _keys(WallSets.back_pieces(wide))
	for cy: int in [3, 4, 5]:
		assert_true(back.has("w:(0, %d)" % cy), "닫힌 쪽 (0, %d) 은 벽" % cy)
	# 한 칸 출구 방(양옆이 막힌 칸)에서 닫히면 막힌 칸 덩어리의 벽이 선다
	var narrow := layout(ROAD, "stone", {"east": [8, 4]}, [[0, 3], [0, 4], [0, 5]])
	var inner := false
	for piece: Dictionary in WallSets.sorted_pieces(narrow):
		inner = inner or (piece.get("cell") == Vector2i(1, 4) and piece.get("edge") == "w")
	assert_true(inner, "(1, 4) 서쪽 변에 벽")


func test_그림이_모두_있다() -> void:
	for material: Variant in GroundTiles.MATERIALS.values():
		var entry := Protocol.as_dict(material)
		for ref: Variant in Protocol.as_array(entry.get("refs")):
			for dir: Variant in Protocol.as_array(entry.get("dirs")):
				assert_true(KenneyArt.texture_of(Protocol.as_string(ref), Protocol.as_string(dir))
					!= null, "%s_%s" % [ref, dir])
