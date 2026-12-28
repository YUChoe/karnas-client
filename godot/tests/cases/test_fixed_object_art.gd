extends TestCase

## 방 고정 사물의 그림(`ObjectArt`)과 누름 영역(`PropBounds`). 그림이 없는 고정 사물은 회색 네모로 보이므로
## 새 고정 사물(`ItemIcons.KIND_NONE`)은 그림 표나 이유를 적은 "그림 없음" 표에 있어야 한다.

## 첫 장 고정 사물 → 방 사물 그림
const LINKED := {
	"training_dummy": "prop/scarecrow",
	"common_well": "prop/well",
	"ration_board": "prop/notice_board",
	"bridge_rules_board": "prop/notice_board",
	"village_notice_board": "prop/notice_board",
	"armory_rack": "prop/weapon_stand",
	"mossy_stone_table": "prop/alva_table",
	"small_box": "prop/wooden_crate",
}


static func _layout(props: Array = []) -> RoomLayout:
	return RoomLayout.parse({
		"version": 1, "size": [9, 9], "floor": "town", "walls": {"style": "none", "front": "none"},
		"exits": {"north": [4, 8], "south": [4, 0]}, "blocked": [], "passage": null, "entry": [4, 1],
		"props": props,
	})


static func _object(template: String) -> Dictionary:
	return {"id": "o1", "kind": "object", "template_id": template, "sprite": "object/" + template, "is_fixed": true}


func test_그림_없는_고정_사물은_그림_표나_그림_없음_표에_있다() -> void:
	for key: String in ItemIcons.DEFAULT_KINDS:
		if ItemIcons.DEFAULT_KINDS[key] != ItemIcons.KIND_NONE:
			continue
		assert_true(ObjectArt.PROPS.has(key) != ObjectArt.NO_ART.has(key),
			key + " 는 ObjectArt.PROPS 나 NO_ART(이유와 함께) 중 한 곳에만 있어야 한다")
	for key: String in ObjectArt.NO_ART:
		assert_false(Protocol.as_string(ObjectArt.NO_ART[key]).is_empty(), key + " 의 이유")


func test_고정_사물_그림은_모두_그림_파일이_있다() -> void:
	for key: String in ObjectArt.PROPS:
		var entry := KenneyArt.prop_entry(Protocol.as_string(ObjectArt.PROPS[key]))
		assert_eq(entry.get("layer"), KenneyArt.LAYER_OBJECT, key)
		assert_true(KenneyArt.texture_of(Protocol.as_string(entry.get("ref")), "s") != null, key)


func test_첫_장_고정_사물은_방_사물_그림으로_그린다() -> void:
	for template: String in LINKED:
		var art := ObjectArt.art_of(_object(template), Vector2i(3, 6), _layout())
		assert_eq(art.get("sprite"), LINKED[template], template)


func test_장식에_붙은_사물은_장식이_없으면_그림을_더하지_않는다() -> void:
	assert_eq(ObjectArt.art_of(_object("hunting_ledger"), Vector2i(2, 7), _layout()), {})
	var shelf := _layout([{"id": "records_1", "sprite": "prop/records_pile_s", "cell": [2, 7], "blocks": true}])
	var art := ObjectArt.art_of(_object("hunting_ledger"), Vector2i(2, 7), shelf)
	assert_true(Protocol.as_bool(art.get("covered")), "같은 칸 기록 더미가 장부를 보여 준다")


func test_소탕대_게시문은_종이_아이콘이다() -> void:
	# 수레 칸이 막힌 칸이라 서버가 게시문을 수레 칸에 두지 못한다. 장식 대신 읽을거리 아이콘으로 보인다
	assert_eq(ObjectArt.art_of(_object("clearing_party_notice"), Vector2i(5, 5), _layout()), {})
	assert_eq(ItemIcons.number_of("object/clearing_party_notice"), ItemIcons.number_of("object/rumour_note"))
	assert_true(ItemIcons.number_of("object/clearing_party_notice") > 0)


func test_작은_상자는_템플릿이_없으면_그림_없이_네모다() -> void:
	# 서버가 small_box 템플릿을 내기 전 행은 그림 열쇠가 기본값(default/object)이다
	var old := {"id": "o3", "kind": "object", "sprite": "default/object", "is_fixed": true}
	assert_eq(ObjectArt.art_of(old, Vector2i(2, 2), _layout()), {})
	assert_eq(ItemIcons.number_of_item(old), 0)


func test_누름_영역은_그림의_불투명한_부분이다() -> void:
	var actor := RoomActors.build(_object("training_dummy"), Vector2i(4, 4), EntityGroups.OBJECTS, 0, null, _layout())
	var rect := PropBounds.of_actor(actor)
	assert_true(rect.has_area())
	var foot := IsoGrid.cell_to_local(Vector2i(4, 4))
	var box := RoomPainter.object_box(foot, false)
	assert_true(rect.size.y > box.size.y * 2.0, "허수아비는 회색 네모보다 훨씬 크다 %s" % str(rect))
	assert_true(rect.end.y <= foot.y + IsoGrid.TILE_H, "발밑 아래로 내려가지 않는다 %s" % str(rect))
	var full := KenneyArt.draw_rect(Vector2(192, 384), foot, false, PropScales.scale_of("prop/scarecrow"))
	assert_true(rect.size.y < full.size.y * 0.8, "그림 위쪽의 빈 여백은 뺀다")


func test_가린_장식이_있으면_장식의_그림으로_누른다() -> void:
	var bones := _layout([{"id": "b", "sprite": "prop/bone_pile", "cell": [3, 6], "blocks": false}])
	var actor := RoomActors.build({"id": "o2", "kind": "object", "template_id": "kobold_bone_pile",
		"sprite": "object/kobold_bone_pile"}, Vector2i(3, 6), EntityGroups.OBJECTS, 0, null, bones)
	assert_eq(PropBounds.of_actor(actor), PropBounds.of_prop(bones.props[0]))
	assert_true(PropBounds.of_actor(actor).has_area())


func test_그림이_없는_사물은_빈_사각형이다() -> void:
	var actor := RoomActors.build(_object("worn_epitaph"), Vector2i(3, 6), EntityGroups.OBJECTS, 0, null, _layout())
	assert_false(PropBounds.of_actor(actor).has_area())
	assert_false(PropBounds.of_actor({}).has_area())
