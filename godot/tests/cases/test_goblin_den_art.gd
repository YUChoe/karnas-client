extends TestCase

## 고블린 굴 그림과 문장(item 193): 고블린 넷 도형, 고정 사물 그림, 올무 재사용, 보상 아이콘,
## 굴 문장 키. 그림 자체는 캡처로 본다.

const TEMPLATES: Array[String] = [
	"template_warren_goblin", "template_goblin_spearman", "template_goblin_slinger",
	"template_goblin_rust_helm",
]
## 서버 고정본 고정 사물 → 그림 키
const FIXTURES := {
	"goblin_snare": "prop/kobold_snare",
	"goblin_bundle": "prop/sack",
	"goblin_knotted_post": "prop/wooden_posts",
	"goblin_bone_midden": "prop/bone_pile",
	"goblin_red_cloth": "prop/straw_pallet",
	"goblin_boss_seat": "prop/straw_pallet",
}
const TEXT_KEYS: Array[String] = [
	"dungeon.name.goblin_den", "dungeon.goblin_den.enter", "dungeon.goblin_den.cleared",
	"dungeon.goblin_den.fade", "dungeon.locked",
]

var _translator: TranslatorService = null


func before_each() -> void:
	_translator = TranslatorService.new()
	_translator.load_translations()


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


# 고블린 넷

func test_고블린_굴_넷은_서로_다른_도형이고_모두_고블린_차림_그리기다() -> void:
	var shapes: Array[String] = []
	for template: String in TEMPLATES:
		var shape := EntitySprites.shape_of({"kind": "monster", "sprite": "monster/" + template})
		assert_false(shapes.has(shape), template)
		shapes.append(shape)
		assert_true(GoblinPainter.has_shape(shape), template)
		assert_true(EntitySprites.HUMANOID_SHAPES.has(shape), template)
		assert_true(RoomPainter.SHAPE_SCALES.has(shape), template)
		assert_true(RoomPainter.SHAPE_COLOURS.has(shape), template)
		assert_true(RoomPainter.SHAPE_SIZES.has(shape), template)
	assert_false(GoblinPainter.has_shape(EntitySprites.SHAPE_GOBLIN), "수풀 고블린은 그대로")
	assert_false(GoblinPainter.has_shape(EntitySprites.SHAPE_KOBOLD_CHIEF))


func test_수풀_고블린과_코볼드_도형은_바뀌지_않았다() -> void:
	var forest := {"kind": "monster", "sprite": "monster/template_forest_goblin"}
	assert_eq(EntitySprites.shape_of(forest), EntitySprites.SHAPE_GOBLIN)
	var kobold := {"kind": "monster", "sprite": "monster/template_kobold_chieftain"}
	assert_eq(EntitySprites.shape_of(kobold), EntitySprites.SHAPE_KOBOLD_CHIEF)


func test_두목은_다른_고블린보다_크다() -> void:
	var boss := RoomPainter.actor_size(EntitySprites.SHAPE_GOBLIN_BOSS)
	for shape: String in [EntitySprites.SHAPE_GOBLIN_WARREN, EntitySprites.SHAPE_GOBLIN_SPEARMAN,
			EntitySprites.SHAPE_GOBLIN_SLINGER]:
		assert_true(boss.y > RoomPainter.actor_size(shape).y, shape)
		assert_true(RoomPainter.SHAPE_SCALES[EntitySprites.SHAPE_GOBLIN_BOSS] > RoomPainter.SHAPE_SCALES[shape], shape)


func test_적대_고블린_넷은_무기_표식을_단다() -> void:
	for template: String in TEMPLATES:
		var entity := {"kind": "monster", "disposition": "hostile", "sprite": "monster/" + template}
		assert_true(EntitySprites.is_armed(entity), template)


# 고정 사물 그림

func test_고블린_굴_고정_사물은_기존_방_사물_그림으로_그린다() -> void:
	for template: String in FIXTURES:
		var art := ObjectArt.art_of(_object(template), Vector2i(3, 6), _layout())
		assert_eq(art.get("sprite"), FIXTURES[template], template)
		assert_false(KenneyArt.prop_entry(Protocol.as_string(art.get("sprite"))).is_empty(), template)
		assert_eq(ItemIcons.number_of("object/" + template), 0, template + " 는 소지품 아이콘이 없다")


func test_고블린_올무도_trap_armed_로_무장_풀림을_가른다() -> void:
	var armed := _object("goblin_snare", {"trap": {"armed": true, "effect_key": "snare"}})
	var sprung := _object("goblin_snare", {"trap": {"armed": false, "effect_key": "snare"}})
	assert_eq(ObjectArt.sprite_of(armed), "prop/kobold_snare")
	assert_eq(ObjectArt.sprite_of(sprung), ObjectArt.SNARE_SPRUNG)
	assert_eq(ObjectArt.sprite_of(_object("goblin_snare")), "prop/kobold_snare", "trap 이 없으면 무장")
	# 코볼드 올무도 그대로
	assert_eq(ObjectArt.sprite_of(_object("kobold_snare", {"trap": {"armed": false}})), ObjectArt.SNARE_SPRUNG)


# 아이콘

func test_고블린_굴_보상은_아이콘이_있다() -> void:
	for template: String in ["goblin_hook_knife", "knotted_cord_charm", "charcoal_burrow_sketch", "warren_rags"]:
		var number := ItemIcons.number_of("object/" + template)
		assert_true(number >= 1 and number <= IconSheet.count(), template)


# 문장

func test_굴_문장은_한국어와_영어가_모두_있다() -> void:
	for locale: String in ["ko", "en"]:
		_translator.set_locale(locale)
		for key: String in TEXT_KEYS:
			var text := _translator.t(key)
			assert_ne(text, key, "%s %s" % [locale, key])
			assert_false(text.is_empty(), key)
	_translator.set_locale("ko")
	assert_eq(_translator.t("dungeon.name.goblin_den"), "고블린 굴")
	_translator.set_locale("en")
	assert_eq(_translator.t("dungeon.name.goblin_den"), "Goblin Den")
