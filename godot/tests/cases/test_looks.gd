extends TestCase

## 외형 카탈로그·초안·그릴 모습(spec.client.char-appearance tasks 1.1~1.3). 서버 계약 예시
## (entities.md "player" 의 `look`)를 쓴다.

const LOOK := {
	"body": "body_1", "hair": "hair_braid", "beard": "beard_none", "torso": "torso_vest", "arms": "arms_rolled",
	"hands": "hands_wraps", "legs": "legs_trousers", "feet": "feet_boots", "skin": "skin_6", "hair_c": "hc_copper",
	"torso_c": "cl_rust", "legs_c": "cl_umber", "feet_c": "fc_brown",
}


func test_카탈로그는_owner_결정의_수다() -> void:
	var counts := {
		"body": 2, "hair": 24, "beard": 10, "torso": 12, "arms": 8, "hands": 3, "legs": 12, "feet": 4,
		"skin": 10, "hair_c": 16, "torso_c": 20, "legs_c": 20, "feet_c": 8,
	}
	for key: String in Looks.KEYS:
		assert_eq(Looks.values(key).size(), counts[key], key)
		assert_true(Looks.values(key).has(Looks.default_of(key)), "기본값이 목록에 있다: " + key)
	assert_eq(Looks.colour_of("skin", "skin_6"), Color("b07a52"))


func test_모르는_id_와_빠진_키는_기본값이다() -> void:
	var look := LOOK.duplicate()
	look["hair"] = "hair_from_the_future"
	look.erase("beard")
	var normal := Looks.normalize(look)
	assert_eq(normal["hair"], "hair_short")
	assert_eq(normal["beard"], "beard_none")
	assert_eq(normal["torso"], "torso_vest")
	assert_eq(Looks.normalize(null)["skin"], "skin_5")
	assert_eq(Looks.colour_of("torso_c", "cl_nope"), Looks.colour_of("torso_c", "cl_ash"))


func test_넘기기는_끝에서_처음으로_돈다() -> void:
	var look := LOOK.duplicate()
	look["feet"] = "feet_wraps"
	assert_eq(Looks.stepped(look, "feet", 1)["feet"], "feet_bare")
	assert_eq(Looks.stepped(look, "feet", -1)["feet"], "feet_boots")
	assert_eq(Looks.ordinal("hair", "hair_braid"), 18)


func test_바뀐_키와_비용() -> void:
	var edit := LookEdit.new(LOOK, LookEdit.Mode.NPC, 15)
	assert_eq(edit.cost(), 0)
	edit.set_value("beard", "beard_full")
	edit.step("body", 1)
	edit.set_value("skin", "skin_2")
	assert_eq(edit.changed(), ["body", "beard", "skin"] as Array[String])
	assert_eq(edit.cost(), 45)
	assert_eq(edit.params()["expected_cost"], 45)
	assert_eq(edit.params()["look"]["body"], "body_2")
	# 서버가 다른 비용을 알리면 그 값으로 확인받고, 다시 고치면 버린다
	edit.server_cost = 30
	assert_eq(edit.cost(), 30)
	edit.set_value("hair", "hair_bun")
	assert_eq(edit.cost(), 60)
	edit.revert()
	assert_eq(edit.changed(), [] as Array[String])


func test_옷_키는_고르지_않고_보내지_않는다() -> void:
	var edit := LookEdit.new(LOOK, LookEdit.Mode.NPC, 15)
	edit.set_value("torso", "torso_jerkin")
	edit.set_value("torso_c", "cl_teal")
	assert_eq(edit.draft["torso"], "torso_vest", "옷은 입은 장비가 정한다")
	assert_eq(edit.cost(), 0)
	# 옛 저장값처럼 옷 키가 달라도 비용에 세지 않는다
	var worn := LOOK.duplicate()
	worn["torso"] = "torso_shirt"
	assert_eq(Looks.changed_keys(LOOK, worn), [] as Array[String])
	edit.set_value("hair", "hair_bun")
	var look: Dictionary = edit.params()["look"]
	assert_eq(look.keys(), Looks.CHOICE_KEYS, "look_set 은 신체 5키만")
	assert_eq(look["hair"], "hair_bun")
	assert_eq(Protocol.as_dict(edit.params(true)["look"]).keys(), Looks.CHOICE_KEYS)


func test_만들기와_무료는_비용이_없다() -> void:
	var create := LookEdit.new(LOOK, LookEdit.Mode.CREATE, 15)
	create.set_value("hair", "hair_bun")
	assert_eq(create.cost(), 0)
	assert_eq(create.params(true)["look"]["hair"], "hair_braid", "그대로는 받은 외형")
	assert_eq(create.params(true)["expected_cost"], 0)
	var free := LookEdit.new(LOOK, LookEdit.Mode.FREE, 15)
	free.set_value("hair", "hair_bun")
	assert_eq(free.cost(), 0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	create.randomize_draft(rng)
	assert_eq(Looks.normalize(create.draft), create.draft, "무작위도 카탈로그 값")
	for key: String in Looks.KEYS:
		if not Looks.CHOICE_KEYS.has(key):
			assert_eq(create.draft[key], LOOK[key], "무작위는 신체 키만: " + key)


func test_장비가_가린_부위는_장비_색이다() -> void:
	var gear := {"chest": LookLayers.METAL, "head": LookLayers.LEATHER, "feet": LookLayers.CLOTH, "ring": "metal"}
	var figure := LookLayers.figure(LOOK, gear)
	var parts: Dictionary = figure["gear"]
	assert_eq(parts.keys().size(), 3)
	assert_eq(parts["torso"], LookLayers.GEAR_COLOURS[LookLayers.METAL])
	assert_eq(parts["head"], LookLayers.GEAR_COLOURS[LookLayers.LEATHER])
	assert_false(parts.has("legs"), "빈 칸은 가리지 않는다")
	assert_eq(figure["torso"], "torso_vest", "외형 값은 그대로 둔다")


func test_색조는_옷_부위에만_섞는다() -> void:
	var tint := Color("ff0000")
	var plain := LookLayers.figure(LOOK)
	var tinted := LookLayers.figure(LOOK, {}, tint)
	assert_eq(tinted["skin_rgb"], plain["skin_rgb"])
	assert_eq(tinted["hair_rgb"], plain["hair_rgb"])
	assert_eq(tinted["feet_rgb"], plain["feet_rgb"])
	var torso: Color = plain["torso_rgb"]
	var legs: Color = plain["legs_rgb"]
	assert_eq(tinted["torso_rgb"], torso.lerp(tint, 0.5))
	assert_eq(tinted["sleeve_rgb"], torso.lerp(tint, 0.5))
	assert_eq(tinted["legs_rgb"], legs.lerp(tint, 0.5))
	# 장비 위에도 스킨이 먼저다
	var armoured := LookLayers.figure(LOOK, {"chest": LookLayers.METAL}, tint)
	var metal: Color = LookLayers.GEAR_COLOURS[LookLayers.METAL]
	assert_eq(armoured["gear"]["torso"], metal.lerp(tint, 0.5))


func test_머리와_수염_윤곽은_모두_그릴_수_있다() -> void:
	for id: String in Looks.values("hair"):
		var shapes := LookShapes.hair_polygons(id)
		assert_eq(shapes.is_empty(), id == "hair_none", id)
		for shape: PackedVector2Array in shapes:
			assert_false(Geometry2D.triangulate_polygon(shape).is_empty(), id)
			for point: Vector2 in shape:
				assert_true(absf(point.x) <= 15.0 and point.y <= -18.0 and point.y >= -60.0, "%s %s" % [id, point])
	for id: String in Looks.values("beard"):
		for shape: PackedVector2Array in LookShapes.beard_polygons(id):
			assert_false(Geometry2D.triangulate_polygon(shape).is_empty(), id)


func test_호는_반원을_그린다() -> void:
	var shapes := SvgPath.polygons("M-10,0 A10,10 0 0 1 10,0Z")
	assert_eq(shapes.size(), 1)
	var top := 0.0
	for point: Vector2 in shapes[0]:
		top = minf(top, point.y)
	assert_true(absf(top + 10.0) < 0.5, "위로 볼록: %s" % top)


func test_플레이어는_외형으로_그리고_이름표_색으로_가른다() -> void:
	var other := {"id": "p2", "kind": "player", "look": LOOK, "name": "Rowan"}
	var actor := RoomActors.build(other, Vector2i(1, 1), EntityGroups.PLAYERS, 0, null)
	assert_false(Protocol.as_dict(actor["figure"]).is_empty())
	assert_eq(actor["colour"], RoomActors.PLAYER_LABEL)
	assert_eq(RoomActors.ring_of(actor), RoomActors.PLAYER_RING)
	var me := EntityGroups.self_entity({"id": "me", "display_name": "Me", "look": LOOK,
		"gear_look": {"chest": LookLayers.METAL}})
	var mine := RoomActors.build(me, Vector2i(2, 2), EntityGroups.PLAYERS, 0, null)
	assert_eq(mine["colour"], RoomActors.SELF_LABEL)
	assert_true(Protocol.as_dict(Protocol.as_dict(mine["figure"]).get("gear")).has("torso"), "내 장비(player_state)가 가린다")
	assert_eq(RoomActors.ring_of(mine), null, "내 고리는 따로 그린다")
	# 외형이 없는 옛 서버와 몬스터는 지금 도형
	var old := RoomActors.build({"id": "p3", "kind": "player"}, Vector2i(3, 3), EntityGroups.PLAYERS, 0, null)
	assert_true(Protocol.as_dict(old["figure"]).is_empty())
	var rat := {"id": "m", "kind": "monster", "disposition": "hostile", "look": LOOK}
	assert_true(Protocol.as_dict(RoomActors.build(rat, Vector2i(4, 4), EntityGroups.ENEMIES, 0, null)["figure"]).is_empty())


func test_외형_입력은_대화_입력칸을_띄우지_않는다() -> void:
	var transcript := DialogueTranscript.new()
	transcript.apply({"dialogue_id": "d", "lines": [], "choices": [{"index": 8, "text": "back"}],
		"input": {"kind": "look", "max_length": 0, "cost_per_item": {"silver": 15}}})
	assert_false(transcript.text_input())
	assert_false(transcript.input_enabled())
	assert_eq(transcript.submit("x"), "")
	transcript.apply({"dialogue_id": "d", "lines": [], "choices": [], "input": {"kind": "display_name", "max_length": 12}})
	assert_true(transcript.text_input())
