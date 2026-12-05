extends TestCase

## 상인·아이템 표시 규칙 검증. 퀄리티 이름, 아이템 정보 줄, 무게 초과, 새 알림 문장.

var _translator: TranslatorService = null


func before_each() -> void:
	_translator = TranslatorService.new()
	_translator.load_translations()


func _sword(overrides: Dictionary = {}) -> Dictionary:
	var item: Dictionary = {
		"id": "s1",
		"name": {"en": "Guard's Sword", "ko": "경비병의 검"},
		"template_id": "guard_sword",
		"weight": 1.5,
		"stack_count": 1,
		"quality": 3,
		"dice": "1d6",
		"defense": null,
	}
	for key: Variant in overrides:
		item[key] = overrides[key]
	return item


func test_퀄리티가_없으면_보통으로_본다() -> void:
	assert_eq(ItemQuality.of({}), ItemQuality.STANDARD)
	assert_eq(ItemQuality.of({"quality": 9}), 5)
	# JSON 숫자는 float 으로 온다
	assert_eq(ItemQuality.of({"quality": 4.0}), 4)


func test_보통은_이름에_등급을_붙이지_않는다() -> void:
	assert_eq(ItemQuality.display_name(_sword(), _translator), "Guard's Sword")


func test_우수는_이름_앞에_등급을_붙인다() -> void:
	assert_eq(ItemQuality.display_name(_sword({"quality": 4}), _translator),
		"Fine Guard's Sword")
	_translator.set_locale("ko")
	assert_eq(ItemQuality.display_name(_sword({"quality": 4}), _translator),
		"우수한 경비병의 검")


func test_무기_정보는_등급과_주사위() -> void:
	_translator.set_locale("ko")
	assert_eq(ItemQuality.detail_text(_sword({"quality": 4, "dice": "1d6+1"}), _translator),
		"우수 · 피해 1d6+1")


func test_방어구_정보는_등급과_방어() -> void:
	var armour := _sword({"dice": null, "defense": 3.0, "quality": 2})
	assert_eq(ItemQuality.detail_text(armour, _translator), "Worn · defence 3")


func test_보통_물약은_정보_줄이_없다() -> void:
	assert_eq(ItemQuality.detail_text(_sword({"dice": null}), _translator), "")


func test_장신구_정보는_1차_능력치_보너스() -> void:
	var ring := _sword({"dice": null, "stat_bonuses": {"constitution": 1.0}})
	assert_eq(ItemQuality.detail_text(ring, _translator), "Constitution +1")
	_translator.set_locale("ko")
	assert_eq(ItemQuality.detail_text(ring, _translator), "체력 +1")
	# 여럿이면 상태 화면 순서, 모르는 키와 0 은 뺀다
	var many := _sword({"dice": null, "stat_bonuses": {"wisdom": 1, "strength": 2, "luck": 3, "charisma": 0}})
	assert_eq(ItemQuality.detail_text(many, _translator), "힘 +2 · 지혜 +1")


func test_방어구에_보너스가_있으면_뒤에_붙인다() -> void:
	var armour := _sword({"dice": null, "defense": 3, "quality": 2, "stat_bonuses": {"dexterity": 1}})
	assert_eq(ItemQuality.detail_text(armour, _translator), "Worn · defence 3 · Dexterity +1")


func test_퀄리티가_다르면_따로_묶는다() -> void:
	var groups := Items.group([
		_sword({"id": "a"}), _sword({"id": "b", "quality": 4}), _sword({"id": "c"}),
	])
	assert_eq(groups.size(), 2)
	assert_eq(Protocol.as_int(groups[0].get("count")), 2)


func test_퀄리티_공개_문장은_등급_이름을_쓴다() -> void:
	_translator.set_locale("ko")
	var text := _translator.render({"key": "shop.quality_revealed", "params": {
		"item": {"en": "Guard's Sword", "ko": "경비병의 검"}, "quality": 4.0}})
	assert_eq(text, "자세히 보니 우수 등급의 경비병의 검입니다.")


func test_힘_부족_거절_문장() -> void:
	var text := _translator.render({"key": "obj.equip.str_required",
		"params": {"required": 5.0, "current": 1.0}})
	assert_eq(text, "You are not strong enough to equip that (STR 5 needed, you have 1).")


func test_힘_부족_코드는_안내를_띄운다() -> void:
	assert_eq(RejectionPolicy.effect_for(Protocol.STR_REQUIRED),
		RejectionPolicy.Effect.SHOW_NOTICE)
	assert_eq(RejectionPolicy.notice_key(Protocol.STR_REQUIRED), "ui.rejection.STR_REQUIRED")


func test_무게_초과_배율() -> void:
	assert_false(CarryLoad.is_over({}))
	assert_false(CarryLoad.is_over({"overweight": 1.0}))
	assert_true(CarryLoad.is_over({"overweight": 1.5}))
	assert_eq(CarryLoad.multiplier({"overweight": 2.0}), 2.0)


func test_무게_초과_풀림은_풀림_문장으로_바꾼다() -> void:
	var params := {"carry_weight": 9.0, "max_weight": 10.0, "multiplier": 1.0}
	var cleared := CarryLoad.event_message({"key": "player.overweight", "params": params})
	assert_eq(Protocol.as_string(cleared.get("key")), CarryLoad.CLEARED_KEY)

	params["multiplier"] = 1.5
	var entered := CarryLoad.event_message({"key": "player.overweight", "params": params})
	assert_eq(Protocol.as_string(entered.get("key")), CarryLoad.EVENT_KEY)
	_translator.set_locale("ko")
	assert_eq(_translator.render(entered),
		"짐이 너무 무겁습니다 (9.0 / 10.0). 기력 소모가 ×1.5 로 늘고 회복이 느려집니다.")
