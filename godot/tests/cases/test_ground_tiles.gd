extends TestCase

## 칸별 바닥(`layout.ground`), 노란 큰길·잿빛 샛길과 돌길 가장자리 조각 고르기.

const ROAD: Array[String] = [
	".........",
	".........",
	"::::.....",
	"=========",
	"=========",
	"=========",
	".........",
	"....-....",
	"....-....",
]


static func layout(ground: Variant, style: String = "none", exits: Dictionary = {}) -> RoomLayout:
	return RoomLayout.parse({
		"version": 1, "size": [9, 9], "floor": "road",
		"walls": {"style": style, "front": "low" if style != "none" else "none"},
		"exits": exits, "blocked": [], "passage": null, "entry": [4, 4], "props": [],
		"ground": ground,
	})


func _refs(layers: Array[Dictionary]) -> Array[String]:
	var refs: Array[String] = []
	for layer: Dictionary in layers:
		refs.append(Protocol.as_string(layer.get("ref")))
	return refs


func test_행은_북쪽부터이고_글자마다_재질이다() -> void:
	var ground := layout(ROAD).ground
	assert_eq(ground.get(Vector2i(0, 4)), GroundTiles.YELLOW)
	assert_eq(ground.get(Vector2i(0, 6)), GroundTiles.DIRT, "셋째 행은 cy=6")
	assert_eq(ground.get(Vector2i(4, 0)), GroundTiles.GREY)
	assert_false(ground.has(Vector2i(4, 2)), "점은 방 바닥 그대로")


func test_형식이_틀리면_칸별_바닥을_버린다() -> void:
	assert_true(layout(null).ground.is_empty(), "없는 필드")
	assert_true(layout(ROAD.slice(0, 8)).ground.is_empty(), "8 행")
	var short := ROAD.duplicate()
	short[2] = "::::...."
	assert_true(layout(short).ground.is_empty(), "8 글자 행")
	assert_true(layout("=========").ground.is_empty(), "배열이 아님")


func test_노란_큰길_칸은_노란_돌이고_닳은_돌이_조금_섞인다() -> void:
	var ground := layout(ROAD).ground
	var refs: Dictionary = {}
	for cx: int in range(9):
		for cy: int in range(3, 6):
			var layers := GroundTiles.layers_of(ground, Vector2i(cx, cy))
			assert_eq(layers.size(), 1)
			refs[layers[0].get("ref")] = Protocol.as_int(refs.get(layers[0].get("ref"))) + 1
	assert_true(Protocol.as_int(refs.get("road/yellow")) > 18, "노란 돌이 먼저")
	assert_true(refs.size() > 1, "닳거나 깨진 돌이 섞인다")
	for ref: Variant in refs:
		assert_true(Protocol.as_string(ref).begins_with("road/yellow"))


func test_샛길은_노란색이_아니다() -> void:
	var layers := GroundTiles.layers_of(layout(ROAD).ground, Vector2i(4, 0))
	assert_true(_refs(layers)[0].begins_with("road/grey"))


func test_큰길_가장자리는_제_바닥_위에_노란_조각을_겹친다() -> void:
	var ground := layout(ROAD).ground
	# 북쪽 가장자리(cy=6): 흙 위에 남쪽 두 꼭짓점이 돌인 곧은 조각(N)
	var north := GroundTiles.layers_of(ground, Vector2i(1, 6))
	assert_eq(_refs(north)[0], "dungeon/dirt")
	assert_true(_refs(north)[1].begins_with("road/yellowSide"))
	assert_eq(north[1].get("dir"), "n")
	# 남쪽 가장자리(cy=2): 방 바닥 위에 S
	var south := GroundTiles.layers_of(ground, Vector2i(1, 2))
	assert_eq(_refs(south)[0], "", "방 바닥")
	assert_eq(south[1].get("dir"), "s")
	# 두 칸 떨어진 칸은 조각이 없다
	assert_eq(GroundTiles.layers_of(ground, Vector2i(1, 8)).size(), 1)


func test_샛길과_큰길이_만나면_두_색_조각을_함께_겹친다() -> void:
	var ground := layout(ROAD).ground
	# (3, 2): 위로 노란 큰길, 오른쪽 아래로 잿빛 샛길 (4, 1)
	assert_eq(GroundTiles.corners_of(ground, Vector2i(3, 2), GroundTiles.YELLOW),
		GroundTiles.NW | GroundTiles.NE)
	assert_eq(GroundTiles.corners_of(ground, Vector2i(3, 2), GroundTiles.GREY), GroundTiles.SE)
	var refs := _refs(GroundTiles.layers_of(ground, Vector2i(3, 2)))
	assert_eq(refs.size(), 3)
	assert_true(refs[1].begins_with("road/grey"), "잿빛이 아래")
	assert_true(refs[2].begins_with("road/yellow"), "노란 큰길이 위")


func test_격자_밖은_가장자리_칸을_잇는다() -> void:
	var ground := layout(ROAD).ground
	assert_eq(GroundTiles.corners_of(ground, Vector2i(3, 0), GroundTiles.GREY),
		GroundTiles.NE | GroundTiles.SE)


func test_옛_필드만_있는_방은_전과_같다() -> void:
	var l := layout(null)
	assert_true(l.ground.is_empty())
	assert_eq(_refs(GroundTiles.layers_of(l.ground, Vector2i(4, 4))), ["" as String])


func test_돌길이_지나는_돌벽_출구는_아치를_세우지_않는다() -> void:
	var exits := {"west": [0, 4], "north": [4, 8]}
	var refs: Dictionary = {}
	for piece: Variant in Protocol.as_array(WallSets.back_pieces(layout(ROAD, "stone", exits))):
		var p := Protocol.as_dict(piece)
		refs["%s:%s" % [p.get("edge"), p.get("cell")]] = p.get("ref")
	assert_false(refs.has("w:(0, 4)"), "돌길 출구는 비운다")
	assert_eq(refs.get("n:(4, 8)"), "dungeon/stoneWallArchway", "흙 출구는 아치 그대로")
	var found := false
	for piece: Variant in Protocol.as_array(WallSets.back_pieces(layout(null, "stone", exits))):
		var p := Protocol.as_dict(piece)
		found = found or (p.get("cell") == Vector2i(0, 4) and p.get("edge") == "w")
	assert_true(found, "ground 가 없으면 전과 같다")


func test_그림이_모두_있다() -> void:
	for road: String in GroundTiles.ROADS:
		for options: Variant in GroundTiles.EDGES.values():
			for option: Variant in Protocol.as_array(options):
				var pair := Protocol.as_array(option)
				var ref := "road/%s%s" % [road, pair[0]]
				assert_true(KenneyArt.texture_of(ref, Protocol.as_string(pair[1])) != null,
					"%s_%s" % [ref, pair[1]])
	for material: Variant in GroundTiles.MATERIALS.values():
		var entry := Protocol.as_dict(material)
		for ref: Variant in Protocol.as_array(entry.get("refs")):
			for dir: Variant in Protocol.as_array(entry.get("dirs")):
				assert_true(KenneyArt.texture_of(Protocol.as_string(ref), Protocol.as_string(dir))
					!= null, "%s_%s" % [ref, dir])
