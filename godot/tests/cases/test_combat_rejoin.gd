extends TestCase

## 전투 복귀(리허설 deploy-1215 3.9 의 3). 옛 서버는 복귀 때 `combat_state` 없이
## `combat.rejoined` 알림만 보낸다. 상태가 없을 때만 `request_combat_state` 로 받는다.


func _rejoined() -> Dictionary:
	return {"type": "event", "category": "combat", "message": {"key": "combat.rejoined"}}


func test_상태가_없으면_요청한다() -> void:
	assert_true(CombatEntry.wants_state(_rejoined(), {}))


func test_끝난_전투만_남아_있으면_요청한다() -> void:
	assert_true(CombatEntry.wants_state(_rejoined(), {"combat_id": "c0", "is_over": true}))


func test_상태를_먼저_받았으면_요청하지_않는다() -> void:
	assert_false(CombatEntry.wants_state(_rejoined(), {"combat_id": "c1", "is_over": false}))


func test_다른_알림은_무시한다() -> void:
	var entry := {"type": "event", "category": "combat", "message": {"key": "combat.flee_success"}}
	assert_false(CombatEntry.wants_state(entry, {}))
	assert_false(CombatEntry.wants_state({"type": "event", "message": "text"}, {}))
