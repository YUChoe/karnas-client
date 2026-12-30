extends TestCase

## 코볼드 굴 그림(item 173 C5): 동굴 벽 세트, 새 사물 그림, 고정 사물 그림(`ObjectArt`),
## 올무 무장·풀림, 보상·고정 사물 아이콘, 코볼드 넷 도형. 그림 자체는 캡처로 본다.

## C5 에서 그림을 붙인 사물 키
const DEN_PROPS: Array[String] = [
	"prop/bone_pile", "prop/mushroom_pillar", "prop/dawn_shaft", "prop/kobold_snare",
	"prop/kobold_snare_sprung", "prop/alva_table", "prop/claw_marks",
]
## 서버 고정본 고정 사물(S7) → 그림 키
const FIXTURES := {
	"dawn_shaft": "prop/dawn_shaft",
	"kobold_snare": "prop/kobold_snare",
	"alva_offering_table": "prop/alva_table",
	"kobold_bone_pile": "prop/bone_pile",
	"cave_mushroom_pillar": "prop/mushroom_pillar",
	"kobold_cache": "prop/sack",
	"kobold_claw_marks": "prop/claw_marks",
}


static func _layout(props: Array = []) -> RoomLayout:
	return RoomLayout.parse({
		"version": 1, "size": [9, 9], "floor": "cave", "walls": {"style": "cave", "front": "low"},
		"exits": {"north": [4, 8], "south": [4, 0]}, "blocked": [], "passage": null, "entry": [4, 1],
		"props": props,
	})


static func _object(template: String, extra: Dictionary = {}) -> Dictionary:
	var entity := {"id": "o1", "kind": "object", "template_id": template, "sprite": "object/" + template,
		"cell": [3, 6], "is_fixed": true}
	entity.merge(extra, true)
	return entity


# 벽과 바닥

func test_동굴_벽_세트는_den_조각이고_쓰는_방향_파일이_있다() -> void:
	var refs := WallSets.refs_of("cave")
	assert_false(refs.is_empty())
	var ledges := RockWalls.ledge_refs()
	for ref: String in refs:
		assert_true(ref.begins_with("den/rock"), ref)
		# 뒤쪽 벽은 북·서 줄(S, E), 앞턱은 남·동 줄(N, W) 방향만 쓴다
		for letter: String in (["N", "W"] if ledges.has(ref) else ["S", "E"]):
			var path := "%s%s_%s.png" % [KenneyArt.pack_dir("den"), ref.get_slice("/", 1), letter]
			assert_true(FileAccess.file_exists(path), path)


func test_동굴_벽은_출구에_굴_입구를_내고_앞벽은_낮은_바위다() -> void:
	var layout := _layout()
	var door := {}
	for piece: Dictionary in Protocol.as_array(WallSets.back_pieces(layout)):
		if piece.get("cell") == Vector2i(4, 8):
			door = piece
	assert_true(Protocol.as_string(door.get("ref")).begins_with("den/rockMouth"), str(door))
	for piece: Dictionary in Protocol.as_array(WallSets.front_pieces(layout)):
		assert_true(Protocol.as_string(piece.get("ref")).begins_with("den/rockLedge"), str(piece))
		assert_ne(piece.get("cell"), Vector2i(4, 0), "남쪽 출구 칸은 비운다")


# 사물

func test_새_사물은_den_그림이고_배율_표에_있다() -> void:
	for key: String in DEN_PROPS:
		var entry := KenneyArt.prop_entry(key)
		assert_true(Protocol.as_string(entry.get("ref")).begins_with("den/"), key)
		assert_eq(entry.get("layer"), KenneyArt.LAYER_OBJECT, key)
		assert_true(KenneyArt.texture_of(entry.get("ref"), "s") != null, key)
		assert_true(PropScales.PROPS.has(key), key)


func test_올무_두_그림은_다르고_풀린_올무가_더_높다() -> void:
	var armed := KenneyArt.prop_entry("prop/kobold_snare")
	var sprung := KenneyArt.prop_entry("prop/kobold_snare_sprung")
	assert_ne(armed.get("ref"), sprung.get("ref"))
	assert_eq(PropScales.kind_of("prop/kobold_snare"), "ground")
	var low := Protocol.as_float(PropScales.measure("prop/kobold_snare").get("ratio"))
	var high := Protocol.as_float(PropScales.measure("prop/kobold_snare_sprung").get("ratio"))
	assert_true(high > low, "풀린 올무는 가지가 곧게 선다 %.2f > %.2f" % [high, low])


# 고정 사물 그림

func test_고정_사물은_방_사물_그림으로_그린다() -> void:
	for template: String in FIXTURES:
		var art := ObjectArt.art_of(_object(template), Vector2i(3, 6), _layout())
		assert_eq(art.get("sprite"), FIXTURES[template], template)
		assert_eq(art.get("cell"), Vector2i(3, 6), template)
		assert_false(KenneyArt.prop_entry(Protocol.as_string(art.get("sprite"))).is_empty(), template)


func test_올무는_trap_armed_로_그림을_가른다() -> void:
	var armed := _object("kobold_snare", {"trap": {"armed": true, "effect_key": "snare"}})
	var sprung := _object("kobold_snare", {"trap": {"armed": false, "effect_key": "snare"}})
	assert_eq(ObjectArt.sprite_of(armed), "prop/kobold_snare")
	assert_eq(ObjectArt.sprite_of(sprung), ObjectArt.SNARE_SPRUNG)
	assert_eq(ObjectArt.sprite_of(_object("kobold_snare")), "prop/kobold_snare", "trap 이 없으면 무장")
	assert_eq(ObjectArt.sprite_of(_object("kobold_snare", {"trap": null})), "prop/kobold_snare")


func test_같은_칸에_장식이_있으면_장식이_보여_준다() -> void:
	var bones := _layout([{"id": "b", "sprite": "prop/bone_pile", "cell": [3, 6], "blocks": false}])
	var covered := ObjectArt.art_of(_object("kobold_bone_pile"), Vector2i(3, 6), bones)
	assert_true(Protocol.as_bool(covered.get("covered")))
	assert_eq(Protocol.as_dict(covered.get("cover")).get("id"), "b", "누름 영역은 가린 장식으로 잡는다")
	# 바닥 층 장식(웅덩이)은 가리지 않는다
	var puddle := _layout([{"id": "p", "sprite": "prop/puddle", "cell": [3, 6], "blocks": false}])
	assert_eq(ObjectArt.art_of(_object("kobold_snare"), Vector2i(3, 6), puddle).get("sprite"),
		"prop/kobold_snare")
	# 다른 칸 장식은 상관없다
	assert_eq(ObjectArt.art_of(_object("kobold_bone_pile"), Vector2i(2, 6), bones).get("sprite"),
		"prop/bone_pile")


func test_표에_없는_물건과_칸_없는_엔티티는_그림이_없다() -> void:
	assert_eq(ObjectArt.art_of(_object("bread"), Vector2i(3, 6), _layout()), {})
	assert_eq(ObjectArt.art_of(_object("dawn_shaft"), null, _layout()), {})


func test_방_엔티티_항목은_고정_사물에_prop_를_싣는다() -> void:
	var actor := RoomActors.build(_object("kobold_snare"), Vector2i(3, 6), EntityGroups.OBJECTS, 0, null,
		_layout())
	assert_eq(Protocol.as_dict(actor.get("prop")).get("sprite"), "prop/kobold_snare")
	var bones := _layout([{"id": "b", "sprite": "prop/bone_pile", "cell": [3, 6], "blocks": false}])
	var covered := RoomActors.build(_object("kobold_bone_pile"), Vector2i(3, 6), EntityGroups.OBJECTS, 0,
		null, bones)
	assert_false(covered.has("prop"))
	assert_eq(covered.get("texture"), IconSheet.blank(), "장식이 보여 주므로 빈 그림")
	assert_eq(covered.get("icon"), null)
	var bread := RoomActors.build(_object("bread"), Vector2i(3, 6), EntityGroups.OBJECTS, 0, null, _layout())
	assert_false(bread.has("prop"))
	assert_ne(bread.get("icon"), null, "보통 물건은 아이콘 그대로")


# 아이콘

func test_코볼드_보상은_아이콘이_있고_고정_사물은_없다() -> void:
	for template: String in ["kobold_trinket", "kobold_flint_charm", "burrow_map_scrap", "kobold_pick"]:
		var number := ItemIcons.number_of("object/" + template)
		assert_true(number >= 1 and number <= IconSheet.count(), template)
		assert_false(ItemIcons.KIND_ICONS.values().has(number), template + " 는 종류 기본 아이콘이 아니다")
	for template: String in FIXTURES:
		assert_eq(ItemIcons.number_of("object/" + template), 0, template)


# 코볼드 넷

func test_코볼드_넷은_서로_다른_도형이고_모두_코볼드_그리기다() -> void:
	var shapes: Array[String] = []
	for template: String in ["template_kobold_scavenger", "template_kobold_slinger", "template_kobold_trapper",
			"template_kobold_chieftain"]:
		var shape := EntitySprites.shape_of({"kind": "monster", "sprite": "monster/" + template})
		assert_false(shapes.has(shape), template)
		shapes.append(shape)
		assert_true(KoboldPainter.has_shape(shape), template)
		assert_true(EntitySprites.HUMANOID_SHAPES.has(shape), template)
	assert_false(KoboldPainter.has_shape(EntitySprites.SHAPE_GOBLIN))
	assert_false(KoboldPainter.has_shape(EntitySprites.SHAPE_PERSON))
