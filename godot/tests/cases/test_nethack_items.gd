extends TestCase

## 넷핵 방식 1단계 클라이언트 8 규칙 검증(spec.server.nethack-items tasks 1.11~1.13): 서버 조립
## 이름, 묶음 열쇠, 강화값 정보 줄, 짐 단계, 공격 굴림 내역, 무기 숙련, 조사 표기.

var _translator: TranslatorService = null


func before_each() -> void:
	_translator = TranslatorService.new()
	_translator.load_translations()
	_translator.set_locale("ko")


func _club(overrides: Dictionary = {}) -> Dictionary:
	var item: Dictionary = {
		"id": "c1",
		"kind": "object",
		"name": {"en": "Club", "ko": "곤봉"},
		"display_name": {"en": "Club", "ko": "곤봉"},
		"template_id": "club",
		"category": "weapon",
		"class": "weapon",
		"weight": 1.0,
		"stack_count": 1,
		"quality": 3,
		"dice": "1d4",
		"defense": null,
		"group_key": "aaaaaaaaaaaa",
		"pname": null,
		"ench": 0,
		"charges": null,
	}
	for key: Variant in overrides:
		item[key] = overrides[key]
	return item


# 1.11 이름과 묶음

func test_서버_조립_이름을_그대로_쓰고_등급을_다시_붙이지_않는다() -> void:
	var item := _club({"quality": 4, "name": {"en": "+1 Club", "ko": "+1 곤봉"},
		"display_name": {"en": "+1 Fine Club", "ko": "+1 우수한 곤봉"}, "ench": 1})
	assert_eq(ItemQuality.display_name(item, _translator), "+1 우수한 곤봉")


func test_조립_이름이_없으면_옛_규칙으로_등급을_붙인다() -> void:
	var item := _club({"quality": 4})
	item.erase("display_name")
	assert_eq(ItemQuality.display_name(item, _translator), "우수한 곤봉")


func test_플레이어의_표시_이름_문자열은_조립_이름이_아니다() -> void:
	var player := {"kind": "player", "name": {"en": "Ann", "ko": "앤"}, "display_name": "Ann"}
	assert_false(ItemQuality.has_assembled(player))
	assert_eq(ItemQuality.display_name(player, _translator), "앤")


func test_강화값만_다른_개체는_따로_묶는다() -> void:
	var groups := Items.group([
		_club({"id": "a"}),
		_club({"id": "b"}),
		_club({"id": "c", "ench": 1, "group_key": "bbbbbbbbbbbb"}),
	])
	assert_eq(groups.size(), 2)
	assert_eq(Protocol.as_int(groups[0].get("count")), 2)
	assert_eq(Protocol.as_int(groups[1].get("count")), 1)


func test_묶음_열쇠가_null_이면_묶지_않는다() -> void:
	var groups := Items.group([_club({"id": "a", "group_key": null}), _club({"id": "b", "group_key": null})])
	assert_eq(groups.size(), 2)


func test_묶음_열쇠가_없는_옛_서버는_템플릿과_등급으로_묶는다() -> void:
	var a := _club({"id": "a"})
	var b := _club({"id": "b", "group_key": "different"})
	a.erase("group_key")
	b.erase("group_key")
	assert_eq(Items.group([a, b]).size(), 1)


func test_정보_줄에_강화값을_붙인다() -> void:
	assert_eq(ItemQuality.detail_text(_club({"ench": 1}), _translator), "보통 · 피해 1d4 · 강화 +1")
	assert_eq(ItemQuality.detail_text(_club({"ench": -1}), _translator), "보통 · 피해 1d4 · 강화 -1")


func test_강화값을_모르면_강화_모름() -> void:
	assert_eq(ItemQuality.detail_text(_club({"ench": null}), _translator), "보통 · 피해 1d4 · 강화 모름")


func test_무기_방어구가_아니면_강화값을_보이지_않는다() -> void:
	var potion := {"name": {"ko": "체력 물약"}, "quality": 3, "dice": null, "defense": null, "ench": 0}
	assert_eq(ItemQuality.detail_text(potion, _translator), "")


func test_강화값이_없는_옛_서버는_강화_줄이_없다() -> void:
	var item := _club()
	item.erase("ench")
	assert_eq(ItemQuality.detail_text(item, _translator), "보통 · 피해 1d4")


func test_조립_이름의_수량은_다시_세지_않는다() -> void:
	var silver := _club({"display_name": {"en": "50 Silver", "ko": "실버 50개"}, "stack_count": 50,
		"dice": null, "weight": 0.01})
	assert_eq(ItemCell.tooltip(silver, 50, 0.5, _translator), "실버 50개  (0.5)")
	assert_eq(TargetDetails.name_text(silver, _translator), "실버 50개")


func test_등급_공개에_강화값이_있으면_강화_문장() -> void:
	var message := ItemQuality.revealed_message({"key": "shop.quality_revealed",
		"params": {"item": {"en": "Club", "ko": "곤봉"}, "quality": 4, "ench": 1}})
	assert_eq(_translator.render(message), "자세히 보니 우수 등급, 강화 +1의 곤봉입니다.")
	var plain := ItemQuality.revealed_message({"key": "shop.quality_revealed",
		"params": {"item": {"en": "Club", "ko": "곤봉"}, "quality": 4, "ench": 0}})
	assert_eq(Protocol.as_string(plain.get("key")), "shop.quality_revealed")


# 1.12 짐 단계, 굴림 내역, 숙련, 새 키

func test_짐_단계_키() -> void:
	assert_eq(CarryLoad.stage_key({"carry_stage": "heavy"}), "ui.carry_stage.heavy")
	assert_eq(CarryLoad.stage_key({}), "")
	assert_eq(CarryLoad.stage_key({"carry_stage": "flying"}), "")
	for stage: String in CarryLoad.STAGES:
		assert_true(_translator.has_key(CarryLoad.STAGE_KEY % stage), stage)
		assert_true(_translator.has_key(CarryLoad.STAGE_KEY % stage + ".hint"), stage)


func test_단계가_실린_초과_알림은_단계_이름을_보인다() -> void:
	var message := CarryLoad.event_message({"key": "player.overweight", "params": {
		"carry_weight": 12.0, "max_weight": 10.0, "multiplier": 2.0, "stage": "labored"}})
	assert_eq(_translator.render(message),
		"짐이 너무 무겁습니다(버거움, 12.0 / 10.0). 기력 소모가 ×2.0 로 늘고 회복이 느려집니다.")


func test_굴림_내역은_0_이_아닌_항목만_보인다() -> void:
	var message := {"key": "combat.roll_info_dice", "params": {"roll": 15, "natural": 11, "bonus": 4,
		"ac": 12, "dice": "1d4+1", "parts": {"base": 2, "ability": 1, "skill": 0, "weapon": 0,
		"ench": 1, "situation": 0}}}
	assert_eq(RollParts.text(message, _translator), "   보너스 내역: 기본 +2 · 힘 +1 · 강화 +1")


func test_굴림_내역이_없으면_빈_줄() -> void:
	assert_eq(RollParts.text({"key": "combat.roll_info", "params": {"roll": 3}}, _translator), "")
	assert_eq(RollParts.text({"key": "combat.hit", "params": {"parts": {"base": 2}}}, _translator), "")


func test_숙련_이름은_소지품의_진짜_이름() -> void:
	var items := [_club({"ench": 1, "name": {"en": "+1 Club", "ko": "+1 곤봉"}}), _club()]
	assert_eq(_translator.text_of(WeaponSkills.name_value("weapon:club", items)), "곤봉")
	assert_eq(_translator.text_of(WeaponSkills.name_value("weapon:bare", items)), "맨손")
	assert_eq(_translator.text_of(WeaponSkills.name_value("weapon:spear", items)), "spear")


func test_숙련_승급_알림() -> void:
	var state := GameStateStore.new()
	state.inventory = {"items": [_club()]}
	state.apply_event({"type": "event", "category": "combat",
		"message": {"key": "skill.tier_up", "params": {"skill": "weapon:club", "tier": 1}}})
	var entry: Dictionary = state.event_log.back()
	assert_eq(_translator.render(Protocol.as_dict(entry.get("message"))), "곤봉 숙련이 기초로 올랐습니다.")
	state.free()


func test_숙련_흡수_알림은_단계_이름() -> void:
	var text := _translator.render({"key": "skill.absorb.success", "params": {
		"skill": "weapon:bare", "from": 1, "to": 2, "spent": 4, "held": 3}})
	assert_eq(text, "맨손 숙련이 기초에서 숙련으로 올랐다. 정수 4개를 받아들였다(남은 정수 3).")


func test_숙련_목록() -> void:
	assert_false(WeaponSkills.has_skills({}))
	var player := {"skills": [{"id": "weapon:club", "tier": 1, "practice": 25, "next": 60}, {"id": "x"}]}
	assert_true(WeaponSkills.has_skills(player))
	assert_eq(WeaponSkills.entries(player).size(), 1)
	assert_eq(WeaponSkills.tier_key(9), "ui.skill.tier.3")


func test_숙련_이름은_서버가_보낸_name_을_먼저_쓴다() -> void:
	var skills := [{"id": "weapon:guard_spear", "name": {"en": "Guard's Spear", "ko": "경비병의 창"}}]
	assert_eq(_translator.text_of(WeaponSkills.name_value("weapon:guard_spear", [], skills)), "경비병의 창")
	var message := WeaponSkills.named_message({"key": "skill.absorb.not_enough",
		"params": {"skill": "weapon:guard_spear", "required": 4, "held": 1}}, [], skills)
	assert_eq(_translator.render(message), "정수가 모자란다. 경비병의 창 숙련을 올리려면 4개가 필요하다(가진 정수 1).")
	_translator.set_locale("en")
	assert_eq(_translator.render(message), "Not enough essence. Raising your Guard's Spear skill needs 4 (you have 1).")


func test_숙련_흡수_버튼_판정() -> void:
	var player := {"eol": {"held": 3, "unlocked": true}, "base_stats": {}}
	var sanctuary := {"tags": ["sanctuary"]}
	assert_eq(WeaponSkills.eol_cost({"eol_cost": 2}), 2)
	assert_eq(WeaponSkills.eol_cost({"eol_cost": null}), -1)
	assert_eq(EolRules.skill_block_reason(player, sanctuary, 2), EolRules.OK)
	assert_eq(EolRules.skill_block_reason(player, sanctuary, 4), EolRules.NOT_ENOUGH)
	assert_eq(EolRules.skill_block_reason(player, sanctuary, -1), EolRules.MAXED)
	assert_eq(EolRules.skill_block_reason(player, {}, 2), EolRules.NEED_SANCTUARY)


func test_도주_불가_거절_문장() -> void:
	assert_eq(_translator.t("combat.flee_overloaded"), "짐이 너무 무거워 도주할 수 없습니다.")
	_translator.set_locale("en")
	assert_eq(_translator.t("combat.flee_overloaded"), "You are carrying far too much to flee.")


# 1.13 조사 표기

func test_조사는_끝소리에_맞춘다() -> void:
	assert_eq(Josa.pick("곤봉", "을"), "을")
	assert_eq(Josa.pick("도끼", "을"), "를")
	assert_eq(Josa.pick("활", "으로"), "로")
	assert_eq(Josa.pick("검", "로"), "으로")
	assert_eq(Josa.pick("쥐", "과"), "와")
	assert_eq(Josa.pick("10", "으로"), "으로")
	assert_eq(Josa.pick("2", "이"), "가")
	assert_eq(Josa.pick("Sword", "을"), "를")
	assert_eq(Josa.pick("Steel", "으로"), "로")
	assert_eq(Josa.pick("경비병의 검 (손에 듦)", "을"), "을")
	assert_eq(Josa.pick("곤봉 「번개」", "이"), "이")
	assert_eq(Josa.pick("「번개」", "이"), "가")


func test_번역기_조사_표기() -> void:
	var text := _translator.t("combat.attack_swing", {
		"actor": "고블린", "weapon": "곤봉", "target": "쥐"})
	assert_eq(text, "고블린이 곤봉으로 쥐를 공격합니다!")
	_translator.set_locale("en")
	assert_eq(_translator.t("combat.attack_swing", {"actor": "Goblin", "weapon": "Club", "target": "Rat"}),
		"Goblin attacks Rat with Club!")
