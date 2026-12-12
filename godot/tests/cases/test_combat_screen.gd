extends TestCase

## 전투 화면 그리기(spec.client.combat-ui.design 3장, 5장).
##
## 차례 띠, 명령 창의 단계별 내용, 같은 이름 A/B, 무대 배치를 본다. 남의 차례에도 그리기가
## 멈추지 않아야 한다.

const COMBAT_SCENE := preload("res://scenes/combat/combat.tscn")

var _translator: TranslatorService = null
var _state: GameStateStore = null
var _combat: CombatScreen = null


func before_each() -> void:
	for node: Node in [_combat, _state, _translator]:
		if node != null:
			node.free()
	_translator = TranslatorService.new()
	_translator.load_translations()
	_translator.set_locale("ko")
	_state = GameStateStore.new()
	_state.player = {"id": "me", "display_name": "하얀서리", "stamina": 4, "max_stamina": 5}
	_combat = COMBAT_SCENE.instantiate()
	_notify_ready(_combat)
	_combat.bind(_state, _translator)


func _notify_ready(node: Node) -> void:
	for child: Node in node.get_children():
		_notify_ready(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)


func _apply(turn: String) -> void:
	_state.apply_combat_state({"combat_id": "c1", "round": 7, "current_turn": turn,
		"is_my_turn": turn == "me", "turn_order": ["me", "r1", "r2"],
		"allies": [{"id": "me", "name": {"ko": "하얀서리"}, "hp": 12, "max_hp": 15, "is_alive": true}],
		"enemies": [{"id": "r1", "name": {"ko": "작은 쥐"}, "hp": 4, "max_hp": 6, "is_alive": true},
			{"id": "r2", "name": {"ko": "작은 쥐"}, "hp": 6, "max_hp": 6, "is_alive": true}],
		"is_over": false})


func _texts(container: Node) -> Array[String]:
	var out: Array[String] = []
	for child: Node in container.get_children():
		if child is Label:
			out.append((child as Label).text)
	return out


func test_남의_차례에도_차례_띠와_안내를_그린다() -> void:
	_apply("r2")
	var strip := _texts(_combat.get_node("%TurnStrip"))
	assert_eq(strip, ["라운드 1", "하얀서리", "작은 쥐 A", "▶ 작은 쥐 B"] as Array[String])
	var commands: CombatCommands = _combat.get_node("%Commands")
	assert_eq(commands.row_count(), 1, "명령 목록 대신 차례 안내 한 줄")
	# 처음에는 시작 띠가 안내를 덮는다(2단계). 지나면 차례 안내다
	var banner: CombatBanner = _combat.get_node("%BandPanel")
	banner._process(2.0)
	assert_eq(banner.text(), "작은 쥐 B의 차례")


func test_같은_이름의_적은_A_B_로_나눈다() -> void:
	_apply("me")
	var enemies: CombatRoster = _combat.get_node("%EnemyRows")
	assert_eq(enemies.row_ids, ["r1", "r2"] as Array[String])
	var stage: CombatStage = _combat.get_node("%Stage")
	assert_true(stage.actor_position("r1") is Vector2)
	assert_true(stage.actor_position("me") is Vector2)


func test_내_차례면_명령_넷을_보이고_아이템_단계에서_하위_메뉴로_바꾼다() -> void:
	_state.inventory = {"items": [{"id": "p1", "template_id": "health_potion", "name": {"ko": "체력 물약"}, "is_usable": true}]}
	_state.inventory_changed.emit()
	_apply("me")
	var commands: CombatCommands = _combat.get_node("%Commands")
	assert_eq(commands.row_count(), 4)
	_combat._apply(_combat.flow().choose(CombatKeys.USE_ITEM))
	assert_eq(_combat.flow().stage, CombatFlow.Stage.ITEMS)
	assert_eq(commands.row_count(), 1, "아이템 한 묶음")
	assert_true(_combat.handle_escape(), "Esc 로 명령 고르기로")
	assert_eq(commands.row_count(), 4)


func test_라운드는_한_바퀴_돌면_오른다() -> void:
	_apply("me")
	_apply("r1")
	_apply("r2")
	assert_eq(_combat.current_round(), 1)
	_apply("me")
	assert_eq(_combat.current_round(), 2)
