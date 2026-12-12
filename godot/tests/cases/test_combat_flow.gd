extends TestCase

## 전투 명령 상태 기계(spec.client.combat-ui.design 4.1, owner item 133 D2).
##
## 행동 → (아이템이면 하위 메뉴) → 대상 → 전송. 보낸 뒤에는 응답까지 잠근다.

var _flow: CombatFlow = null


func before_each() -> void:
	_flow = CombatFlow.new()


func _enemy(id: String, alive: bool = true) -> Dictionary:
	return {"id": id, "name": {"ko": id}, "hp": 5, "max_hp": 5, "is_alive": alive}


func _state(enemies: Array, my_turn: bool = true, combat_id: String = "c1", over: bool = false) -> void:
	_flow.apply_state({"combat_id": combat_id, "is_my_turn": my_turn, "current_turn": "me" if my_turn else "rat",
		"turn_order": ["me", "rat"], "allies": [{"id": "me", "is_alive": true}], "enemies": enemies,
		"is_over": over}, "me")


func test_남의_차례면_기다리고_내_차례면_명령을_고른다() -> void:
	_state([_enemy("rat")], false)
	assert_eq(_flow.stage, CombatFlow.Stage.WAIT)
	assert_eq(_flow.choose("attack"), {}, "기다리는 동안 입력을 받지 않는다")
	_state([_enemy("rat")], true)
	assert_eq(_flow.stage, CombatFlow.Stage.COMMAND)


func test_공격을_고르면_대상을_고르고_확정하면_보낸다() -> void:
	_state([_enemy("rat")])
	assert_eq(_flow.choose("attack"), {})
	assert_eq(_flow.stage, CombatFlow.Stage.TARGET)
	assert_eq(_flow.current_target(), "rat", "적이 하나면 그 적이 기본 대상")
	assert_eq(_flow.confirm(), {"send": ["attack", "rat"]})
	assert_eq(_flow.stage, CombatFlow.Stage.LOCKED)


func test_보낸_뒤에는_응답까지_잠근다() -> void:
	_state([_enemy("rat")])
	_flow.choose("attack")
	_flow.confirm()
	assert_eq(_flow.confirm(), {})
	assert_eq(_flow.choose("flee"), {})
	assert_eq(_flow.pick_target("rat"), {})
	# 거절되면 풀린다
	_flow.release()
	assert_eq(_flow.stage, CombatFlow.Stage.COMMAND)


func test_새_상태가_오면_잠금이_풀린다() -> void:
	_state([_enemy("rat")])
	_flow.choose("flee")
	assert_eq(_flow.stage, CombatFlow.Stage.LOCKED)
	_state([_enemy("rat")], false)
	assert_eq(_flow.stage, CombatFlow.Stage.WAIT)
	_state([_enemy("rat")], true)
	assert_eq(_flow.stage, CombatFlow.Stage.COMMAND)


func test_명령_고르기에서는_적을_눌러도_공격하지_않는다() -> void:
	_state([_enemy("rat")])
	assert_eq(_flow.pick_target("rat"), {})
	assert_eq(_flow.stage, CombatFlow.Stage.COMMAND)


func test_대상_고르기에서_적을_누르면_그_적을_공격한다() -> void:
	_state([_enemy("a"), _enemy("b")])
	_flow.choose("attack")
	assert_eq(_flow.targets(), ["a", "b"] as Array[String])
	assert_eq(_flow.pick_target("b"), {"send": ["attack", "b"]})


func test_같은_단축키를_다시_누르면_확정한다() -> void:
	_state([_enemy("rat")])
	_flow.choose("attack")
	assert_eq(_flow.choose("attack"), {"send": ["attack", "rat"]})


func test_뒤로는_한_단계씩_간다() -> void:
	_state([_enemy("rat")])
	_flow.set_items(["potion"] as Array[String])
	assert_false(_flow.back(), "명령 고르기에서는 갈 곳이 없다")
	_flow.choose("attack")
	assert_true(_flow.back())
	assert_eq(_flow.stage, CombatFlow.Stage.COMMAND)
	_flow.choose("use_item")
	_flow.confirm()
	assert_eq(_flow.stage, CombatFlow.Stage.TARGET)
	assert_true(_flow.back())
	assert_eq(_flow.stage, CombatFlow.Stage.ITEMS)
	assert_true(_flow.back())
	assert_eq(_flow.stage, CombatFlow.Stage.COMMAND)


func test_아이템은_고른_뒤_나를_대상으로_보낸다() -> void:
	_state([_enemy("rat")])
	_flow.set_items(["bread", "potion"] as Array[String])
	_flow.choose("use_item")
	assert_eq(_flow.stage, CombatFlow.Stage.ITEMS)
	_flow.move(1)
	assert_eq(_flow.current_item(), "potion")
	_flow.confirm()
	assert_eq(_flow.targets(), ["me"] as Array[String], "지금 서버는 쓰는 사람에게만 쓴다")
	assert_eq(_flow.confirm(), {"send": ["use_item", "potion"]})


func test_쓸_아이템이_없으면_안내한다() -> void:
	_state([_enemy("rat")])
	assert_eq(_flow.choose("use_item"), {"notice": CombatFlow.NO_ITEM})
	assert_eq(_flow.stage, CombatFlow.Stage.COMMAND)


func test_도주와_턴_넘기기는_바로_보낸다() -> void:
	_state([_enemy("rat")])
	assert_eq(_flow.choose("flee"), {"send": ["flee", ""]})
	_flow.release()
	assert_eq(_flow.pick_command(CombatKeys.ORDER.find("end_turn")), {"send": ["end_turn", ""]})


func test_명령_커서는_목록을_돈다() -> void:
	_state([_enemy("rat")])
	_flow.move(-1)
	assert_eq(CombatKeys.ORDER[_flow.command_index], "end_turn")
	assert_eq(_flow.confirm(), {"send": ["end_turn", ""]})


func test_직전_대상이_기본이고_쓰러지면_남은_적으로() -> void:
	_state([_enemy("a"), _enemy("b")])
	_flow.choose("attack")
	_flow.move(1)
	_flow.confirm()
	_state([_enemy("a"), _enemy("b")])
	_flow.choose("attack")
	assert_eq(_flow.current_target(), "b", "직전 대상")
	_state([_enemy("a"), _enemy("b", false)])
	assert_eq(_flow.targets(), ["a"] as Array[String], "대상 고르기 중에 쓰러지면 빠진다")
	assert_eq(_flow.current_target(), "a")


func test_적이_모두_쓰러지면_대상_고르기를_닫는다() -> void:
	_state([_enemy("rat")])
	_flow.choose("attack")
	_state([_enemy("rat", false)])
	assert_eq(_flow.stage, CombatFlow.Stage.COMMAND)
	assert_eq(_flow.choose("attack"), {"notice": CombatFlow.NO_TARGET})


func test_거절된_적은_다시_고르지_않는다() -> void:
	_state([_enemy("a"), _enemy("b")])
	_flow.forget("a")
	_flow.choose("attack")
	assert_eq(_flow.targets(), ["b"] as Array[String])
	_flow.forget("b")
	assert_eq(_flow.stage, CombatFlow.Stage.COMMAND)
	assert_eq(_flow.choose("attack"), {"notice": CombatFlow.NO_TARGET})


func test_전투가_바뀌거나_끝나면_직전_대상과_거절을_비운다() -> void:
	_state([_enemy("a")])
	_flow.choose("attack")
	_flow.confirm()
	assert_eq(_flow.last_target(), "a")
	_state([_enemy("a")], false, "c1", true)
	assert_eq(_flow.last_target(), "")
	assert_eq(_flow.stage, CombatFlow.Stage.WAIT)
	_flow.forget("a")
	_state([_enemy("a")], true, "c2")
	_flow.choose("attack")
	assert_eq(_flow.targets(), ["a"] as Array[String], "다음 전투에서는 다시 칠 수 있다")


func test_둘이_싸울_때_seq_없는_방송으로_차례가_넘어간다() -> void:
	# A 가 공격을 보내 잠근 뒤, 서버는 참가자 전원에게 상태를 보낸다(행동한 A 에게만 seq)
	var a := CombatFlow.new()
	var b := CombatFlow.new()
	var before := {"combat_id": "c1", "current_turn": "a", "turn_order": ["a", "b", "rat"],
		"enemies": [_enemy("rat")], "allies": [{"id": "a"}, {"id": "b"}], "is_over": false}
	a.apply_state(before.merged({"is_my_turn": true}), "a")
	b.apply_state(before.merged({"is_my_turn": false}), "b")
	a.choose("attack")
	assert_eq(a.confirm(), {"send": ["attack", "rat"]})
	assert_eq(b.stage, CombatFlow.Stage.WAIT)
	var after := before.merged({"current_turn": "b"}, true)
	a.apply_state(after.merged({"is_my_turn": false, "seq": 12}), "a")
	b.apply_state(after.merged({"is_my_turn": true}), "b")
	assert_eq(a.stage, CombatFlow.Stage.WAIT, "A 의 잠금이 풀리고 기다린다")
	assert_eq(b.stage, CombatFlow.Stage.COMMAND, "B 는 seq 없는 상태로 자기 차례를 안다")
	assert_eq(b.choose("attack"), {})
	assert_eq(b.confirm(), {"send": ["attack", "rat"]})
