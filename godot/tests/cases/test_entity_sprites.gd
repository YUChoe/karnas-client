extends TestCase

## 엔티티 그림 열쇠의 대체 순서(아이소 tasks 4.2). 서버 `docs/protocol/entities.md`
## "그림 열쇠" 의 예시 열쇠를 쓴다.

const ICON := "res://resources/icon/icon-256.png"


static func wilmer() -> Dictionary:
	return {
		"kind": "monster", "disposition": "friendly",
		"sprite": "npc/merchant_wilmer", "sprite_template": "monster/template_town_merchant",
	}


func test_후보는_계약의_대체_순서다() -> void:
	assert_eq(EntitySprites.candidates(wilmer()), [
		"npc/merchant_wilmer", "monster/template_town_merchant",
		"default/monster_friendly", "default/monster",
	] as Array[String])
	var potion := {"kind": "object", "sprite": "object/health_potion"}
	assert_eq(EntitySprites.candidates(potion),
		["object/health_potion", "default/object"] as Array[String])
	var other := {"kind": "player", "sprite": "default/player"}
	assert_eq(EntitySprites.candidates(other), ["default/player"] as Array[String])


func test_그림이_있는_첫_열쇠를_고른다() -> void:
	var entity := wilmer()
	assert_eq(EntitySprites.resolve(entity, {"npc/merchant_wilmer": ICON}),
		"npc/merchant_wilmer", "1. sprite")
	assert_eq(EntitySprites.resolve(entity, {"monster/template_town_merchant": ICON}),
		"monster/template_town_merchant", "2. sprite_template")
	assert_eq(EntitySprites.resolve(entity, {"default/monster_friendly": ICON}),
		"default/monster_friendly", "3. disposition 기본")
	assert_eq(EntitySprites.resolve(entity, {}), "default/monster", "4. 마지막 기본")
	var potion := {"kind": "object", "sprite": "object/health_potion"}
	assert_eq(EntitySprites.resolve(potion, {"object/health_potion": ICON}),
		"object/health_potion")
	assert_eq(EntitySprites.resolve(potion, {}), "default/object")


func test_서버_기본_열쇠는_한_번만_본다() -> void:
	var rat := {"kind": "monster", "disposition": "hostile", "sprite": "default/monster_hostile"}
	assert_eq(EntitySprites.candidates(rat),
		["default/monster_hostile", "default/monster"] as Array[String])


func test_sprite_가_없는_옛_서버도_기본_그림이다() -> void:
	var monster := {"kind": "monster", "disposition": "neutral"}
	assert_eq(EntitySprites.candidates(monster),
		["default/monster_neutral", "default/monster"] as Array[String])
	assert_eq(EntitySprites.resolve(monster, {}), "default/monster")
	assert_eq(EntitySprites.resolve({"kind": "object"}, {}), "default/object")
	assert_eq(EntitySprites.resolve({"kind": "player"}, {}), "default/player")
	# disposition 도 없으면 몬스터 기본
	assert_eq(EntitySprites.candidates({"kind": "monster"}), ["default/monster"] as Array[String])
	assert_eq(EntitySprites.resolve({}, {}), "")


func test_형식이_틀린_열쇠는_건너뛴다() -> void:
	var entity := {"kind": "object", "sprite": "Object/Health Potion"}
	assert_eq(EntitySprites.candidates(entity), ["default/object"] as Array[String])
	entity["sprite"] = 42
	assert_eq(EntitySprites.candidates(entity), ["default/object"] as Array[String])
	assert_false(EntitySprites.is_valid_key("npc//x"))
	assert_true(EntitySprites.is_valid_key("npc/merchant_wilmer"))


func test_그림은_표에_있을_때만_읽는다() -> void:
	assert_eq(EntitySprites.texture_of("default/monster"), null, "기본 표는 비었다")
	assert_eq(EntitySprites.texture_of("x", {"x": "res://없는/그림.png"}), null)
	var texture := EntitySprites.texture_of("npc/merchant_wilmer", {"npc/merchant_wilmer": ICON})
	assert_true(texture != null)
