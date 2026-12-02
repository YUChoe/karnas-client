extends TestCase

## EoL 흡수 버튼, 휴식 토글, 귀속 아이템, 스탯 param 번역 검증.


func _player(overrides: Dictionary = {}) -> Dictionary:
	var player: Dictionary = {
		"stats": {"strength": 4, "dexterity": 1},
		"base_stats": {"strength": 3, "dexterity": 1},
		"eol": {
			"held": 2, "unlocked": true, "cap": 20,
			"costs": {"strength": 1, "dexterity": 3},
		},
	}
	for key: Variant in overrides:
		player[key] = overrides[key]
	return player


const SANCTUARY := {"tags": ["sanctuary"]}
const SQUARE := {"tags": []}


func test_기본값과_보너스를_나눈다() -> void:
	var player := _player()
	assert_eq(EolRules.base_value(player, "strength"), 3)
	assert_eq(EolRules.bonus(player, "strength"), 1)
	assert_eq(EolRules.bonus(player, "dexterity"), 0)


func test_성소에서_보유가_충분하면_누를_수_있다() -> void:
	assert_eq(EolRules.block_reason(_player(), SANCTUARY, "strength"), EolRules.OK)


func test_비활성_이유_네_가지() -> void:
	var locked := _player({"eol": {"held": 9, "unlocked": false, "costs": {"strength": 1}}})
	assert_eq(EolRules.block_reason(locked, SANCTUARY, "strength"), EolRules.LOCKED)
	assert_eq(EolRules.block_reason(_player(), SQUARE, "strength"), EolRules.NEED_SANCTUARY)
	assert_eq(EolRules.block_reason(_player(), SANCTUARY, "dexterity"), EolRules.NOT_ENOUGH)
	var maxed := _player({"eol": {"held": 9, "unlocked": true, "costs": {"strength": null}}})
	assert_eq(EolRules.block_reason(maxed, SANCTUARY, "strength"), EolRules.MAXED)
	assert_eq(EolRules.cost(maxed, "strength"), -1)


func test_옛_서버_응답이면_흡수를_두지_않는다() -> void:
	var old := {"stats": {"strength": 4}}
	assert_false(EolRules.has_eol(old))
	assert_eq(EolRules.base_value(old, "strength"), 4)
	assert_eq(EolRules.bonus(old, "strength"), 0)
	assert_false(EolRules.in_sanctuary({}))


func test_휴식_토글() -> void:
	assert_eq(RestRules.verb_for({"resting": false}), "rest")
	assert_eq(RestRules.label_key({}), "ui.rest.rest")
	assert_eq(RestRules.verb_for({"resting": true}), "stand")
	assert_eq(RestRules.label_key({"resting": true}), "ui.rest.stand")
	assert_true(RestRules.disabled({"in_dialogue": true}))
	assert_false(RestRules.disabled({"in_dialogue": false}))


func test_귀속_아이템은_버리거나_줄_수_없다() -> void:
	var item := {"id": "e1", "kind": "object", "is_bound": true, "stack_count": 3}
	var verbs := ActionRules.for_inventory_item(item, {"has_other_players": true})
	assert_false(verbs.has("drop"))
	assert_false(verbs.has("give"))
	assert_false(ActionRules.can_part_with(item))
	assert_true(ActionRules.can_part_with({"id": "o1"}))


func test_스탯_param_을_이름으로_바꾼다() -> void:
	var translator := TranslatorService.new()
	translator.load_translations()
	translator.set_locale("ko")
	var text := translator.render({"key": "eol.absorb.success", "params": {
		"stat": "constitution", "from": 1, "to": 2, "spent": 1, "held": 9,
	}})
	assert_contains(text, translator.t("ui.stat.constitution"))
	assert_false(text.contains("constitution"), text)
