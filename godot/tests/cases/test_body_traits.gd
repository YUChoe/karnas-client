extends TestCase

## 기준 체형 표시(item 179 K1, 서버 PR #158 `trait_body`·`trait_pending`·`trait_bonuses`·`skills[].kind`).

const STATUS_SCENE := preload("res://scenes/status/status.tscn")

var _translator: TranslatorService = null
var _state: GameStateStore = null
var _status: StatusScreen = null


func before_each() -> void:
	for node: Node in [_status, _state, _translator]:
		if node != null:
			node.free()
	_translator = TranslatorService.new()
	_translator.load_translations()
	_translator.set_locale("ko")
	_state = GameStateStore.new()
	_status = STATUS_SCENE.instantiate()
	_notify_ready(_status)
	_status.bind(_state, _translator)


func _notify_ready(node: Node) -> void:
	for child: Node in node.get_children():
		_notify_ready(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)


## 성벽(확정), 기본 힘 1, 장비 +2 → 효과 힘 4
func _rampart(overrides: Dictionary = {}) -> Dictionary:
	var player := {
		"hp": 20, "max_hp": 20,
		"stats": {"strength": 4, "dexterity": 1},
		"base_stats": {"strength": 1, "dexterity": 1},
		"equipment_bonuses": {"strength": 2},
		"look": {"body": "body_2"},
		"trait_body": "body_1", "trait_pending": false, "trait_bonuses": {"strength": 1},
		"eol": {"held": 9, "unlocked": true, "cap": 20, "costs": {"strength": 1, "dexterity": 1}},
		"skills": [
			{"id": "conversation", "name": {"en": "Conversation", "ko": "대화"}, "tier": 1, "practice": 20,
				"next": 60, "eol_cost": null, "wielded": false, "kind": "general"},
			{"id": "endurance", "name": {"en": "Endurance", "ko": "지구력"}, "tier": 1, "practice": 20,
				"next": 60, "eol_cost": 4, "wielded": false, "kind": "general"},
			{"id": "weapon:bare", "name": {"en": "Bare Hands", "ko": "맨손"}, "tier": 0, "practice": 0,
				"next": 20, "eol_cost": 2, "wielded": true, "kind": "weapon"},
		],
	}
	for key: Variant in overrides:
		player[key] = overrides[key]
	return player


func test_옛_서버는_체형_필드가_없다() -> void:
	var old := {"stats": {"strength": 3}, "base_stats": {"strength": 1}, "look": {"body": "body_1"}}
	assert_false(BodyTraits.has_traits(old))
	assert_eq(BodyTraits.bonus(old, "strength"), 0)
	assert_true(BodyTraits.bonus_message(old, "strength").is_empty())
	assert_eq(EolRules.bonus(old, "strength"), 2, "옛 서버는 효과 − 기본을 모두 장비로 본다")


func test_장비_보너스에서_체형_보정을_뺀다() -> void:
	var player := _rampart()
	assert_eq(BodyTraits.bonus(player, "strength"), 1)
	assert_eq(EolRules.bonus(player, "strength"), 2)
	assert_eq(EolRules.bonus(player, "dexterity"), 0)


func test_확정_뒤에는_trait_body_의_이름() -> void:
	var player := _rampart()
	assert_false(BodyTraits.is_pending(player))
	assert_eq(BodyTraits.body_of(player), "body_1", "지금 체형(등불)이 아니라 확정 체형")
	assert_eq(_translator.render(BodyTraits.footnote(player)),
		"타고난 몸: 성벽(지구력 · 힘 +1). 체형을 바꿔도 바뀌지 않습니다.")
	assert_eq(_translator.render(BodyTraits.bonus_message(player, "strength")), "+1(성벽)")
	_translator.set_locale("en")
	assert_eq(_translator.render(BodyTraits.footnote(player)),
		"Born build: Rampart (Endurance · Strength +1). Changing your build does not change this.")
	assert_eq(_translator.render(BodyTraits.bonus_message(player, "strength")), "+1 (Rampart)")


func test_잠정_중에는_지금_저장_체형() -> void:
	var player := _rampart({"trait_body": null, "trait_pending": true, "look": {"body": "body_1"}})
	assert_true(BodyTraits.is_pending(player))
	assert_eq(BodyTraits.body_of(player), "body_1")
	assert_eq(_translator.render(BodyTraits.footnote(player)),
		"튜토리얼을 마칠 때의 체형이 스킬과 힘 보정을 정합니다. 그 뒤에는 체형을 바꿔도 그대로입니다.")
	assert_eq(_translator.render(BodyTraits.bonus_message(player, "strength")), "+1(성벽)")


func test_체형_단추_아래_줄() -> void:
	assert_eq(_translator.render(BodyTraits.caption("body_1")), "성벽 — 지구력 · 힘 +1")
	assert_eq(_translator.render(BodyTraits.caption("body_2")), "등불 — 대화 · 직감")
	_translator.set_locale("en")
	assert_eq(_translator.render(BodyTraits.caption("body_1")), "Rampart — Endurance · Strength +1")
	assert_eq(_translator.render(BodyTraits.caption("body_2")), "Lantern — Conversation · Intuition")


func test_일반_스킬과_무기_숙련을_가른다() -> void:
	var player := _rampart()
	var general := WeaponSkills.general_entries(player)
	assert_eq(general.size(), 2)
	assert_eq(general[0].get("id"), "conversation")
	assert_eq(WeaponSkills.entries(player).size(), 1)
	assert_eq(WeaponSkills.general_entries({"skills": [{"id": "weapon:bare", "tier": 0}]}).size(), 0,
		"kind 가 없는 옛 서버 항목은 일반 스킬이 아니다")


func test_일반_스킬_승급_알림은_목록의_이름() -> void:
	_state.apply_player_state({"player": _rampart()})
	_state.apply_event({"type": "event", "category": "system",
		"message": {"key": "skill.tier_up", "params": {"skill": "endurance", "tier": 2}}})
	var entry: Dictionary = _state.event_log.back()
	assert_eq(_translator.render(Protocol.as_dict(entry.get("message"))), "지구력 숙련이 숙련으로 올랐습니다.")


func test_상태_화면_힘_옆에_체형_보정() -> void:
	_state.apply_player_state({"player": _rampart()})
	var rows := _status.get_node("%StatRows") as GridContainer
	# 행마다 이름, 기본값, 보정, 흡수 버튼 네 칸
	var strength_bonus := rows.get_child(2) as Label
	assert_eq((rows.get_child(1) as Label).text, "1")
	assert_eq(strength_bonus.text, "+1(성벽)  (+2)")
	var dexterity_bonus := rows.get_child(6) as Label
	assert_eq(dexterity_bonus.text, "")


func test_상태_화면_일반_스킬_절() -> void:
	_state.apply_player_state({"player": _rampart()})
	var title := _status.get_node("%GeneralSkillsTitle") as Label
	var rows := _status.get_node("%GeneralSkillRows") as GridContainer
	assert_true(title.visible)
	assert_eq(title.text, "스킬")
	assert_eq(rows.get_child_count(), 8, "두 줄 × 네 칸")
	assert_eq((rows.get_child(0) as Label).text, "대화")
	assert_eq((rows.get_child(1) as Label).text, "기초")
	assert_false(rows.get_child(3) is Button, "대화는 EoL 로 올리지 않는다")
	assert_eq((rows.get_child(4) as Label).text, "지구력")
	assert_true(rows.get_child(7) is Button, "지구력은 eol_cost 가 있으면 흡수 버튼")
	var weapons := _status.get_node("%SkillRows") as GridContainer
	assert_eq(weapons.get_child_count(), 4, "무기 숙련 절에는 맨손만")


func test_옛_서버는_일반_스킬_절을_숨긴다() -> void:
	_state.apply_player_state({"player": {"hp": 20, "max_hp": 20,
		"skills": [{"id": "weapon:bare", "tier": 0, "practice": 0, "next": 20, "eol_cost": 2, "wielded": true}]}})
	assert_false((_status.get_node("%GeneralSkillsTitle") as Label).visible)
	assert_false((_status.get_node("%GeneralSkillRows") as GridContainer).visible)
	assert_eq((_status.get_node("%SkillRows") as GridContainer).get_child_count(), 4)
