extends TestCase

## 동굴의 바위 벽(`RockWalls`): 이웃한 조각의 단면이 꼭짓점에서 맞는지, 벽이 끝나는 자리, 굴 입구, 벽 새김, 바닥 조각.

const CARVED := [{"id": "c", "sprite": "prop/wall_carving_e", "cell": [0, 5], "blocks": false}]
## 여러 번 꺾이는 방: 가운데 기둥, 한 칸 통로, 안팎 모서리
const BENT := [
	"####.####",
	"##.....##",
	"#..##...#",
	"#..##..##",
	"#.....###",
	"##...#..#",
	"##......#",
	"###..####",
	"####.####",
]
## 북서쪽 구석이 바위 절벽인 방
const CRAG := [
	"######...",
	"####.....",
	"##.......",
	".........",
	".........",
	".........",
	".........",
	".........",
	".........",
]
const CLEFTS := [
	{"id": "n", "sprite": "prop/rock_cleft_s", "cell": [4, 7], "blocks": false},
	{"id": "w", "sprite": "prop/rock_cleft_e", "cell": [2, 6], "blocks": false},
]


static func _layout(rows: Array = [], props: Array = [], style: String = "cave") -> RoomLayout:
	var blocked: Array = []
	for r: int in range(rows.size()):
		var row: String = rows[r]
		for x: int in range(row.length()):
			if row[x] == "#":
				blocked.append([x, 8 - r])
	return RoomLayout.parse({
		"version": 1, "size": [9, 9], "floor": "cave", "walls": {"style": style, "front": "low"},
		"exits": {"north": [4, 8], "south": [4, 0]}, "blocked": blocked, "passage": null, "entry": [4, 1],
		"props": props,
	})


## 조각 이름의 양 끝 종류. 새김은 늘 0 이다
static func _ends(ref: String) -> Array[int]:
	var name := ref.get_slice("/", 1)
	if name.begins_with("rockCarving"):
		return [0, 0]
	var digits := name.trim_prefix("rockWall").trim_prefix("rockMouth").trim_prefix("rockLedge")
	return [digits[0].to_int(), digits[1].to_int()]


static func _corners(piece: Dictionary) -> Array[Vector2i]:
	var cell: Vector2i = piece.get("cell")
	var offsets: Array = RockWalls.CORNERS[piece.get("edge")]
	return [cell + offsets[0], cell + offsets[1]]


func _assert_joined(pieces: Array[Dictionary], label: String) -> void:
	var kinds: Dictionary = {}
	for piece: Dictionary in pieces:
		var ends := _ends(piece.get("ref"))
		var corners := _corners(piece)
		for i: int in range(2):
			if kinds.has(corners[i]):
				assert_eq(ends[i], kinds[corners[i]], "%s %s %s" % [label, corners[i], piece])
			kinds[corners[i]] = ends[i]


func test_이웃한_조각은_꼭짓점에서_단면이_같다() -> void:
	for rows: Array in [[], BENT, CRAG]:
		for props: Array in [[], CARVED, CLEFTS]:
			for style: String in ["cave", "crag"]:
				var layout := _layout(rows, props, style)
				_assert_joined(RockWalls.back_pieces(layout), "뒤쪽 벽")
				_assert_joined(RockWalls.front_pieces(layout), "앞턱")


func test_모든_변에_조각이_하나씩_있고_그림이_있다() -> void:
	var layout := _layout(BENT)
	var back := RockWalls.back_pieces(layout)
	assert_eq(back.size(), RoomShape.edges(layout, RoomShape.BACK_EDGES).size())
	for piece: Dictionary in back + RockWalls.front_pieces(layout):
		assert_true(KenneyArt.texture_of(piece.get("ref"), piece.get("dir")) != null, str(piece))


func test_벽은_끝나는_꼭짓점에서만_낮아진다() -> void:
	for piece: Dictionary in RockWalls.back_pieces(_layout()):
		var ends := _ends(piece.get("ref"))
		var corners := _corners(piece)
		for i: int in range(2):
			var last := corners[i] == Vector2i(0, 0) or corners[i] == Vector2i(9, 9)
			assert_eq(ends[i] == RockWalls.END, last, str(piece))


func test_앞턱은_출구_옆에서_낮아지고_출구를_비운다() -> void:
	var low: Array[Vector2i] = []
	for piece: Dictionary in RockWalls.front_pieces(_layout()):
		assert_ne(piece.get("cell"), Vector2i(4, 0) if piece.get("edge") == "s" else Vector2i(-1, -1))
		var ends := _ends(piece.get("ref"))
		var corners := _corners(piece)
		for i: int in range(2):
			if ends[i] == RockWalls.END:
				low.append(corners[i])
	assert_eq(low, [Vector2i(4, 0), Vector2i(5, 0)] as Array[Vector2i])


func test_벽_새김은_바위_벽에_세_칸으로_파인다() -> void:
	var layout := _layout([], CARVED)
	var found: Dictionary = {}
	for piece: Dictionary in RockWalls.back_pieces(layout):
		if Protocol.as_string(piece.get("ref")).contains("rockCarving"):
			found[piece.get("cell")] = piece.get("ref")
	assert_eq(found, {Vector2i(0, 4): "den/rockCarving0", Vector2i(0, 5): "den/rockCarving1",
		Vector2i(0, 6): "den/rockCarving2"})
	assert_eq(WallSets.extra_wall_props(layout, true), [] as Array[Dictionary], "돌판을 겹쳐 그리지 않는다")
	# 벽돌 벽에서는 지금처럼 돌판을 겹친다
	assert_eq(WallSets.extra_wall_props(_layout([], CARVED, "stone"), true).size(), 1)


func test_새김_옆이_곧은_벽이_아니면_돌판을_겹쳐_그린다() -> void:
	var props := [{"id": "c", "sprite": "prop/wall_carving_e", "cell": [0, 8], "blocks": false}]
	var layout := _layout([], props)
	for piece: Dictionary in RockWalls.back_pieces(layout):
		assert_false(Protocol.as_string(piece.get("ref")).contains("rockCarving"), str(piece))
	assert_eq(WallSets.extra_wall_props(layout, true).size(), 1)


func test_암반_조각은_모두_있고_이웃_칸마다_다르다() -> void:
	for x: int in range(RockWalls.FLOOR_CELLS):
		for y: int in range(RockWalls.FLOOR_CELLS):
			assert_true(KenneyArt.texture_of(RockWalls.floor_ref(Vector2i(x, y))) != null, "%d %d" % [x, y])
	assert_ne(RockWalls.floor_ref(Vector2i(0, 0)), RockWalls.floor_ref(Vector2i(1, 0)))
	assert_eq(RockWalls.floor_ref(Vector2i(0, 0)), RockWalls.floor_ref(Vector2i(5, 5)))


func test_석순은_칸마다_크기가_다르고_키보다_높지_않다() -> void:
	var seen: Dictionary = {}
	for cell: Vector2i in [Vector2i(2, 6), Vector2i(1, 2), Vector2i(6, 3)]:
		var prop := {"sprite": "prop/stalagmite", "cell": cell}
		seen[RoomArt.object_texture(prop)] = true
		assert_true(PropBounds.of_prop(prop).size.y < PropScales.CHARACTER_PX * 1.2)
	assert_eq(seen.size(), 3)


## 벽이 끝나는 꼭짓점에서는 벽과 앞턱이 화면의 같은 쪽에만 있다. 둘 다 닫히지 않으면 바위가 세로로 잘려 보인다
func test_벽이_끝나는_꼭짓점에서_앞턱도_닫힌다() -> void:
	for rows: Array in [[], BENT]:
		var layout := _layout(rows)
		var closed: Dictionary = {}
		for piece: Dictionary in RockWalls.back_pieces(layout):
			for i: int in range(2):
				if _ends(piece.get("ref"))[i] == RockWalls.END:
					closed[_corners(piece)[i]] = true
		assert_false(closed.is_empty())
		for piece: Dictionary in RockWalls.front_pieces(layout):
			for i: int in range(2):
				assert_eq(_ends(piece.get("ref"))[i] == RockWalls.CAP, closed.has(_corners(piece)[i]), str(piece))


func test_닫히는_끝의_그림은_세로로_잘리지_않는다() -> void:
	for ref: String in RockWalls.refs() + RockWalls.ledge_refs():
		if ref.contains("Carving"):
			continue
		var ledge := ref.contains("Ledge")
		for dir: String in (["n", "w"] if ledge else ["s", "e"]):
			var image := KenneyArt.texture_of(ref, dir).get_image()
			# 서·남 변은 그림의 왼쪽 반, 북·동 변은 오른쪽 반에 있다
			var left := 0 if dir == "e" or dir == "n" else 95
			for i: int in range(2):
				if _ends(ref)[i] != (RockWalls.CAP if ledge else RockWalls.END):
					continue
				var solid := 0
				for y: int in range(image.get_height()):
					if image.get_pixel(left + i * 96, y).a > 0.84:
						solid += 1
				assert_true(solid <= 10, "%s_%s %d: %dpx" % [ref, dir, i, solid])


func test_crag_는_덩어리_경계에만_뒤쪽_벽을_세운다() -> void:
	var cave := RockWalls.back_pieces(_layout(CRAG))
	var crag := RockWalls.back_pieces(_layout(CRAG, [], "crag"))
	assert_false(crag.is_empty())
	assert_true(crag.size() < cave.size(), "둘레에는 세우지 않는다")
	assert_eq(crag.size(), cave.filter(func(p: Dictionary) -> bool: return p.get("inner")).size())
	for piece: Dictionary in crag:
		assert_true(piece.get("inner"), str(piece))
		assert_true(KenneyArt.texture_of(piece.get("ref"), piece.get("dir")) != null, str(piece))
	# 앞턱은 cave 와 같다
	assert_eq(RockWalls.front_pieces(_layout(CRAG, [], "crag")), RockWalls.front_pieces(_layout(CRAG)))
	# 덩어리가 없으면 벽이 하나도 없다
	assert_eq(RockWalls.back_pieces(_layout([], [], "crag")), [] as Array[Dictionary])


func test_바위_틈은_놓은_칸의_벽_조각을_굴_입구로_바꾼다() -> void:
	for style: String in ["cave", "crag"]:
		var layout := _layout(CRAG, CLEFTS, style)
		var found: Array[String] = []
		for piece: Dictionary in RockWalls.back_pieces(layout):
			if piece.get("inner") and Protocol.as_string(piece.get("ref")).contains("rockMouth"):
				found.append("%s %s" % [piece.get("edge"), piece.get("cell")])
				assert_true(KenneyArt.texture_of(piece.get("ref"), piece.get("dir")) != null, str(piece))
		found.sort()
		assert_eq(found, ["n (4, 7)", "w (2, 6)"] as Array[String], style)
		assert_eq(WallSets.extra_wall_props(layout, true), [] as Array[Dictionary], "그림을 겹쳐 그리지 않는다")


func test_그_변에_바위_벽이_없는_틈은_겹쳐_그린다() -> void:
	var props := [{"id": "n", "sprite": "prop/rock_cleft_s", "cell": [6, 4], "blocks": false}]
	assert_eq(WallSets.extra_wall_props(_layout(CRAG, props, "crag"), true).size(), 1)
	assert_eq(WallSets.extra_wall_props(_layout([], CLEFTS, "stone"), true).size(), 2)
