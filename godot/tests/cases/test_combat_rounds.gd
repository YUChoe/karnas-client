extends TestCase

## 클라이언트 라운드 계산과 같은 이름 A/B(spec.client.combat-ui.design 3장, 5장).
##
## 서버 `round` 는 행동 수라서 두 번 행동하면 "라운드 3" 이 됐다(조사 캡처 03b).

var _rounds: CombatRounds = null


func before_each() -> void:
	_rounds = CombatRounds.new()


func _turn(turn: String, combat_id: String = "c1", server_round: int = 99) -> int:
	return _rounds.update({"combat_id": combat_id, "round": server_round, "current_turn": turn,
		"turn_order": ["me", "rat"]})


func test_한_바퀴를_돌아야_라운드가_오른다() -> void:
	assert_eq(_turn("me"), 1)
	assert_eq(_turn("rat"), 1)
	assert_eq(_turn("me"), 2)
	assert_eq(_turn("rat"), 2)
	assert_eq(_turn("me"), 3)


func test_서버_round_를_쓰지_않는다() -> void:
	assert_eq(_turn("me", "c1", 2), 1)
	assert_eq(_turn("rat", "c1", 3), 1)


func test_같은_차례가_다시_와도_그대로다() -> void:
	_turn("me")
	assert_eq(_turn("me"), 1, "거절 뒤 같은 상태")
	_turn("rat")
	assert_eq(_turn("rat"), 1)


func test_선공_몹이_먼저여도_되감길_때_오른다() -> void:
	assert_eq(_rounds.update({"combat_id": "c1", "current_turn": "rat", "turn_order": ["rat", "me"]}), 1)
	assert_eq(_rounds.update({"combat_id": "c1", "current_turn": "me", "turn_order": ["rat", "me"]}), 1)
	assert_eq(_rounds.update({"combat_id": "c1", "current_turn": "rat", "turn_order": ["rat", "me"]}), 2)


func test_전투가_바뀌면_1_부터_센다() -> void:
	_turn("me")
	_turn("rat")
	_turn("me")
	assert_eq(_turn("me", "c2"), 1)


func test_같은_이름에는_순서대로_글자를_붙인다() -> void:
	assert_eq(CombatRounds.suffixed(["작은 쥐", "작은 쥐", "늑대"] as Array[String]),
		["작은 쥐 A", "작은 쥐 B", "늑대"] as Array[String])
	assert_eq(CombatRounds.suffixed(["늑대"] as Array[String]), ["늑대"] as Array[String])


func test_적과_우리_편은_따로_센다() -> void:
	var translator := TranslatorService.new()
	translator.load_translations()
	translator.set_locale("ko")
	var names := CombatRounds.display_names({
		"enemies": [{"id": "r1", "name": {"ko": "쥐"}}, {"id": "r2", "name": {"ko": "쥐"}}],
		"allies": [{"id": "p1", "name": {"ko": "쥐"}}],
	}, translator)
	translator.free()
	assert_eq(names, {"r1": "쥐 A", "r2": "쥐 B", "p1": "쥐"})


func test_서버가_센_라운드는_turn_number_가_있을_때만_쓴다() -> void:
	assert_eq(CombatRounds.server_round({"round": 2, "turn_number": 4}), 2)
	assert_eq(CombatRounds.server_round({"round": 4}), 0, "옛 서버의 round 는 행동 수다")
