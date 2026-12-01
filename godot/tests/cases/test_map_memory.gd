extends TestCase

## 지도 기억 검증. 합치기, 직렬화, 로컬 파일 저장과 불러오기.

const TEST_ROOT := "user://test_map_memory"


func before_each() -> void:
	_remove_tree(TEST_ROOT)


func _nearby(cx: int, cy: int, square: bool = false) -> NearbyMap:
	var rooms: Array = []
	for dy: int in range(-2, 3):
		for dx: int in range(-2, 3):
			if square or dx * dx + dy * dy <= 4:
				var room := {"x": cx + dx, "y": cy + dy, "room_type": "road"}
				if square:
					room["exits"] = []
				rooms.append(room)
	return NearbyMap.parse(rooms, {"x": cx, "y": cy, "room_type": "road",
		"exits": ["east"], "blocked_exits": []})


func test_합치면_현재_칸만_방문으로_표시한다() -> void:
	var memory := MapMemory.new()
	assert_true(memory.merge(_nearby(0, 0)))
	assert_eq(memory.size(), 13)
	assert_true(memory.is_visited(Vector2i(0, 0)))
	assert_false(memory.is_visited(Vector2i(1, 0)))


func test_같은_방을_다시_받으면_바뀐_것이_없다() -> void:
	var memory := MapMemory.new()
	memory.merge(_nearby(0, 0))
	assert_false(memory.merge(_nearby(0, 0)))


func test_이동하면_방문이_쌓인다() -> void:
	var memory := MapMemory.new()
	memory.merge(_nearby(0, 0))
	memory.merge(_nearby(1, 0))
	assert_true(memory.is_visited(Vector2i(0, 0)))
	assert_true(memory.is_visited(Vector2i(1, 0)))
	assert_eq(memory.size(), 13 + 5)


func test_좌표가_없으면_기억하지_않는다() -> void:
	var memory := MapMemory.new()
	var nearby := NearbyMap.parse([], {"room_type": "crypt"})
	assert_false(memory.merge(nearby))
	assert_eq(memory.size(), 0)


func test_방이_없다고_확인된_칸은_기억에서_지운다() -> void:
	var memory := MapMemory.new()
	memory.merge(_nearby(0, 0, true))
	assert_true(memory.has(Vector2i(2, 2)))
	var rooms: Array = [{"x": 0, "y": 0, "room_type": "road", "exits": []}]
	memory.merge(NearbyMap.parse(rooms, {"x": 0, "y": 0, "room_type": "road"}))
	assert_false(memory.has(Vector2i(2, 2)))


func test_지금_형식_모서리는_기억으로_옅게_채운다() -> void:
	var memory := MapMemory.new()
	memory.merge(_nearby(1, 1))
	var nearby := _nearby(0, 0)
	var view := Minimap.compose(nearby, memory)
	var cells: Dictionary = view["cells"]
	var dim: Dictionary = view["dim"]
	# (2,2)·(2,1)·(1,2) 는 (0,0) 원 밖이지만 (1,1) 에서 받은 적이 있다
	for at: Vector2i in [Vector2i(2, 2), Vector2i(2, 1), Vector2i(1, 2)]:
		assert_true(cells.has(at), str(at))
		assert_true(dim.has(at), str(at))
	assert_false(dim.has(Vector2i(0, 0)))
	assert_false(cells.has(Vector2i(-2, -2)))


func test_직렬화하고_되돌리면_같다() -> void:
	var memory := MapMemory.new()
	memory.merge(_nearby(0, 0, true))
	var church := {"x": 5, "y": 5, "room_type": "building", "exits": [],
		"facilities": ["sanctuary"], "has_passage": true, "blocked_exits": ["north"]}
	memory.merge(NearbyMap.parse([church], church))
	var data := memory.to_dict()
	assert_eq(data["version"], MapMemory.FORMAT_VERSION)

	var restored := MapMemory.from_dict(data)
	assert_eq(restored.size(), memory.size())
	var cell := restored.get_cell(Vector2i(5, 5))
	assert_eq(cell["facilities"], ["sanctuary"])
	assert_eq(cell["blocked_exits"], ["north"])
	assert_true(cell["has_passage"])
	assert_true(restored.is_visited(Vector2i(5, 5)))
	assert_false(restored.merge(_nearby(0, 0, true)), "되돌린 기억도 같은 값이다")


func test_모르는_버전과_깨진_항목은_버린다() -> void:
	assert_eq(MapMemory.from_dict({"version": 99, "rooms": [{"x": 0, "y": 0}]}).size(), 0)
	var memory := MapMemory.from_dict({"version": 1, "rooms": [
		{"x": 0, "y": 0, "room_type": "lava"}, {"x": "a", "y": 1}, "junk",
	]})
	assert_eq(memory.size(), 1)
	assert_eq(memory.get_cell(Vector2i(0, 0))["terrain"], Terrain.UNKNOWN)


func test_계정별_파일에_저장하고_불러온다() -> void:
	var path_a := MapMemoryStore.path_for("dev", "player-a", TEST_ROOT)
	var path_b := MapMemoryStore.path_for("dev", "player-b", TEST_ROOT)
	assert_ne(path_a, path_b)
	assert_ne(path_a, MapMemoryStore.path_for("production", "player-a", TEST_ROOT))

	var memory := MapMemory.new()
	memory.merge(_nearby(3, 4))
	assert_true(MapMemoryStore.save_memory(path_a, memory))
	assert_true(FileAccess.file_exists(path_a))

	var loaded := MapMemoryStore.load_memory(path_a)
	assert_eq(loaded.size(), 13)
	assert_true(loaded.is_visited(Vector2i(3, 4)))
	assert_eq(MapMemoryStore.load_memory(path_b).size(), 0, "다른 계정은 비어 있다")
	_remove_tree(TEST_ROOT)


func test_경로는_파일_이름으로_쓸_수_없는_문자를_지운다() -> void:
	var path := MapMemoryStore.path_for("", "../x:y", TEST_ROOT)
	assert_true(path.begins_with(TEST_ROOT + "/default/"), path)
	assert_false(path.get_file().contains(":"), path)
	assert_false(path.get_file().contains("/"), path)


func test_깨진_파일은_빈_기억으로_읽는다() -> void:
	var path := MapMemoryStore.path_for("dev", "broken", TEST_ROOT)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("{not json")
	file.close()
	assert_eq(MapMemoryStore.load_memory(path).size(), 0)
	_remove_tree(TEST_ROOT)


func _remove_tree(root: String) -> void:
	var dir := DirAccess.open(root)
	if dir == null:
		return
	for sub: String in dir.get_directories():
		_remove_tree(root.path_join(sub))
	for file_name: String in dir.get_files():
		DirAccess.remove_absolute(root.path_join(file_name))
	DirAccess.remove_absolute(root)
