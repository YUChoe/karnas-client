extends TestCase

## 전투 화면의 피드백과 "전투 종료" 알림 흐름(spec.client.combat-ui.design 6장, 8장, D4).

const COMBAT_SCENE := preload("res://scenes/combat/combat.tscn")

var _translator: TranslatorService = null
var _state: GameStateStore = null
var _combat: CombatScreen = null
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
	_done = 0


func _notify_ready(node: Node) -> void:
	for child: Node in node.get_children():
		_notify_ready(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)


func _apply(rat_hp: int, my_turn: bool = true, over: bool = false, combat_id: String = "c1") -> void:
	_state.apply_combat_state({"combat_id": combat_id, "current_turn": "me" if my_turn else "r1",
		"is_my_turn": my_turn, "turn_order": ["me", "r1"], "is_over": over,
		"allies": [{"id": "me", "name": {"ko": "하얀서리"}, "hp": 15, "max_hp": 15, "is_alive": true}],
		"enemies": [{"id": "r1", "name": {"ko": "작은 쥐"}, "hp": rat_hp, "max_hp": 6, "is_alive": rat_hp > 0}]})
	_combat.settle()


func _event(key: String, params: Dictionary = {}) -> void:
	_state.apply_event({"category": "combat", "message": {"key": key, "params": params}})
	_combat.settle()


func _stage() -> CombatStage:
	return _combat.get_node("%Stage")


func _banner() -> CombatBanner:
	return _combat.get_node("%BandPanel")


func _finish() -> void:
	_done += 1


func test_전투가_열리면_시작_띠를_띄운다() -> void:
	_apply(6)
	assert_eq(_banner().text(), "작은 쥐와 전투")
	_banner()._process(2.0)
	assert_eq(_banner().text(), "행동을 고르세요", "띠가 지나면 안내로 돌아간다")


func test_행동_이름_띠() -> void:
	_apply(6)
	_banner()._process(2.0)
	_event("combat.attack_swing", {"actor": {"ko": "작은 쥐"}, "target": {"ko": "하얀서리"}, "weapon": {"ko": "날카로운 이빨"}})
	assert_eq(_banner().text(), "작은 쥐 · 날카로운 이빨")


func test_HP_차이로_숫자를_띄우고_치명타를_가린다() -> void:
	_apply(6)
	_event("combat.critical_hit", {"target": {"ko": "작은 쥐"}, "damage": 4})
	_apply(2, false)
	assert_eq(_stage().pops(), ["r1:4"] as Array[String])
	_stage()._process(5.0)
	assert_eq(_stage().pops(), [] as Array[String], "시간이 지나면 사라진다")


func test_시작_띠는_시간을_채우고_행동_띠는_바로_바뀐다() -> void:
	_apply(6)
	_event("combat.attack_swing", {"actor": {"ko": "하얀서리"}, "weapon": {"ko": "곤봉"}})
	_event("combat.attack_swing", {"actor": {"ko": "작은 쥐"}, "weapon": {"ko": "날카로운 이빨"}})
	assert_eq(_banner().text(), "작은 쥐와 전투", "시작 띠는 제 시간을 채운다")
	_banner()._process(0.9)
	assert_eq(_banner().text(), "작은 쥐 · 날카로운 이빨")
	_event("combat.attack_swing", {"actor": {"ko": "하얀서리"}, "weapon": {"ko": "곤봉"}})
	assert_eq(_banner().text(), "하얀서리 · 곤봉", "행동 띠는 새 행동이 오면 바로 바뀐다")


func test_빗나감은_대상_위에_띄운다() -> void:
	_apply(6, false)
	_event("combat.miss", {"actor": {"ko": "작은 쥐"}})
	assert_eq(_stage().pops(), ["me:빗나감"] as Array[String])


func test_승리하면_전투_종료_알림_뒤_방으로() -> void:
	_apply(6)
	_event("combat.victory", {"monster": {"ko": "작은 쥐"}, "rewards": []})
	_apply(0, false, true)
	_combat.play_end(_finish)
	assert_true(_combat.end_notice().is_playing())
	assert_eq(_combat.end_notice().text(), "전투 종료 · 승리")
	assert_eq(_done, 0)
	_combat.end_notice()._process(CombatEndNotice.SECONDS + 0.1)
	assert_eq(_done, 1)
	assert_false(_combat.end_notice().is_playing())


## 무대에 선 적의 방 엔티티. 그림(`sprite`)이 비면 기본 도형(사람)으로 그려진다
func _enemy_sprites() -> Array[String]:
	var found: Array[String] = []
	for actor: Dictionary in _stage()._actors:
		if Protocol.as_bool(actor.get("enemy")):
			found.append(Protocol.as_string(Protocol.as_dict(actor.get("entity")).get("sprite")))
	return found


func test_끝난_뒤_다시_그려도_적의_그림이_남는다() -> void:
	# QA 1번. 끝 상태 뒤 새 방 정보에는 쓰러진 적이 없고, 다른 요청의 시간 초과가 화면을 다시 그린다
	for over_hp: int in [0, 6]:
		var combat_id := "c%d" % over_hp
		_state.entities = {"r1": {"id": "r1", "kind": "monster", "sprite": "small_rat"}}
		_apply(6, true, false, combat_id)
		assert_eq(_enemy_sprites(), ["small_rat"] as Array[String])
		_apply(over_hp, false, true, combat_id)
		_combat.play_end(_finish)
		_state.entities = {}
		_combat.release_lock()
		assert_eq(_enemy_sprites(), ["small_rat"] as Array[String], "승리·패배 알림 중(HP %d)" % over_hp)
		_combat.end_notice().skip()


func test_적의_그림_기억은_새_전투에서_비운다() -> void:
	_state.entities = {"r1": {"id": "r1", "kind": "monster", "sprite": "small_rat"}}
	_apply(6)
	_apply(0, false, true)
	_state.entities = {}
	_apply(6, true, false, "c2")
	assert_eq(_enemy_sprites(), [""] as Array[String])


func test_도주와_패배도_같은_알림() -> void:
	_apply(6)
	_combat._apply(_combat.flow().choose(CombatKeys.FLEE))
	_apply(6, false, true)
	_combat.play_end(_finish)
	assert_eq(_combat.end_notice().text(), "전투 종료 · 도망쳤다")
	_combat.end_notice().skip()
	assert_eq(_done, 1, "넘기면 바로 방으로")

	_apply(6, true, false, "c2")
	_event("combat.defeat")
	_apply(6, false, true, "c2")
	_combat.play_end(_finish)
	assert_eq(_combat.end_notice().text(), "전투 종료 · 쓰러졌다")


func test_알림_중에_새_전투가_열리면_방으로_가지_않는다() -> void:
	_apply(0, false, true)
	_combat.play_end(_finish)
	_apply(6, true, false, "c2")
	assert_false(_combat.end_notice().is_playing())
	_combat.end_notice()._process(5.0)
	assert_eq(_done, 0)


func test_끝_상태에서도_떠난_나를_보이고_라운드를_세지_않는다() -> void:
	_apply(6)
	_apply(6, false)
	# 서버는 떠나는 사람을 참가자에서 뺀 뒤 끝 상태를 보낸다
	_state.apply_combat_state({"combat_id": "c1", "current_turn": "r1", "is_my_turn": false,
		"turn_order": ["r1"], "is_over": true, "allies": [],
		"enemies": [{"id": "r1", "name": {"ko": "작은 쥐"}, "hp": 0, "max_hp": 6, "is_alive": false}]})
	_combat.settle()
	assert_true(_stage().actor_position("me") is Vector2)
	assert_eq(_combat.current_round(), 1)
	var allies: CombatRoster = _combat.get_node("%AllyRows")
	assert_eq(allies.row_ids, ["me"] as Array[String])


func test_대상_id_로_숫자와_빗나감을_띄우고_HP_차이로_겹치지_않는다() -> void:
	_apply(6)
	_event("combat.hit", {"target": {"ko": "작은 쥐"}, "damage": 2, "actor_id": "me", "target_id": "r1"})
	assert_eq(_stage().pops(), ["r1:2"] as Array[String], "이벤트가 오면 바로")
	_apply(4, false)
	assert_eq(_stage().pops(), ["r1:2"] as Array[String], "같은 피해를 HP 차이로 또 띄우지 않는다")
	_event("combat.miss", {"actor": {"ko": "작은 쥐"}, "actor_id": "r1", "target_id": "me"})
	assert_eq(_stage().pops(), ["r1:2", "me:빗나감"] as Array[String])


func test_서버_라운드와_동료_기력을_보인다() -> void:
	_state.apply_combat_state({"combat_id": "c1", "round": 3, "turn_number": 7, "current_turn": "me",
		"is_my_turn": true, "turn_order": ["me", "p2", "r1"], "is_over": false,
		"allies": [{"id": "me", "name": {"ko": "하얀서리"}, "combatant_type": "player", "hp": 15, "max_hp": 15,
			"is_alive": true, "stamina": 5.0, "max_stamina": 5.0},
			{"id": "p2", "name": {"ko": "바람결"}, "combatant_type": "player", "hp": 9, "max_hp": 12,
			"is_alive": true, "stamina": 2.5, "max_stamina": 5.0}],
		"enemies": [{"id": "r1", "name": {"ko": "작은 쥐"}, "combatant_type": "monster", "hp": 6, "max_hp": 6,
			"is_alive": true, "stamina": null, "max_stamina": null}]})
	_combat.settle()
	assert_eq(_combat.current_round(), 3)
	var allies: CombatRoster = _combat.get_node("%AllyRows")
	assert_eq(allies.row_ids, ["me", "p2"] as Array[String])
	var texts: Array[String] = []
	_collect_labels(allies.get_child(1), texts)
	assert_true(texts.has("2.5/5"), "동료 기력 %s" % [texts])



func _collect_labels(node: Node, out: Array[String]) -> void:
	for child: Node in node.get_children():
		if child is Label:
			out.append((child as Label).text)
		_collect_labels(child, out)
