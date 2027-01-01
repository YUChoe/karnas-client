extends TestCase

## 한 전투에 적이 여럿일 때의 전투 화면.
##
## 무대 자리(겹치지 않음, 1대1·2대1 자리는 그대로), 시작 띠·행동 띠 이름, 쓰러진 적의 자리와 대상 넘김,
## 마지막 순간 확정 막기, 아래 목록 스크롤, 차례 띠의 얼굴 칸을 본다.

const COMBAT_SCENE := preload("res://scenes/combat/combat.tscn")
## 1280x720 창에서 무대 크기
const AREA := Vector2(1232, 468)
## 이름표 폭(`CombatStage._draw_label`)과 이름표까지 가장 큰 높이(3D 외형 64 × 배율 + 이름표 30)
const LABEL_WIDTH := 200.0
const TALLEST := 64.0

var _translator: TranslatorService = null
var _state: GameStateStore = null
var _combat: CombatScreen = null
var _now := 1000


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
	_now = 1000
	_combat.flow().clock = func() -> int: return _now


func _notify_ready(node: Node) -> void:
	for child: Node in node.get_children():
		_notify_ready(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)


func _rat(id: String, alive: bool = true) -> Dictionary:
	return {"id": id, "name": {"ko": "작은 쥐", "en": "Small Rat"}, "hp": 6 if alive else 0, "max_hp": 6,
		"is_alive": alive, "combatant_type": "monster"}


func _apply(enemies: Array, turn: String = "me", combat_id: String = "c1") -> void:
	var order: Array = ["me"]
	for enemy: Variant in enemies:
		order.append(Protocol.as_dict(enemy).get("id"))
	_state.apply_combat_state({"combat_id": combat_id, "round": 1, "turn_number": 1, "current_turn": turn,
		"is_my_turn": turn == "me", "turn_order": order,
		"allies": [{"id": "me", "name": {"ko": "하얀서리"}, "hp": 12, "max_hp": 15, "is_alive": true}],
		"enemies": enemies, "is_over": false})
	_combat.settle()


func test_한두_마리의_자리는_예전_그대로다() -> void:
	var one := CombatStage.slots(1, true, AREA)
	assert_eq(one[0], Vector2(0.24 * AREA.x, 0.64 * AREA.y))
	var two := CombatStage.slots(2, true, AREA)
	assert_eq(two[0], Vector2(0.24 * AREA.x + 48.0, 0.5 * AREA.y))
	assert_eq(two[1], Vector2(0.24 * AREA.x - 48.0, 0.78 * AREA.y))
	var ally := CombatStage.slots(1, false, AREA)
	assert_eq(ally[0], Vector2(0.74 * AREA.x, 0.64 * AREA.y))
	assert_eq(CombatStage.scale_of(1), CombatStage.SCALE)
	assert_eq(CombatStage.scale_of(3), CombatStage.SCALE)


func test_셋_넷이면_그림과_이름표가_겹치지_않는다() -> void:
	for enemy: bool in [true, false]:
		for count: int in [3, 4]:
			var feet := CombatStage.slots(count, enemy, AREA)
			var tall := TALLEST * CombatStage.scale_of(count) + 30.0
			for a: int in count:
				assert_true(feet[a].x - LABEL_WIDTH * 0.5 >= -LABEL_WIDTH * 0.1, "이름표가 무대 왼쪽 밖")
				assert_true(feet[a].x + LABEL_WIDTH * 0.5 <= AREA.x * 1.05, "이름표가 무대 오른쪽 밖")
				assert_true(feet[a].y - tall > 57.0, "차례 띠와 겹침 %d" % count)
				assert_true(feet[a].y < AREA.y, "무대 아래 밖")
				for b: int in range(a + 1, count):
					var apart := absf(feet[a].x - feet[b].x) >= LABEL_WIDTH or absf(feet[a].y - feet[b].y) >= tall
					assert_true(apart, "%d마리 중 %d·%d 가 겹친다" % [count, a, b])


func test_떠오르는_글자는_차례_띠_밑에서_멈춘다() -> void:
	for count: int in [1, 2, 3, 4]:
		for foot: Vector2 in CombatStage.slots(count, true, AREA):
			for order: int in [0, 1]:
				var head := foot.y - TALLEST * CombatStage.scale_of(count)
				var end := CombatStage.pop_y(head, 26, order, 1.0)
				if order == 0:
					assert_true(end - 26.0 >= CombatStage.POP_TOP, "띠와 겹침 %d" % count)
				assert_true(end < CombatStage.pop_y(head, 26, order, 0.0), "위로 오른다")
	assert_eq(CombatStage.pop_y(300.0, 26, 1, 0.0), 236.0, "아래쪽 인물은 예전 그대로")


func test_안쪽_줄은_접힌_기록_창에_닿지_않는다() -> void:
	var log_left := AREA.x * 0.5 + CombatStage.LOG_COLLAPSED.x
	for count: int in [3, 4]:
		for foot: Vector2 in CombatStage.slots(count, true, AREA):
			assert_true(foot.x + 25.0 * CombatStage.scale_of(count) < log_left)
		for foot: Vector2 in CombatStage.slots(count, false, AREA):
			assert_true(foot.x - 25.0 * CombatStage.scale_of(count) > AREA.x - log_left)


func test_시작_띠는_첫_적과_나머지_수를_말한다() -> void:
	var banner: CombatBanner = _combat.get_node("%BandPanel")
	_apply([_rat("r1")], "me", "c1")
	assert_eq(banner.text(), "작은 쥐와 전투")
	_apply([_rat("r1"), _rat("r2"), _rat("r3")], "me", "c2")
	assert_eq(banner.text(), "작은 쥐 외 2와 전투")
	_translator.set_locale("en")
	_apply([_rat("r1"), _rat("r2")], "me", "c3")
	assert_eq(banner.text(), "Battle with Small Rat and 1 more")


func test_행동_띠는_A_B_이름을_쓴다() -> void:
	_apply([_rat("r1"), _rat("r2")], "r2")
	var banner: CombatBanner = _combat.get_node("%BandPanel")
	banner.clear_flash()
	_combat._on_combat_event({"category": "combat", "message": {"key": "combat.attack_swing", "params": {
		"actor": {"ko": "작은 쥐"}, "actor_id": "r2", "weapon": {"ko": "날카로운 이빨"}}}})
	assert_eq(banner.text(), "작은 쥐 B · 날카로운 이빨")


func test_피해_숫자는_맞은_몹_위에_뜬다() -> void:
	_apply([_rat("r1"), _rat("r2"), _rat("r3")])
	_combat._on_combat_event({"category": "combat", "message": {"key": "combat.hit", "params": {
		"target_id": "r3", "damage": 4, "actor_id": "me"}}})
	var stage: CombatStage = _combat.get_node("%Stage")
	assert_true(stage.pops().has("r3:4"), str(stage.pops()))


func test_쓰러진_몹은_자리를_지키고_연출을_한다() -> void:
	var stage: CombatStage = _combat.get_node("%Stage")
	_apply([_rat("r1"), _rat("r2"), _rat("r3")])
	var before: Array = [stage.actor_position("r1"), stage.actor_position("r3")]
	_apply([_rat("r1"), _rat("r2", false), _rat("r3")])
	assert_eq([stage.actor_position("r1"), stage.actor_position("r3")], before, "남은 몹이 움직이지 않는다")
	assert_eq(stage.falling(), ["r2"] as Array[String])


func test_겹친_자리에서는_살아_있는_몹을_누른다() -> void:
	var stage := CombatStage.new()
	var dead := {"id": "d", "entity": {}, "name": "", "alive": false, "enemy": true}
	var live := {"id": "l", "entity": {}, "name": "", "alive": true, "enemy": true}
	stage.show_actors([dead, live] as Array[Dictionary], "")
	# 크기가 0 이라 두 몹이 같은 자리에 겹친다
	stage._actors[0]["foot"] = Vector2(100, 100)
	stage._actors[1]["foot"] = Vector2(100, 90)
	assert_eq(stage.actor_at(Vector2(100, 60)), "l")
	stage.free()


func test_대상이_쓰러지면_다음_몹으로_넘기고_막_누른_키는_버린다() -> void:
	_apply([_rat("r1"), _rat("r2"), _rat("r3")])
	var flow := _combat.flow()
	flow.choose(CombatKeys.ATTACK)
	flow.move(1)
	assert_eq(flow.current_target(), "r2")
	_apply([_rat("r1"), _rat("r2", false), _rat("r3")])
	assert_eq(flow.current_target(), "r3", "목록에서 다음 생존 몹")
	assert_eq(flow.confirm(), {}, "넘긴 직후 Enter 는 버린다")
	assert_eq(flow.choose(CombatKeys.ATTACK), {}, "같은 숫자 키도 버린다")
	_now += CombatFlow.HOLD_MS
	assert_eq(flow.confirm(), {"send": [CombatKeys.ATTACK, "r3"]})


func test_넘긴_직후에도_직접_고르면_바로_친다() -> void:
	_apply([_rat("r1"), _rat("r2"), _rat("r3")])
	var flow := _combat.flow()
	flow.choose(CombatKeys.ATTACK)
	flow.move(-1)
	assert_eq(flow.current_target(), "r3")
	_apply([_rat("r1"), _rat("r2"), _rat("r3", false)])
	assert_eq(flow.current_target(), "r1", "끝이면 처음으로")
	assert_eq(flow.pick_target("r2"), {"send": [CombatKeys.ATTACK, "r2"]}, "클릭·터치")


func test_직전_대상이_쓰러지면_다음_공격의_기본은_그_다음_몹이다() -> void:
	_apply([_rat("r1"), _rat("r2"), _rat("r3")])
	var flow := _combat.flow()
	flow.choose(CombatKeys.ATTACK)
	flow.move(1)
	flow.confirm()
	_apply([_rat("r1"), _rat("r2", false), _rat("r3")], "r1")
	_apply([_rat("r1"), _rat("r2", false), _rat("r3")], "me")
	flow.choose(CombatKeys.ATTACK)
	assert_eq(flow.current_target(), "r3")
	assert_eq(flow.targets(), ["r1", "r3"] as Array[String], "쓰러진 몹은 대상이 아니다")


func test_아래_목록은_스크롤_안에_있다() -> void:
	_apply([_rat("r1"), _rat("r2"), _rat("r3"), _rat("r4"), _rat("r5")])
	var enemies: CombatRoster = _combat.get_node("%EnemyRows")
	assert_true(enemies.get_parent() is ScrollContainer)
	assert_true(_combat.get_node("%AllyRows").get_parent() is ScrollContainer)
	assert_eq(enemies.row_ids.size(), 5)


func test_차례_띠는_순서가_그대로면_칸을_새로_만들지_않는다() -> void:
	var strip: CombatTurnStrip = _combat.get_node("%TurnStrip")
	var enemy := {"id": "r1", "name": {"ko": "작은 쥐", "en": "Small Rat"}, "hp": 3, "max_hp": 6, "is_alive": true}
	var combat := {"combat_id": "c1", "turn_order": ["me", "r1"], "allies": [{"id": "me", "hp": 5, "max_hp": 5}], "enemies": [enemy]}
	var actors: Array[Dictionary] = [{"id": "me", "name": "하얀서리"},
		{"id": "r1", "name": "작은 쥐", "enemy": true, "alive": true, "entity": {"kind": "monster", "sprite": "monster/template_small_rat"}}]
	strip.show_turns(combat, "me", 1, actors, _translator)
	var rat := strip.faces()[1]
	assert_eq(rat.hp_ratio, 0.5)
	assert_eq(rat.mark, "", "하나뿐인 이름")
	rat.mouse_entered.emit()
	assert_true(rat.is_name_shown())
	enemy["hp"] = 0
	actors[1]["alive"] = false
	strip.show_turns(combat, "r1", 2, actors, _translator)
	assert_true(strip.faces()[1] == rat, "이름을 보는 동안 상태가 와도 칸이 그대로다")
	assert_true(rat.is_name_shown())
	assert_true(rat.now)
	assert_false(rat.alive)
	assert_eq(rat.hp_ratio, 0.0)
	rat.mouse_exited.emit()
	assert_false(rat.is_name_shown())
	combat["turn_order"] = ["me"]
	strip.show_turns(combat, "me", 3, actors, _translator)
	assert_eq(strip.faces().size(), 1)
	strip.show_turns({}, "", 0, [] as Array[Dictionary], _translator)
	assert_eq(strip.get_child_count(), 0)
