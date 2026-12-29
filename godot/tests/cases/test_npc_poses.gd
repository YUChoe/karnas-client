extends TestCase

## NPC 자세(posture-text): 서버 `pose` 를 아는 자세·구운 그림이 있을 때만 쓰고, 아니면 선 그림이다(옛 서버·새 자세 호환).
## 가구 자리는 NPC 칸의 사물이나 `seat` 사물 id 로 고른다. 굽기는 시험하지 않는다(창이 필요하다).

const SOLDIER := "monster/template_fort_soldier"
const PATHS := {SOLDIER: {"lie": "res://x@lie.png"}}


static func _layout(props: Array) -> RoomLayout:
	var layout := RoomLayout.new()
	for prop: Variant in props:
		layout.props.append(Protocol.as_dict(prop))
	return layout


func test_아는_자세이고_그림이_있을_때만_자세다() -> void:
	assert_eq(NpcPoses.pose_of({"pose": "lie"}, SOLDIER, PATHS), "lie")
	assert_eq(NpcPoses.pose_of({"pose": "sit"}, SOLDIER, PATHS), "", "구운 그림 없음")
	assert_eq(NpcPoses.pose_of({"pose": "dance"}, SOLDIER, PATHS), "", "모르는 자세")
	assert_eq(NpcPoses.pose_of({}, SOLDIER, PATHS), "", "자세 없음")


func test_칸의_가구_자리를_쓴다() -> void:
	var layout := _layout([{"id": "straw_mat_1", "sprite": "prop/straw_mat_e", "cell": Vector2i(2, 6)}])
	var seat := NpcPoses.seat_of("lie", Vector2i(2, 6), layout)
	assert_false(Protocol.as_bool(seat.get("floor")))
	assert_eq(seat.get("row"), Look3DStudio.NORTH_EAST)


func test_seat_id_는_옆_칸_가구를_가리킨다() -> void:
	var layout := _layout([{"id": "long_bench_1", "sprite": "prop/long_bench_e", "cell": Vector2i(2, 7)}])
	var seat := NpcPoses.seat_of("sit", Vector2i(3, 7), layout, "long_bench_1")
	var bench := Protocol.as_dict(Protocol.as_dict(NpcPoses.SEATS["prop/long_bench_e"]).get("sit"))
	var base: Vector2 = bench.get("offset")
	var expected := base + IsoGrid.cell_to_local(Vector2i(2, 7)) - IsoGrid.cell_to_local(Vector2i(3, 7))
	assert_eq(seat.get("offset"), expected)


func test_자리_없는_가구는_바닥_자세다() -> void:
	var layout := _layout([{"id": "barrel_1", "sprite": "prop/barrel_s", "cell": Vector2i(2, 6)}])
	assert_true(Protocol.as_bool(NpcPoses.seat_of("sit", Vector2i(2, 6), layout).get("floor")))


func test_벽에_기대어_잠들기는_벽_쪽_바닥_자리다() -> void:
	var seat := NpcPoses.seat_of(NpcPoses.SLEEP_WALL, Vector2i(2, 7), _layout([]))
	assert_true(Protocol.as_bool(seat.get("floor")))
	assert_eq(seat.get("offset"), Vector2(14, -7))
	assert_eq(seat.get("row"), Look3DStudio.SOUTH_WEST)


## 배경 인물 그림(figure_props.json)은 굽는 배율과 방에 그리는 배율(`PropScales`)이 같아야 크기가 맞는다
func test_배경_인물은_굽기와_그리기_배율이_같다() -> void:
	var data := Protocol.as_dict(JSON.parse_string(FileAccess.get_file_as_string("res://resources/looks/figure_props.json")))
	var props := Protocol.as_dict(data.get("props"))
	assert_true(props.size() >= 5)
	for name: Variant in props:
		var entry := Protocol.as_dict(props[name])
		assert_true(NpcPoses.POSES.has(Protocol.as_string(entry.get("pose"))), str(name))
		assert_eq(PropScales.scale_of("prop/%s" % name), Protocol.as_float(entry.get("scale")), str(name))


func test_자세_그림_경로표와_파일이_맞는다() -> void:
	for key: Variant in NpcSheetPaths.POSES:
		var poses := Protocol.as_dict(NpcSheetPaths.POSES[key])
		assert_eq(poses.keys().size(), NpcLooks.poses_of(Protocol.as_string(key)).size(), "%s 자세 수" % key)
		for pose: Variant in poses:
			var path := Protocol.as_string(poses[pose])
			assert_true(ResourceLoader.exists(path), path)
			var texture := load(path) as Texture2D
			assert_eq(Vector2i(texture.get_size()), NpcPoses.sheet_size(Protocol.as_string(pose)), path)
