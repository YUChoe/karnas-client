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


## item 169: 재접속 복귀는 로그인 화면에서 탐험 화면으로 넘어간 바로 그 프레임에 전투 상태가 온다.
## 마지막으로 그린 프레임은 아직 로그인 화면이라 그대로 뜨면 배경이 흐린 로그인 화면이 된다.
func test_방_화면이_막_보이게_되었으면_한_프레임_그린_뒤_뜬다() -> void:
	assert_true(CombatEntry.must_draw_first("", "r1", true))


func test_방_화면을_이미_그렸으면_바로_뜬다() -> void:
	assert_false(CombatEntry.must_draw_first("r1", "r1", true))


## item 271: 방을 옮기자마자 걸린 싸움. 마지막 프레임은 앞 방이라 그대로 뜨면 배경이 앞 방이 된다.
func test_방이_막_바뀌었으면_새_방을_그린_뒤_뜬다() -> void:
	assert_true(CombatEntry.must_draw_first("r0", "r1", true))


func test_방_화면이_보이지_않으면_기다리지_않는다() -> void:
	assert_false(CombatEntry.must_draw_first("", "r1", false))
	assert_false(CombatEntry.must_draw_first("r1", "r1", false))


func test_진행_중인_전투만_연다() -> void:
	assert_true(CombatEntry.in_combat({"combat_id": "c1", "is_over": false}))
	assert_false(CombatEntry.in_combat({"combat_id": "c1", "is_over": true}))
	assert_false(CombatEntry.in_combat({}))
