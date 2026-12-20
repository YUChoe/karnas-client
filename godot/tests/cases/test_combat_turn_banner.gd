extends TestCase

## 차례 표시와 늦춘 재생(owner item 194).
##
## 서버는 내 행동 결과와 "다음은 몹 차례" 상태를 한 번에, 몹의 행동 결과와 다음 차례 상태를 한 번에 보낸다.
## 차례가 바뀐 상태를 그린 뒤에는 "<이름>의 턴" 이 보일 시간만큼 다음 항목을 붙잡아야 한다.

const COMBAT_SCENE := preload("res://scenes/combat/combat.tscn")

var _translator: TranslatorService = null
var _state: GameStateStore = null
var _combat: CombatScreen = null
var _played: Array[String] = []
var _hold := 0.0
var _done := 0


func before_each() -> void:
	for node: Node in [_combat, _state, _translator]:
		if node != null:
			node.free()
	_translator = TranslatorService.new()
	_translator.load_translations()
	_translator.set_locale("ko")
	_state = GameStateStore.new()
	_state.player = {"id": "me", "display_name": "하얀서리"}
	_combat = COMBAT_SCENE.instantiate()
	_notify_ready(_combat)
	_combat.bind(_state, _translator)
	_played.clear()
	_hold = 0.0
	_done = 0


func _notify_ready(node: Node) -> void:
	for child: Node in node.get_children():
		_notify_ready(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)


func _snapshot(turn: String, number: int, extra: Dictionary = {}) -> Dictionary:
	var snapshot := {"combat_id": "c1", "round": 1, "turn_number": number, "current_turn": turn,
		"is_my_turn": turn == "me", "turn_order": ["me", "r1"], "is_over": false,
		"allies": [{"id": "me", "name": {"en": "Whitefrost", "ko": "하얀서리"}, "hp": 15, "max_hp": 15, "is_alive": true}],
		"enemies": [{"id": "r1", "name": {"en": "Small Rat", "ko": "작은 쥐"}, "hp": 6, "max_hp": 6, "is_alive": true}]}
	snapshot.merge(extra, true)
	return snapshot


func _hit() -> void:
	_state.apply_event({"category": "combat", "message": {"key": "combat.hit",
		"params": {"damage": 3, "actor_id": "r1", "target_id": "me"}}})


func _banner() -> CombatTurnBanner:
	return _combat.get_node("%TurnBanner")


func _pops() -> Array[String]:
	return (_combat.get_node("%Stage") as CombatStage).pops()


func _pass(seconds: float) -> void:
	_combat._process(seconds)
	_banner()._process(seconds)


func _record(item: Dictionary) -> float:
	_played.append(Protocol.as_string(item.get("id")))
	return Protocol.as_float(item.get("hold"))


func _item(id: String, hold: float = 0.0) -> Dictionary:
	return {"id": id, "hold": hold}


func test_줄이_비어_있으면_바로_그린다() -> void:
	var playback := CombatPlayback.new(_record)
	playback.push(_item("a"))
	assert_eq(_played, ["a"] as Array[String])
	assert_true(playback.is_idle())


func test_붙잡는_동안_다음_항목은_순서대로_기다린다() -> void:
	var playback := CombatPlayback.new(_record)
	playback.push(_item("turn", 0.9))
	playback.push(_item("swing"))
	playback.push(_item("hit"))
	assert_eq(_played, ["turn"] as Array[String])
	assert_eq(playback.pending(), 2)
	playback.advance(0.5)
	assert_eq(_played, ["turn"] as Array[String], "아직 붙잡는 중")
	playback.advance(0.5)
	assert_eq(_played, ["turn", "swing", "hit"] as Array[String])
	assert_true(playback.is_idle())


func test_붙잡는_항목이_또_있으면_그_뒤로_다시_기다린다() -> void:
	var playback := CombatPlayback.new(_record)
	playback.push(_item("turn1", 0.9))
	playback.push(_item("hit"))
	playback.push(_item("turn2", 0.9))
	playback.push(_item("hit2"))
	playback.advance(1.0)
	assert_eq(_played, ["turn1", "hit", "turn2"] as Array[String])
	playback.advance(1.0)
	assert_eq(_played, ["turn1", "hit", "turn2", "hit2"] as Array[String])


func test_flush_는_기다리지_않고_모두_그린다() -> void:
	var playback := CombatPlayback.new(_record)
	playback.push(_item("a", 5.0))
	playback.push(_item("b", 5.0))
	playback.push(_item("c"))
	playback.flush()
	assert_eq(_played, ["a", "b", "c"] as Array[String])
	assert_true(playback.is_idle())


func test_너무_밀리면_기다리지_않고_비운다() -> void:
	var playback := CombatPlayback.new(_record)
	playback.push(_item("first", 9.0))
	for i: int in CombatPlayback.MAX_BACKLOG + 1:
		playback.push(_item("n%d" % i))
	assert_true(playback.is_idle())
	assert_eq(_played.size(), CombatPlayback.MAX_BACKLOG + 2)


func test_차례가_시작되는_때() -> void:
	var first := _snapshot("me", 1)
	assert_true(CombatPlayback.turn_started({}, first), "새 전투의 첫 차례")
	assert_false(CombatPlayback.turn_started(first, _snapshot("me", 1)), "같은 차례의 다시 온 상태")
	assert_true(CombatPlayback.turn_started(first, _snapshot("r1", 2)), "차례가 넘어감")
	assert_true(CombatPlayback.turn_started(_snapshot("r1", 2), _snapshot("r1", 3)), "같은 몹이 연속 행동")
	assert_false(CombatPlayback.turn_started(first, _snapshot("me", 1, {"is_over": true})), "끝난 전투")
	assert_false(CombatPlayback.turn_started(first, _snapshot("", 2)), "차례 없음")
	var old_server := {"combat_id": "c1", "current_turn": "me"}
	assert_false(CombatPlayback.turn_started(old_server, old_server.duplicate()), "turn_number 없는 옛 서버, 같은 차례")
	assert_true(CombatPlayback.turn_started(old_server, {"combat_id": "c1", "current_turn": "r1"}), "옛 서버, 넘어감")


func test_배너_불투명도는_나타났다_사라진다() -> void:
	assert_eq(CombatTurnBanner.alpha_at(0.0), 0.0)
	assert_eq(CombatTurnBanner.alpha_at(CombatTurnBanner.FADE_IN), 1.0)
	assert_eq(CombatTurnBanner.alpha_at(0.4), 1.0)
	assert_true(CombatTurnBanner.alpha_at(CombatTurnBanner.SECONDS - 0.1) < 1.0)
	assert_eq(CombatTurnBanner.alpha_at(CombatTurnBanner.SECONDS), 0.0)


func test_몹_차례_배너가_보인_뒤에_그_차례의_결과를_그린다() -> void:
	# 내 행동 → 서버가 "몹 차례" 상태를 보낸다
	_state.apply_combat_state(_snapshot("me", 1))
	_combat.settle()
	_combat._process(1.0)
	_state.apply_combat_state(_snapshot("r1", 2))
	assert_eq(_banner().text(), "작은 쥐의 턴")
	assert_true(_banner().is_playing())
	# 곧바로 몹의 행동 결과와 다음 차례(내 차례) 상태가 한꺼번에 온다
	_hit()
	_state.apply_combat_state(_snapshot("me", 3, {"allies": [
		{"id": "me", "name": {"ko": "하얀서리"}, "hp": 12, "max_hp": 15, "is_alive": true}]}))
	assert_eq(_pops(), [] as Array[String], "배너가 보이는 동안 피해 숫자는 기다린다")
	assert_eq(_banner().text(), "작은 쥐의 턴")
	_combat._process(CombatTurnBanner.SECONDS + 0.05)
	assert_eq(_pops(), ["me:3"] as Array[String], "배너 뒤에 결과")
	assert_eq(_banner().text(), "하얀서리의 턴", "내 차례도 띄운다")
	assert_true(_combat.flow().stage != CombatFlow.Stage.WAIT, "내 차례 명령 창이 열린다")


func test_같은_몹이_연속_행동해도_차례마다_띄운다() -> void:
	_state.apply_combat_state(_snapshot("r1", 1))
	_pass(CombatTurnBanner.SECONDS + 0.05)
	assert_false(_banner().is_playing())
	_state.apply_combat_state(_snapshot("r1", 2))
	assert_true(_banner().is_playing())
	assert_eq(_banner().text(), "작은 쥐의 턴")


func test_같은_차례의_상태가_다시_와도_배너를_다시_띄우지_않는다() -> void:
	_state.apply_combat_state(_snapshot("r1", 4))
	_pass(CombatTurnBanner.SECONDS + 0.05)
	_state.apply_combat_state(_snapshot("r1", 4))
	assert_false(_banner().is_playing())


func test_영어는_영국식_문구로_띄운다() -> void:
	_translator.set_locale("en")
	_state.apply_combat_state(_snapshot("r1", 1))
	assert_eq(_banner().text(), "Small Rat's turn")


func test_전투_종료_알림은_밀린_재생이_끝난_뒤에_띄운다() -> void:
	_state.apply_combat_state(_snapshot("r1", 1))
	_hit()
	_state.apply_combat_state(_snapshot("me", 2, {"is_over": true, "allies": [], "current_turn": ""}))
	_combat.play_end(func() -> void: _done += 1)
	assert_false(_combat.end_notice().is_playing(), "배너가 보이는 동안은 겹치지 않는다")
	_pass(CombatTurnBanner.SECONDS + 0.05)
	assert_true(_combat.end_notice().is_playing())
	assert_false(_banner().is_playing(), "끝 알림과 배너가 겹치지 않는다")
	assert_eq(_done, 0)
	_combat.end_notice().skip()
	assert_eq(_done, 1)


func test_세션이_비워지면_밀린_것을_바로_그린다() -> void:
	_state.apply_combat_state(_snapshot("r1", 1))
	_state.apply_combat_state(_snapshot("me", 2))
	_state.reset_session()
	assert_eq(_combat.current_round(), 1)
	assert_false(_banner().is_playing())
