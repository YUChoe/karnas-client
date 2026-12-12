extends TestCase

## 전투 피드백 계산(spec.client.combat-ui.design 6장, 8장).
##
## 데미지 숫자는 HP 차이로, 빗나감은 대상을 알 때만, 끝 까닭은 받은 이벤트와 마지막 행동으로 정한다.

var _pick := func(value: Variant) -> String: return Protocol.as_string(Protocol.as_dict(value).get("ko"))


func _state(rat_hp: int, me_hp: int, combat_id: String = "c1", extra_enemy: bool = false) -> Dictionary:
	var enemies: Array = [{"id": "r1", "name": {"ko": "작은 쥐"}, "hp": rat_hp, "is_alive": rat_hp > 0}]
	if extra_enemy:
		enemies.append({"id": "r2", "name": {"ko": "작은 쥐"}, "hp": 6, "is_alive": true})
	return {"combat_id": combat_id, "enemies": enemies,
		"allies": [{"id": "me", "name": {"ko": "하얀서리"}, "hp": me_hp, "is_alive": true}]}


func test_HP_차이로_피해와_회복을_낸다() -> void:
	assert_eq(CombatFeedback.hp_changes(_state(6, 15), _state(2, 12)),
		[{"id": "r1", "amount": -4, "dead": false}, {"id": "me", "amount": -3, "dead": false}] as Array[Dictionary])
	assert_eq(CombatFeedback.hp_changes(_state(2, 9), _state(2, 14)),
		[{"id": "me", "amount": 5, "dead": false}] as Array[Dictionary])
	assert_eq(CombatFeedback.hp_changes(_state(2, 9), _state(0, 9)),
		[{"id": "r1", "amount": -2, "dead": true}] as Array[Dictionary])


func test_바뀌지_않았거나_다른_전투면_없다() -> void:
	assert_eq(CombatFeedback.hp_changes(_state(6, 15), _state(6, 15)), [] as Array[Dictionary])
	assert_eq(CombatFeedback.hp_changes(_state(6, 15), _state(2, 15, "c2")), [] as Array[Dictionary])
	assert_eq(CombatFeedback.hp_changes({}, _state(2, 15)), [] as Array[Dictionary], "첫 상태")


func test_새로_들어온_참가자는_숫자가_없다() -> void:
	assert_eq(CombatFeedback.hp_changes(_state(6, 15), _state(6, 15, "c1", true)), [] as Array[Dictionary])


func test_내_빗나감은_고른_대상_없으면_하나뿐인_적() -> void:
	assert_eq(CombatFeedback.miss_target(_state(6, 15, "c1", true), "하얀서리", true, "r2", _pick), "r2")
	assert_eq(CombatFeedback.miss_target(_state(6, 15), "하얀서리", true, "", _pick), "r1", "전투 밖 첫 공격")
	assert_eq(CombatFeedback.miss_target(_state(6, 15, "c1", true), "하얀서리", true, "", _pick), "", "적이 둘이면 모른다")


func test_남의_빗나감은_반대편이_하나일_때만() -> void:
	assert_eq(CombatFeedback.miss_target(_state(6, 15), "작은 쥐", false, "", _pick), "me")
	assert_eq(CombatFeedback.miss_target(_state(6, 15), "낯선 이", false, "", _pick), "", "공격자를 모른다")


func test_치명타는_같은_피해량에만_붙는다() -> void:
	var feedback := CombatFeedback.new()
	feedback.note_event("combat.critical_hit", {"damage": 4})
	assert_eq(feedback.take_hit(3, false), {"damage": 3, "critical": false})
	assert_eq(feedback.take_hit(4, false), {"damage": 4, "critical": true})
	assert_eq(feedback.take_hit(4, false), {"damage": 4, "critical": false}, "한 번만 쓴다")


func test_쓰러뜨린_공격은_이벤트_피해량을_띄운다() -> void:
	var feedback := CombatFeedback.new()
	feedback.note_event("combat.hit", {"damage": 4})
	assert_eq(feedback.take_hit(2, false), {"damage": 2, "critical": false}, "살아 있으면 HP 차이 그대로")
	assert_eq(feedback.take_hit(2, true), {"damage": 4, "critical": false}, "남은 2 에 4 를 맞았다")


func test_끝_까닭() -> void:
	var feedback := CombatFeedback.new()
	feedback.begin({"combat_id": "c1"})
	assert_eq(feedback.outcome("attack"), CombatFeedback.ENDED)
	assert_eq(feedback.outcome("flee"), CombatFeedback.FLED)
	feedback.note_event("combat.victory", {})
	assert_eq(feedback.outcome("flee"), CombatFeedback.VICTORY, "도주에 실패한 뒤 이겼다")
	feedback.note_event("combat.defeat", {})
	assert_eq(feedback.outcome("attack"), CombatFeedback.DEFEAT)
	feedback.begin({"combat_id": "c2"})
	assert_eq(feedback.outcome("attack"), CombatFeedback.ENDED, "새 전투는 이벤트를 비운다")


func test_대상_id_가_있으면_이벤트로_바로_띄운다() -> void:
	assert_eq(CombatFeedback.event_pop("combat.hit", {"damage": 3, "actor_id": "me", "target_id": "r1"}),
		{"id": "r1", "kind": "damage", "damage": 3})
	assert_eq(CombatFeedback.event_pop("combat.critical_hit", {"damage": 6, "target_id": "r1"}),
		{"id": "r1", "kind": "critical", "damage": 6})
	assert_eq(CombatFeedback.event_pop("combat.miss", {"actor_id": "r1", "target_id": "me"}),
		{"id": "me", "kind": "miss"})
	assert_eq(CombatFeedback.event_pop("combat.miss.self", {"actor_id": "me", "target_id": "r2"}),
		{"id": "r2", "kind": "miss"}, "적이 둘이어도 대상을 안다")
	assert_eq(CombatFeedback.event_pop("combat.attack_swing", {"target_id": "r1"}), {}, "띄울 이벤트가 아니다")
	assert_eq(CombatFeedback.event_pop("combat.hit", {"damage": 3}), {}, "옛 서버는 HP 차이로 대신한다")


func test_이벤트로_띄운_피해는_HP_차이에서_뺀다() -> void:
	var feedback := CombatFeedback.new()
	feedback.note_event("combat.hit", {"damage": 4, "target_id": "r1"})
	assert_true(feedback.covered("r1"))
	assert_false(feedback.covered("me"))
	assert_eq(feedback.take_hit(4, false), {"damage": 4, "critical": false}, "id 있는 명중은 HP 차이 짝으로 쓰지 않는다")
	feedback.clear_hits()
	assert_false(feedback.covered("r1"))
