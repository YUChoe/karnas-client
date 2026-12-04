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


func _attack() -> void:
	_combat._on_action_pressed(CombatKeys.ATTACK)


func test_고른_적을_공격한다() -> void:
	_apply("c1", [_enemy("recruiter")])
	_combat._on_enemy_pressed("recruiter")
	_attack()
	assert_eq(_sent, [["attack", "recruiter"]])


func test_사망으로_전투가_끝나면_고른_적을_비운다() -> void:
	_apply("c1", [_enemy("recruiter")])
	_combat._on_enemy_pressed("recruiter")
	# 사망 처리: combat_state(is_over) → 부활 방 room_info
	_apply("c1", [_enemy("recruiter")], true)
	assert_eq(_combat.selected_enemy(), "")
	# 부활 뒤 새 전투. 옛 대상으로 보내지 않고 고르라고 알린다
	_apply("c2", [_enemy("rat")])
	_attack()
	assert_eq(_sent, [])
	assert_eq(_notices, ["ui.combat.no_target"])


func test_다른_전투가_열리면_고른_적을_비운다() -> void:
	_apply("c1", [_enemy("recruiter")])
	_combat._on_enemy_pressed("recruiter")
	_apply("c2", [_enemy("recruiter"), _enemy("rat")])
	assert_eq(_combat.selected_enemy(), "")


func test_쓰러지거나_목록에서_빠진_적은_비운다() -> void:
	_apply("c1", [_enemy("a"), _enemy("b")])
	_combat._on_enemy_pressed("a")
	_apply("c1", [_enemy("a", false), _enemy("b")])
	assert_eq(_combat.selected_enemy(), "")
	_combat._on_enemy_pressed("b")
	_apply("c1", [_enemy("a", false)])
	assert_eq(_combat.selected_enemy(), "")


func test_NOT_FOUND_로_거절된_대상으로_다시_보내지_않는다() -> void:
	_apply("c1", [_enemy("recruiter")])
	_combat._on_enemy_pressed("recruiter")
	_attack()
	_combat.forget_target("look", "recruiter")
	assert_eq(_combat.selected_enemy(), "recruiter", "공격 거절만 본다")
	_combat.forget_target("attack", "recruiter")
	for i: int in 5:
		_attack()
	assert_eq(_sent, [["attack", "recruiter"]], "거절 뒤 반복 전송 없음")
	# 서버 목록에 남아 있어도 다시 고를 수 없다
	_combat._on_enemy_pressed("recruiter")
	_attack()
	assert_eq(_sent.size(), 1)
	# 다음 전투에서는 다시 칠 수 있다
	_apply("c2", [_enemy("recruiter")])
	_combat._on_enemy_pressed("recruiter")
	_attack()
	assert_eq(_sent.size(), 2)
