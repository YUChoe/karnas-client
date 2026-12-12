extends TestCase

## 전투 화면의 고른 적(운영 12-03, owner item 74).
##
## 사망·부활로 전투가 끝난 뒤 다음 전투에서 옛 대상으로 `attack` 을 보내고, `NOT_FOUND`
## 거절마다 `look` 이 붙어 번갈아 나갔다. 고른 적은 그 전투 안에서만 쓰고, 찾지 못한다고
## 거절된 대상으로는 다시 보내지 않는다.

const COMBAT_SCENE := preload("res://scenes/combat/combat.tscn")

var _translator: TranslatorService = null
var _state: GameStateStore = null
var _combat: CombatScreen = null
var _sent: Array = []
var _notices: Array[String] = []


func before_each() -> void:
	for node: Node in [_combat, _state, _translator]:
		if node != null:
			node.free()
	_translator = TranslatorService.new()
	_translator.load_translations()
	_translator.set_locale("ko")
	_state = GameStateStore.new()
	_combat = COMBAT_SCENE.instantiate()
	_notify_ready(_combat)
	_combat.bind(_state, _translator)
	_sent = []
	_notices = []
	_combat.action_requested.connect(
		func(verb: String, target: String, _params: Dictionary) -> void: _sent.append([verb, target]))
	_combat.notice_requested.connect(
		func(key: String, _params: Dictionary) -> void: _notices.append(key))


func _notify_ready(node: Node) -> void:
	for child: Node in node.get_children():
		_notify_ready(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)


func _enemy(id: String, alive: bool = true) -> Dictionary:
	return {"id": id, "name": {"ko": id}, "hp": 10, "max_hp": 10, "is_alive": alive}


func _apply(combat_id: String, enemies: Array, is_over: bool = false) -> void:
	_state.apply_combat_state({"combat_id": combat_id, "round": 1, "is_my_turn": true,
		"current_turn": "me", "turn_order": ["me"], "allies": [], "enemies": enemies,
		"is_over": is_over})


## 공격을 고르고 커서의 대상으로 확정한다(행동 → 대상, owner item 133 D2).
func _attack() -> void:
	_combat._apply(_combat.flow().choose(CombatKeys.ATTACK))
	_combat._apply(_combat.flow().confirm())


func test_공격을_고르면_유일한_적을_대상으로_보낸다() -> void:
	_apply("c1", [_enemy("recruiter")])
	_attack()
	assert_eq(_sent, [["attack", "recruiter"]])
	assert_eq(_combat.selected_enemy(), "recruiter")


func test_명령을_고르기_전에_적을_눌러도_공격하지_않는다() -> void:
	_apply("c1", [_enemy("recruiter")])
	_combat._on_actor_pressed("recruiter")
	assert_eq(_sent, [])


func test_사망으로_전투가_끝나면_고른_적을_비운다() -> void:
	_apply("c1", [_enemy("recruiter")])
	_attack()
	# 사망 처리: combat_state(is_over) → 부활 방 room_info
	_apply("c1", [_enemy("recruiter")], true)
	assert_eq(_combat.selected_enemy(), "")
	# 부활 뒤 새 전투. 옛 대상이 아니라 새 전투의 적을 친다
	_apply("c2", [_enemy("rat")])
	_attack()
	assert_eq(_sent, [["attack", "recruiter"], ["attack", "rat"]])


func test_다른_전투가_열리면_고른_적을_비운다() -> void:
	_apply("c1", [_enemy("recruiter")])
	_attack()
	_apply("c2", [_enemy("recruiter"), _enemy("rat")])
	assert_eq(_combat.selected_enemy(), "")


func test_쓰러지거나_목록에서_빠진_적은_비운다() -> void:
	_apply("c1", [_enemy("a"), _enemy("b")])
	_attack()
	assert_eq(_combat.selected_enemy(), "a")
	_apply("c1", [_enemy("a", false), _enemy("b")])
	assert_eq(_combat.selected_enemy(), "")
	_attack()
	assert_eq(_combat.selected_enemy(), "b")
	_apply("c1", [_enemy("a", false)])
	assert_eq(_combat.selected_enemy(), "")


func test_NOT_FOUND_로_거절된_대상으로_다시_보내지_않는다() -> void:
	_apply("c1", [_enemy("recruiter")])
	_attack()
	_combat.forget_target("look", "recruiter")
	assert_eq(_combat.selected_enemy(), "recruiter", "공격 거절만 본다")
	_combat.forget_target("attack", "recruiter")
	_combat.release_lock()
	for i: int in 5:
		_attack()
	assert_eq(_sent, [["attack", "recruiter"]], "거절 뒤 반복 전송 없음")
	assert_eq(_notices[-1], "ui.combat.no_target")
	# 다음 전투에서는 다시 칠 수 있다
	_apply("c2", [_enemy("recruiter")])
	_attack()
	assert_eq(_sent.size(), 2)


func test_응답_전에는_두_번_보내지_않는다() -> void:
	_apply("c1", [_enemy("recruiter")])
	_attack()
	_attack()
	assert_eq(_sent.size(), 1)
	_combat.release_lock()
	_attack()
	assert_eq(_sent.size(), 2)
