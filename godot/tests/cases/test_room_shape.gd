extends TestCase

## 막힌 칸 덩어리 그리기 규칙(`RoomShape`, item 175): 채움 종류, 덩어리, 문 칸, 경계 벽 조각.

## 넬의 잡화점 (-8,-3) 시험 모양. 첫 줄이 북(cy=8). '#' 막힌 칸, N E S W 출구
const SHOP: Array[String] = ["#########", "#########", "#########", "#.......#", "W.......E",
	"#.......#", "#.......#", "#.......#", "####S####"]
## 출구 넷인 작은 방: 북·남은 한 칸 통로
const TAILOR: Array[String] = ["####N####", "####.####", "##.....##", "##.....##", "W.......E",
	"##.....##", "##.....##", "####.####", "####S####"]


static func from_map(rows: Array[String], floor_key: String, style: String,
		front: String = "low") -> RoomLayout:
	var blocked: Array = []
	var exits: Dictionary = {}
	var names := {"N": "north", "E": "east", "S": "south", "W": "west"}
	for i: int in range(rows.size()):
		for cx: int in range(rows[i].length()):
			var ch := rows[i][cx]
			if ch == "#":
				blocked.append([cx, 8 - i])
			elif names.has(ch):
				exits[names[ch]] = [cx, 8 - i]
	return RoomLayout.parse({
		"version": 1, "size": [9, 9], "floor": floor_key,
		"walls": {"style": style, "front": front}, "exits": exits, "blocked": blocked,
		"passage": null, "entry": [4, 4], "props": [],
	})


static func _find(pieces: Variant, cell: Vector2i, edge: String) -> Dictionary:
	for piece: Variant in Protocol.as_array(pieces):
		var dict := Protocol.as_dict(piece)
		if dict.get("cell") == cell and dict.get("edge") == edge:
			return dict
	return {}


# 채움과 덩어리

func test_채움은_벽_세트와_바닥으로_정한다() -> void:
	assert_eq(from_map(SHOP, "building", "stone").fill, RoomShape.FILL_WALL)
	assert_eq(from_map(SHOP, "town", "granite").fill, RoomShape.FILL_WALL, "세트가 없어도 벽 방")
	assert_eq(from_map(SHOP, "forest", "none", "none").fill, RoomShape.FILL_BUSH)
	assert_eq(from_map(SHOP, "pasture", "none", "none").fill, RoomShape.FILL_FENCE)
	# 다리 (0,7) 는 road 바닥에 벽이 없다. 물 칸은 지금처럼 어두운 바닥이다
	var bridge := from_map(SHOP, "road", "none", "none")
	assert_eq(bridge.fill, RoomShape.FILL_NONE)
	assert_true(bridge.solid.is_empty())
	assert_false(bridge.is_hidden(Vector2i(0, 8)))


func test_외따로_막힌_칸은_덩어리가_아니다() -> void:
	var blocked := {Vector2i(0, 4): true, Vector2i(5, 5): true, Vector2i(5, 6): true}
	var mass := RoomShape.mass_of(blocked)
	assert_false(mass.has(Vector2i(0, 4)), "닫힌 출구 한 칸")
	assert_true(mass.has(Vector2i(5, 5)))
	assert_true(mass.has(Vector2i(5, 6)))
	var plain := from_map(["....N....", ".........", ".........", ".........", "#.......E",
		".........", ".........", ".........", "....S...."], "building", "stone")
	assert_false(plain.is_hidden(Vector2i(0, 4)))
	assert_true(plain.is_room_cell(Vector2i(0, 4)), "벽은 지금처럼 둘레에 선다")
	assert_true(plain.is_blocked(Vector2i(0, 4)))


func test_벽_방은_덩어리에_바닥을_그리지_않는다() -> void:
	var shop := from_map(SHOP, "building", "stone")
	assert_true(shop.is_hidden(Vector2i(4, 8)))
	assert_true(shop.is_hidden(Vector2i(0, 0)))
	assert_false(shop.is_hidden(Vector2i(4, 4)))
	assert_false(shop.is_room_cell(Vector2i(0, 0)))
	assert_true(shop.is_blocked(Vector2i(0, 0)), "서버 칸 규칙은 그대로")


func test_양옆이_덩어리인_출구는_문_칸이다() -> void:
	var shop := from_map(SHOP, "building", "stone")
	assert_eq(shop.doors, {Vector2i(0, 4): "west", Vector2i(8, 4): "east", Vector2i(4, 0): "south"})
	# 서 문 칸은 바닥이 없고 안쪽 칸 변에 문이 선다. 남·동 문 칸은 낮은 앞벽 틈 너머의 문턱이다
	assert_true(shop.is_hidden(Vector2i(0, 4)))
	assert_false(shop.is_hidden(Vector2i(8, 4)))
	assert_false(shop.is_hidden(Vector2i(4, 0)))
	assert_false(shop.is_room_cell(Vector2i(4, 0)))
	# 9x9 방의 출구는 문 칸이 아니다
	assert_true(from_map(["....N....", ".........", ".........", ".........", ".........",
		".........", ".........", ".........", "........."], "building", "stone").doors.is_empty())


# 벽 조각

func test_뒤쪽_벽은_덩어리_경계에_서고_문은_안쪽_변이다() -> void:
	var pieces: Variant = WallSets.back_pieces(from_map(SHOP, "building", "stone"))
	assert_eq(_find(pieces, Vector2i(4, 8), "n"), {}, "덩어리 칸에는 조각이 없다")
	var north := _find(pieces, Vector2i(3, 5), "n")
	assert_eq(north.get("ref"), "dungeon/stoneWall")
	assert_true(north.get("inner"))
	var door := _find(pieces, Vector2i(1, 4), "w")
	assert_eq(door.get("ref"), "dungeon/stoneWallArchway", "서 문 칸 안쪽 칸의 서쪽 변")
	assert_true(door.get("inner"))
	assert_eq(_find(pieces, Vector2i(1, 5), "w").get("ref"), "dungeon/stoneWall")
	for piece: Variant in Protocol.as_array(pieces):
		assert_ne(Protocol.as_dict(piece).get("ref"), "dungeon/stoneWallCorner",
			"모서리 (0, 8) 이 덩어리면 기둥이 없다")


func test_앞벽은_덩어리_경계에_서고_남_동_문은_비운다() -> void:
	var pieces: Variant = WallSets.front_pieces(from_map(SHOP, "building", "stone"))
	assert_eq(_find(pieces, Vector2i(4, 1), "s"), {}, "남 문 칸 앞은 틈")
	assert_eq(_find(pieces, Vector2i(7, 4), "e"), {}, "동 문 칸 앞은 틈")
	var front := _find(pieces, Vector2i(3, 1), "s")
	assert_eq(front.get("ref"), "dungeon/stoneWallHalf")
	assert_true(front.get("inner"))
	assert_true(Protocol.as_bool(_find(pieces, Vector2i(7, 5), "e").get("inner")))


func test_한_칸_통로는_양쪽에_벽이_서고_끝에_문이_있다() -> void:
	var tailor := from_map(TAILOR, "planks", "wood")
	var back: Variant = WallSets.back_pieces(tailor)
	var front: Variant = WallSets.front_pieces(tailor)
	assert_eq(_find(back, Vector2i(4, 7), "w").get("ref"), "farm/woodWall")
	assert_eq(_find(front, Vector2i(4, 7), "e").get("ref"), "farm/fenceLow")
	assert_eq(_find(back, Vector2i(4, 7), "n").get("ref"), "farm/woodWallDoorway")
	assert_eq(_find(back, Vector2i(4, 1), "w").get("ref"), "farm/woodWall")
	assert_eq(_find(front, Vector2i(4, 1), "s"), {}, "남 통로 끝은 틈")


func test_둘레_조각은_9x9_방과_같고_덩어리_경계만_깊이_정렬에_넣는다() -> void:
	var shop := from_map(SHOP, "building", "stone")
	var sorted := WallSets.sorted_pieces(shop)
	assert_false(sorted.is_empty())
	for piece: Dictionary in sorted:
		assert_true(piece.get("inner"))
		var order := Protocol.as_int(piece.get("order"))
		assert_eq(order, -1 if ["w", "n"].has(piece.get("edge")) else 1)
	# 9x9 방은 깊이 정렬에 넣을 조각이 없다
	var plain := from_map(["....N....", ".........", ".........", ".........", ".........",
		".........", ".........", ".........", "....S...."], "building", "stone")
	assert_true(WallSets.sorted_pieces(plain).is_empty())
	for piece: Variant in Protocol.as_array(WallSets.back_pieces(plain)):
		assert_false(Protocol.as_dict(piece).get("inner"))


func test_세트가_없는_벽은_코드_벽_변이다() -> void:
	var shop := from_map(SHOP, "building", "granite")
	assert_eq(WallSets.back_pieces(shop), null)
	var sorted := WallSets.sorted_pieces(shop)
	assert_false(sorted.is_empty())
	assert_eq(_find(sorted, Vector2i(3, 5), "n").get("ref"), "")
	assert_eq(_find(sorted, Vector2i(1, 4), "w"), {}, "문 변은 비운다")
	for piece: Dictionary in WallSets.code_pieces(shop, false):
		assert_ne(piece.get("cell"), Vector2i(1, 4))


func test_앞벽이_없는_벽_방은_안쪽_앞벽도_없다() -> void:
	var shop := from_map(SHOP, "building", "stone", "none")
	for piece: Dictionary in WallSets.sorted_pieces(shop):
		assert_eq(piece.get("order"), -1)


func test_울타리_방은_덩어리_경계에만_낮은_울타리를_세운다() -> void:
	var pasture := from_map(SHOP, "pasture", "none", "none")
	var sorted := WallSets.sorted_pieces(pasture)
	assert_false(sorted.is_empty())
	for piece: Dictionary in sorted:
		assert_eq(piece.get("ref"), WallSets.FENCE)
		var step: Vector2i = Protocol.as_dict(RoomShape.EDGES.get(piece.get("edge"))).get("step")
		var cell: Vector2i = piece.get("cell")
		assert_true(IsoGrid.in_bounds(cell + step), "격자 둘레에는 세우지 않는다")
	assert_eq(_find(sorted, Vector2i(3, 5), "n").get("dir"), WallSets.DIR_NORTH_LINE)
	assert_true(pasture.doors.is_empty(), "야외 방에는 문 칸이 없다")
	assert_false(pasture.is_hidden(Vector2i(0, 0)), "야외 덩어리는 땅을 그린다")


func test_덤불_방은_덩어리_칸마다_덤불이다() -> void:
	var forest := from_map(SHOP, "forest", "none", "none")
	var sorted := WallSets.sorted_pieces(forest)
	assert_eq(sorted.size(), forest.solid.size())
	for piece: Dictionary in sorted:
		assert_true(WallSets.BUSHES.has(piece.get("ref")))
		assert_eq(piece.get("order"), 0)
		assert_true(KenneyArt.texture_of(Protocol.as_string(piece.get("ref"))) != null)


# 깊이 순서

func test_덩어리_경계_벽은_같은_칸의_엔티티와_앞뒤가_맞다() -> void:
	var cell := Vector2i(3, 5)
	var actor := {"cell": cell, "zone": EntityGroups.PEOPLE, "stack": 0}
	var back := {"cell": cell, "zone": "", "stack": 0, "order": -1}
	var front := {"cell": cell, "zone": "", "stack": 0, "order": 1}
	assert_true(RoomPainter.draws_before(back, actor))
	assert_false(RoomPainter.draws_before(actor, back))
	assert_true(RoomPainter.draws_before(actor, front))
	# 앞(화면 아래) 칸의 엔티티는 뒤쪽 칸의 앞벽보다 나중이다
	var nearer := {"cell": Vector2i(3, 4), "zone": EntityGroups.PEOPLE, "stack": 0}
	assert_true(RoomPainter.draws_before(front, nearer))


func test_뒤에_엔티티를_가린_덩어리_뒤쪽_벽만_반투명하다() -> void:
	# 골목 (-9,-3) 초안: (2,6) 은 덩어리 (2,5) 뒤 구석이고 (3,5) 의 서쪽 벽이 그 앞에 선다
	var alley := from_map(["####N####", "###...###", "##....###", "###.....#", "###.....E",
		"###.....#", "###....##", "###...###", "####S####"], "town", "stone")
	var walls := RoomArt.sorted_walls(alley)
	var size := RoomPainter.actor_size(EntitySprites.SHAPE_PERSON)
	var behind := Vector2i(2, 6)
	var foot := IsoGrid.cell_to_local(behind)
	var boxes: Array[Dictionary] = [
		{"cell": behind, "rect": Rect2(foot - Vector2(size.x * 0.5, size.y), size)}]
	var faded: Array[Dictionary] = []
	for item: Dictionary in RoomArt.fade_walls(walls, boxes):
		if Protocol.as_bool(item.get("fade")):
			faded.append(Protocol.as_dict(item.get("wall")))
	assert_false(faded.is_empty())
	assert_false(_find(faded, Vector2i(3, 5), "w").is_empty())
	for piece: Dictionary in faded:
		assert_true(["w", "n"].has(piece.get("edge")), "앞벽은 낮아 반투명하게 하지 않는다")
	# 방 가운데 선 엔티티는 벽을 반투명하게 하지 않는다
	var centre := IsoGrid.cell_to_local(Vector2i(5, 4))
	var open: Array[Dictionary] = [
		{"cell": Vector2i(5, 4), "rect": Rect2(centre - Vector2(size.x * 0.5, size.y), size)}]
	for item: Dictionary in RoomArt.fade_walls(walls, open):
		assert_false(Protocol.as_bool(item.get("fade")))


func test_뒤쪽_벽은_높이고_앞벽과_울타리는_그대로다() -> void:
	var shop := from_map(SHOP, "building", "stone")
	for piece: Variant in Protocol.as_array(WallSets.back_pieces(shop)):
		assert_eq(Protocol.as_dict(piece).get("raise"), WallSets.WALL_SCALE)
	for piece: Variant in Protocol.as_array(WallSets.front_pieces(shop)):
		assert_false(Protocol.as_dict(piece).has("raise"))
	var farm := from_map(SHOP, "farmland", "fence")
	for piece: Variant in Protocol.as_array(WallSets.back_pieces(farm)):
		assert_eq(Protocol.as_dict(piece).get("raise"), 1.0)
	# 9x9 방의 모서리 기둥도 같은 배율이다
	var plain := from_map(["....N....", ".........", ".........", ".........", ".........",
		".........", ".........", ".........", "....S...."], "planks", "wood")
	var pieces := Protocol.as_array(WallSets.back_pieces(plain))
	var corner := Protocol.as_dict(pieces[pieces.size() - 1])
	assert_eq(corner.get("ref"), "farm/woodWallCorner")
	assert_eq(corner.get("raise"), WallSets.WALL_SCALE)
	assert_true(Protocol.as_bool(corner.get("corner")))


# 여러 칸을 덮는 장식물(광장 분수대)

## 가운데 [4,4] 에 분수대, 둘레 여덟 칸이 막힌 방. extra 는 더 막는 칸이다
static func _fountain_room(floor_key: String, style: String, extra: Array = []) -> RoomLayout:
	var blocked: Array = extra.duplicate()
	for cy: int in range(3, 6):
		for cx: int in range(3, 6):
			if Vector2i(cx, cy) != Vector2i(4, 4):
				blocked.append([cx, cy])
	return RoomLayout.parse({
		"version": 1, "size": [9, 9], "floor": floor_key, "walls": {"style": style, "front": "low"},
		"exits": {"south": [4, 0]}, "blocked": blocked, "passage": null, "entry": [4, 1],
		"props": [{"id": "f", "sprite": "prop/fountain", "cell": [4, 4], "blocks": true}],
	})


func test_분수대_밑의_막힌_칸은_덩어리가_아니고_둘레에_벽이_서지_않는다() -> void:
	for room: Array in [["town", "none"], ["building", "stone"], ["forest", "none"], ["pasture", "none"]]:
		var layout := _fountain_room(room[0], room[1])
		assert_eq(layout.footprint.size(), 9, room[0])
		assert_true(layout.solid.is_empty(), room[0])
		for cell: Vector2i in layout.footprint:
			assert_false(layout.is_hidden(cell), "%s 바닥을 그린다" % cell)
			assert_true(layout.is_blocked(cell), "%s 서버 칸 규칙은 그대로" % cell)
	var walled := _fountain_room("building", "stone")
	for kinds: Array[String] in [RoomShape.BACK_EDGES, RoomShape.FRONT_EDGES]:
		for edge: Dictionary in RoomShape.edges(walled, kinds):
			assert_false(edge.get("inner"), "안쪽 벽이 없다")


func test_굴_웅덩이가_덮는_칸은_막혀_있어도_벽을_세우지_않는다() -> void:
	var blocked: Array = [[7, 7], [8, 7]]
	for cy: int in range(3, 7):
		for cx: int in range(3, 6):
			blocked.append([cx, cy])
	var layout := RoomLayout.parse({"version": 1, "size": [9, 9], "floor": "cave", "walls": {"style": "cave"},
		"blocked": blocked, "props": [{"id": "p", "sprite": "prop/cave_pool", "cell": [4, 4], "blocks": false}]})
	assert_eq(layout.footprint.size(), 12)
	assert_true(layout.footprint.has(Vector2i(3, 3)) and layout.footprint.has(Vector2i(5, 6)))
	assert_eq(layout.solid.size(), 2, "웅덩이 밖의 덩어리만 남는다")
	assert_true(layout.is_blocked(Vector2i(4, 4)), "서버 칸 규칙은 그대로")
	assert_eq(KenneyArt.covered_cells("prop/water_pool", Vector2i(4, 4)), {}, "걸어 지나가는 물은 덮개가 아니다")


## 서버가 굴 방을 돌리는 규칙: 좌우 반전을 먼저 하고 반시계 90도를 rot 번
static func _turned(cell: Vector2i, rot: int, mirror: bool) -> Vector2i:
	var result := Vector2i(8 - cell.x, cell.y) if mirror else cell
	for i: int in range(rot):
		result = Vector2i(8 - result.y, result.x)
	return result


func test_돌아간_굴_방에서도_웅덩이가_막힌_칸을_모두_덮는다() -> void:
	for mirror: bool in [false, true]:
		for rot: int in range(4):
			var sprite := "prop/cave_pool_" + "senw"[rot]
			var expected: Dictionary = {}
			for cy: int in range(3, 7):
				for cx: int in range(3, 6):
					expected[_turned(Vector2i(cx, cy), rot, mirror)] = true
			assert_eq(KenneyArt.covered_cells(sprite, _turned(Vector2i(4, 4), rot, mirror)), expected,
				"%s 반전 %s" % [sprite, mirror])
	assert_eq(KenneyArt.covered_cells("prop/cave_pool", Vector2i(4, 4)),
		KenneyArt.covered_cells("prop/cave_pool_s", Vector2i(4, 4)), "방향이 없으면 _s 와 같다")


func test_덮개_밖의_막힌_칸은_지금처럼_그린다() -> void:
	var layout := _fountain_room("building", "stone", [[0, 8], [0, 7], [6, 4]])
	assert_true(layout.is_hidden(Vector2i(0, 8)))
	assert_true(layout.solid.has(Vector2i(0, 7)))
	assert_false(layout.footprint.has(Vector2i(6, 4)))
	assert_false(layout.solid.has(Vector2i(6, 4)), "덮개에 붙은 한 칸은 외따로 막힌 칸이다")
	var bare := RoomLayout.parse({"version": 1, "size": [9, 9], "floor": "building", "walls": {"style": "stone"},
		"blocked": [[3, 3], [3, 4]], "props": [{"id": "p", "sprite": "prop/stone_pillar", "cell": [4, 4], "blocks": true}]})
	assert_true(bare.footprint.is_empty(), "한 칸짜리 사물은 덮개가 없다")
	assert_eq(bare.solid.size(), 2)


func test_길_찾기는_분수대를_돌아간다() -> void:
	var layout := _fountain_room("town", "none")
	var path := RoomWalker.find_path(layout, Vector2i(4, 2), Vector2i(4, 6), {})
	assert_false(path.is_empty())
	for cell: Vector2i in path:
		assert_false(layout.footprint.has(cell), str(cell))
