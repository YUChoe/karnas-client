extends TestCase

## 전투 기록이 받는 서버 이벤트 검증.
##
## 서버는 `{"type": "event", "category": "combat", "message": {...}}` 를 보낸다.
## 전투 화면이 떠 있거나 진행 중인 전투의 화면이 곧 열릴 때의 combat 이벤트만 전투 기록에 들어가야 한다.


func _event(category: String, key: String) -> Dictionary:
	return {
		"type": "event",
		"category": category,
		"message": {"key": key, "params": {"damage": 12}},
	}


func test_전투_화면이_떠_있으면_공격과_피해를_받는다() -> void:
	assert_true(CombatScreen.accepts_event(_event("combat", "combat.attack_swing"), true))
	assert_true(CombatScreen.accepts_event(_event("combat", "combat.hit"), true))
	assert_true(CombatScreen.accepts_event(_event("combat", "combat.death"), true))


func test_전투_화면이_없으면_받지_않는다() -> void:
	assert_false(CombatScreen.accepts_event(_event("combat", "combat.hit"), false))


func test_진행_중인_전투면_화면이_열리기_전에_온_줄도_받는다() -> void:
	var event := _event("combat", "combat.hit")
	assert_true(CombatScreen.accepts_event(event, false, {"is_over": false}))
	assert_false(CombatScreen.accepts_event(event, false, {"is_over": true}))


func test_다른_분류는_받지_않는다() -> void:
	for category: String in ["movement", "item", "social", "system", "dialogue"]:
		assert_false(CombatScreen.accepts_event(_event(category, "x.y"), true), category)


func test_분류가_없으면_받지_않는다() -> void:
	assert_false(CombatScreen.accepts_event({"message": {"key": "combat.hit"}}, true))
