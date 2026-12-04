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


func test_그림이_없을_때의_기본_도형() -> void:
	var rat := {"kind": "monster", "disposition": "neutral", "faction_id": "animals",
		"sprite": "monster/template_small_rat"}
	assert_eq(EntitySprites.shape_of(rat), EntitySprites.SHAPE_SMALL_BEAST, "쥐")
	var goblin := {"kind": "monster", "disposition": "hostile", "faction_id": "goblins",
		"sprite": "monster/template_forest_goblin"}
	assert_eq(EntitySprites.shape_of(goblin), EntitySprites.SHAPE_GOBLIN, "고블린")
	var wolf := {"kind": "monster", "faction_id": "animals", "sprite": "monster/template_wolf"}
	assert_eq(EntitySprites.shape_of(wolf), EntitySprites.SHAPE_BEAST, "표에 없는 동물 소속")
	assert_eq(EntitySprites.shape_of(wilmer()), EntitySprites.SHAPE_PERSON, "사람 NPC")
	assert_eq(EntitySprites.shape_of(wilmer(),
		{"monster/template_town_merchant": EntitySprites.SHAPE_SMALL_PERSON}),
		EntitySprites.SHAPE_SMALL_PERSON, "이름 있는 NPC 는 sprite_template 로 본다")
	assert_eq(EntitySprites.shape_of({"kind": "player", "faction_id": "animals"}),
		EntitySprites.SHAPE_PERSON, "플레이어")


func test_기본_도형의_크기() -> void:
	var person := RoomPainter.actor_size(EntitySprites.SHAPE_PERSON)
	assert_eq(person, Vector2(RoomPainter.BODY_SIZE.x, RoomPainter.ACTOR_HEIGHT))
	assert_eq(RoomPainter.actor_size(null), person, "모르는 값은 사람 크기")
	assert_true(RoomPainter.actor_size(EntitySprites.SHAPE_SMALL_BEAST).y < person.y * 0.5)
	assert_true(RoomPainter.actor_size(EntitySprites.SHAPE_SMALL_PERSON).y < person.y)


func test_적대_사람형_몬스터는_무기_표식을_단다() -> void:
	var mercenary := {"kind": "monster", "disposition": "hostile", "faction_id": "ash_knights",
		"sprite": "monster/template_mercenary"}
	assert_true(EntitySprites.is_armed(mercenary), "적대 용병")
	mercenary["disposition"] = "friendly"
	assert_false(EntitySprites.is_armed(mercenary), "우호 용병")
	var goblin := {"kind": "monster", "disposition": "hostile",
		"sprite": "monster/template_forest_goblin"}
	assert_true(EntitySprites.is_armed(goblin), "고유 색 고블린도 적대면 표식")
	var rat := {"kind": "monster", "disposition": "hostile", "sprite": "monster/template_small_rat"}
	assert_false(EntitySprites.is_armed(rat), "짐승은 표식 없음")
	assert_false(EntitySprites.is_armed({"kind": "player", "disposition": "hostile"}), "플레이어")


func test_고블린은_고유_색이_묶음_색보다_먼저다() -> void:
	assert_true(RoomPainter.SHAPE_COLOURS.has(EntitySprites.SHAPE_GOBLIN))
	assert_eq(RoomPainter.actor_size(EntitySprites.SHAPE_GOBLIN),
		RoomPainter.actor_size(EntitySprites.SHAPE_SMALL_PERSON), "작은 사람형 크기")
