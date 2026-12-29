extends TestCase

## 죽은 쥐(item 184): 바닥 그림(`object/dead_rat` → `prop/dead_rat`, ground 크기), 쌓임, 시트 밖 아이콘이
## 서버 `icon`(237) 보다 앞서는지. 그림 자체는 캡처로 본다.

const DEAD_RAT_ICON_FROM_SERVER := 237


static func _rat(extra: Dictionary = {}) -> Dictionary:
	var entity := {"id": "r1", "kind": "object", "template_id": "dead_rat", "sprite": "object/dead_rat",
		"icon": DEAD_RAT_ICON_FROM_SERVER, "cell": [3, 6]}
	entity.merge(extra, true)
	return entity


static func _layout(props: Array = []) -> RoomLayout:
	return RoomLayout.parse({
		"version": 1, "size": [9, 9], "floor": "ruins", "walls": {"style": "stone", "front": "low"},
		"exits": {"north": [4, 8]}, "blocked": [], "passage": null, "entry": [4, 1], "props": props,
	})


# 바닥 그림

func test_바닥_그림은_items_묶음이고_ground_크기다() -> void:
	var entry := KenneyArt.prop_entry("prop/dead_rat")
	assert_eq(entry.get("ref"), "items/deadRat")
	assert_eq(entry.get("layer"), KenneyArt.LAYER_OBJECT)
	assert_true(KenneyArt.texture_of(Protocol.as_string(entry.get("ref"))) != null, "그림 파일")
	assert_eq(PropScales.kind_of("prop/dead_rat"), "ground")
	var ratio := Protocol.as_float(PropScales.measure("prop/dead_rat").get("ratio"))
	var bounds: Array = PropScales.KINDS["ground"]
	assert_true(ratio > 0.1 and ratio <= float(bounds[1]), "키 대비 높이 %.2f" % ratio)


func test_죽은_쥐는_방_사물_그림이고_장식에_가려지지_않는다() -> void:
	var bones := _layout([{"id": "b", "sprite": "prop/bone_pile", "cell": [3, 6], "blocks": false}])
	var art := ObjectArt.art_of(_rat(), Vector2i(3, 6), bones)
	assert_eq(art.get("sprite"), "prop/dead_rat")
	assert_eq(art.get("cell"), Vector2i(3, 6))
	assert_true(Protocol.as_bool(art.get("loose")))
	assert_false(art.has("covered"))
	# sprite 가 없는 옛 서버도 template_id 로 찾는다
	assert_eq(ObjectArt.sprite_of({"kind": "object", "template_id": "dead_rat"}), "prop/dead_rat")


func test_한_칸에_여럿이면_바닥_물건처럼_어긋나게_그린다() -> void:
	var cell := Vector2i(3, 6)
	var first := RoomActors.build(_rat(), cell, EntityGroups.OBJECTS, 0, null, _layout())
	var third := RoomActors.build(_rat({"id": "r3"}), cell, EntityGroups.OBJECTS, 2, null, _layout())
	var first_prop := Protocol.as_dict(first.get("prop"))
	var third_prop := Protocol.as_dict(third.get("prop"))
	assert_eq(first_prop.get("sprite"), "prop/dead_rat")
	assert_eq(first_prop.get("offset"), Vector2.ZERO)
	assert_eq(third_prop.get("offset"), RoomPainter.object_foot(cell, 2) - IsoGrid.cell_to_local(cell))
	assert_ne(first.get("icon"), null, "이름표 높이와 누름 영역은 바닥 아이콘 크기 그대로")


func test_고정_사물은_어긋나지_않는다() -> void:
	var snare := {"id": "s", "kind": "object", "template_id": "kobold_snare", "sprite": "object/kobold_snare",
		"is_fixed": true}
	var actor := RoomActors.build(snare, Vector2i(3, 6), EntityGroups.OBJECTS, 2, null, _layout())
	assert_false(Protocol.as_dict(actor.get("prop")).has("offset"))


# 아이콘

func test_죽은_쥐_아이콘은_서버_icon_보다_앞선다() -> void:
	assert_eq(ItemIcons.number_of_item(_rat()), IconSheet.DEAD_RAT)
	assert_eq(ItemIcons.number_of("object/dead_rat"), IconSheet.DEAD_RAT)
	assert_eq(ItemIcons.number_of_text({"params": {"sprite": "object/dead_rat"}}), IconSheet.DEAD_RAT)
	# 다른 물건은 서버 icon 그대로
	assert_eq(ItemIcons.number_of_item({"sprite": "object/bread", "icon": DEAD_RAT_ICON_FROM_SERVER}),
		DEAD_RAT_ICON_FROM_SERVER)


func test_시트_밖_아이콘은_시트_번호와_겹치지_않는다() -> void:
	assert_true(IconSheet.EXTRA_BASE > IconSheet.count())
	assert_true(IconSheet.is_extra(IconSheet.DEAD_RAT))
	assert_false(IconSheet.is_extra(IconSheet.count()))
	assert_false(IconSheet.is_extra(IconSheet.EXTRA_BASE + IconSheet.EXTRAS.size()))
	assert_eq(IconSheet.texture_of(IconSheet.EXTRA_BASE + IconSheet.EXTRAS.size()), null)


func test_죽은_쥐_아이콘은_32칸이고_방_그림은_2배다() -> void:
	var texture := IconSheet.texture_of(IconSheet.DEAD_RAT)
	assert_true(texture != null, "아이콘 파일")
	if texture != null:
		assert_eq(texture.get_size(), Vector2(IconSheet.CELL, IconSheet.CELL))
	var room := IconSheet.room_texture_of(IconSheet.DEAD_RAT)
	assert_true(room != null)
	if room != null:
		assert_eq(room.get_size(), Vector2(64, 64))
	var rect := IconSheet.make_rect(IconSheet.DEAD_RAT)
	assert_true(rect.texture != null)
	rect.free()


func test_리넨_옷은_서버_icon_보다_앞서는_따로_만든_아이콘이다() -> void:
	# item 271. 상의는 85, 하의는 87 이던 자리다
	for pair: Array in [["tutorial_linen_shirt", IconSheet.LINEN_SHIRT], ["tutorial_linen_trousers", IconSheet.LINEN_TROUSERS]]:
		var number: int = pair[1]
		assert_eq(ItemIcons.number_of("object/%s" % pair[0]), number)
		assert_eq(ItemIcons.number_of_item({"sprite": "object/%s" % pair[0], "icon": 85}), number)
		assert_eq(IconSheet.texture_of(number).get_size(), Vector2(IconSheet.CELL, IconSheet.CELL))
