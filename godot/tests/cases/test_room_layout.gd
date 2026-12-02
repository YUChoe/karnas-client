extends TestCase

## `room_info.room.layout` 읽기. 예시는 서버 `docs/protocol/server-to-client.md`
## 의 room_info 예시다.


static func sample() -> Dictionary:
	return {
		"version": 1,
		"size": [9, 9],
		"floor": "gate",
		"walls": {"style": "stone", "front": "low"},
		"exits": {"north": [4, 8], "east": [8, 4], "south": [4, 0]},
		"blocked": [[0, 4]],
		"passage": [6, 6],
		"entry": [4, 4],
		"props": [
			{"id": "torch_l", "sprite": "prop/torch", "cell": [3, 0], "blocks": false},
		],
	}


func test_계약_예시를_읽는다() -> void:
	var layout := RoomLayout.parse(sample())
	assert_true(layout != null)
	assert_eq(layout.floor_key, "gate")
	assert_eq(layout.exit_at(Vector2i(4, 8)), "north")
	assert_eq(layout.exit_at(Vector2i(8, 4)), "east")
	assert_eq(layout.exit_at(Vector2i(4, 0)), "south")
	assert_eq(layout.exit_at(Vector2i(0, 4)), "")
	assert_true(layout.is_blocked(Vector2i(0, 4)))
	assert_true(layout.is_passage(Vector2i(6, 6)))
	assert_eq(layout.entry, Vector2i(4, 4))
	assert_eq(layout.props.size(), 1)
	assert_true(layout.has_walls())
	assert_true(layout.has_front_walls())


func test_야외는_벽이_없다() -> void:
	var doc := sample()
	doc["walls"] = {"style": "none", "front": "none"}
	doc["passage"] = null
	var layout := RoomLayout.parse(doc)
	assert_false(layout.has_walls())
	assert_false(layout.has_front_walls())
	assert_false(layout.is_passage(Vector2i(6, 6)))


func test_막는_장식물_칸은_설_수_없다() -> void:
	var doc := sample()
	doc["props"] = [{"id": "crate", "sprite": "prop/crate", "cell": [2, 2], "blocks": true}]
	var layout := RoomLayout.parse(doc)
	assert_true(layout.is_blocked(Vector2i(2, 2)))
	assert_false(layout.is_blocked(Vector2i(3, 3)))


func test_모르는_버전과_크기는_읽지_않는다() -> void:
	var doc := sample()
	doc["version"] = 2
	assert_eq(RoomLayout.parse(doc), null, "버전")
	doc = sample()
	doc["size"] = [10, 10]
	assert_eq(RoomLayout.parse(doc), null, "크기")
	assert_eq(RoomLayout.parse(null), null, "null")
	assert_eq(RoomLayout.parse("layout"), null, "문자열")


func test_격자_밖_칸은_버린다() -> void:
	var doc := sample()
	doc["exits"] = {"north": [4, 9]}
	doc["blocked"] = [[9, 9], [1, 1]]
	var layout := RoomLayout.parse(doc)
	assert_eq(layout.exits.size(), 0)
	assert_eq(layout.blocked.size(), 1)


func test_모르는_바닥은_중립_바닥이다() -> void:
	assert_eq(RoomPainter.floor_colour("unknown"), RoomPainter.NEUTRAL_FLOOR)
	assert_eq(RoomPainter.floor_colour("flagstone"), RoomPainter.NEUTRAL_FLOOR)
	assert_eq(RoomPainter.floor_colour("forest"), Terrain.color_of("forest"))
