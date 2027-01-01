extends TestCase

## 플레이어 차례 남은 시간(item 170).
##
## 서버는 `combat_state` 의 `turn_time_left` 로 남은 초를 주고, 몬스터 차례면 null, 옛 서버는
## 필드가 없다. 제한 시간이 지나면 `combat.turn_timed_out` 이벤트로 차례를 넘긴다.

const COMBAT_SCENE := preload("res://scenes/combat/combat.tscn")

var _clock: CombatTurnClock = null
var _translator: TranslatorService = null
var _state: GameStateStore = null
var _combat: CombatScreen = null


func before_each() -> void:
	_clock = CombatTurnClock.new()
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


func _notify_ready(node: Node) -> void:
	for child: Node in node.get_children():
		_notify_ready(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)


func _snapshot(turn: String, extra: Dictionary = {}) -> Dictionary:
	var snapshot := {"combat_id": "c1", "current_turn": turn, "is_my_turn": turn == "me",
		"turn_order": ["me", "r1"], "is_over": false,
		"allies": [{"id": "me", "name": {"ko": "하얀서리"}, "hp": 12, "max_hp": 15, "is_alive": true}],
		"enemies": [{"id": "r1", "name": {"ko": "작은 쥐"}, "hp": 4, "max_hp": 6, "is_alive": true}]}
	snapshot.merge(extra, true)
	return snapshot


func _push(snapshot: Dictionary) -> void:
	_state.apply_combat_state(snapshot)
	_combat.settle()


func _strip() -> CombatTurnStrip:
	return _combat.get_node("%TurnStrip")


func test_받은_남은_초에서_클라이언트가_줄인다() -> void:
	_clock.sync(_snapshot("me", {"turn_time_limit": 30, "turn_time_left": 27}), 1000)
	assert_eq(_clock.seconds_left(1000), 27)
	assert_eq(_clock.seconds_left(1500), 27, "올림")
	assert_eq(_clock.seconds_left(2000), 26)
	assert_eq(_clock.seconds_left(27_000), 1)
	assert_eq(_clock.seconds_left(40_000), 0, "넘김을 기다리는 동안 0 에 머문다")


func test_새_상태가_오면_다시_맞춘다() -> void:
	_clock.sync(_snapshot("me", {"turn_time_left": 5}), 0)
	_clock.sync(_snapshot("me", {"turn_time_left": 30.0}), 4000)
	assert_eq(_clock.seconds_left(4000), 30, "JSON 숫자는 float 으로 올 수 있다")


func test_몬스터_차례_옛_서버_끝난_전투는_표시하지_않는다() -> void:
	_clock.sync(_snapshot("r1", {"turn_time_limit": 30, "turn_time_left": null}), 0)
	assert_eq(_clock.seconds_left(0), -1, "몬스터 차례는 null")
	_clock.sync(_snapshot("me", {"turn_time_left": 20}), 0)
	_clock.sync(_snapshot("me"), 0)
	assert_eq(_clock.seconds_left(0), -1, "옛 서버는 필드가 없다")
	_clock.sync(_snapshot("me", {"turn_time_left": 20, "is_over": true}), 0)
	assert_eq(_clock.seconds_left(0), -1)
	_clock.sync(_snapshot("", {"turn_time_left": 20}), 0)
	assert_eq(_clock.seconds_left(0), -1, "차례가 비었다")


func test_10초_이하는_급하다() -> void:
	assert_false(CombatTurnClock.is_urgent(11))
	assert_true(CombatTurnClock.is_urgent(10))
	assert_true(CombatTurnClock.is_urgent(0))
	assert_false(CombatTurnClock.is_urgent(-1))


func test_차례_띠의_라운드_칩_뒤에_남은_시간을_보인다() -> void:
	_push(_snapshot("me", {"turn_time_limit": 30, "turn_time_left": 27}))
	var strip := _strip()
	assert_eq(strip.time_text(), "⏳ 27초")
	assert_eq((strip.get_child(1) as Label).text, "⏳ 27초", "라운드 칩 바로 뒤")
	assert_eq((strip.get_child(2) as CombatFaceChip).name_text(), "하얀서리")
	assert_true((strip.get_child(2) as CombatFaceChip).now)


func test_다른_파티원_차례도_보이고_몬스터_차례면_숨긴다() -> void:
	_push(_snapshot("ally", {"turn_order": ["me", "ally", "r1"], "turn_time_left": 12}))
	assert_eq(_strip().time_text(), "⏳ 12초")
	_push(_snapshot("r1", {"turn_time_left": null}))
	assert_eq(_strip().time_text(), "")
	assert_eq(_strip().get_child_count(), 3, "라운드 + 참가자 둘")


func test_옛_서버면_남은_시간_칩이_없다() -> void:
	_push(_snapshot("me"))
	assert_eq(_strip().time_text(), "")
	assert_eq(_strip().get_child_count(), 3)


func test_남은_시간이_적으면_붉게_그린다() -> void:
	_push(_snapshot("me", {"turn_time_left": 25}))
	var chip := _strip().get_child(1) as Label
	assert_ne(chip.get_theme_color("font_color"), CombatTurnStrip.TIME_URGENT)
	_push(_snapshot("me", {"turn_time_left": 8}))
	chip = _strip().get_child(1) as Label
	assert_eq(chip.text, "⏳ 8초")
	assert_eq(chip.get_theme_color("font_color"), CombatTurnStrip.TIME_URGENT)
	assert_eq((chip.get_theme_stylebox("normal") as StyleBoxFlat).border_color, CombatTurnStrip.TIME_URGENT)


func test_전투가_끝나면_남은_시간을_거둔다() -> void:
	_push(_snapshot("me", {"turn_time_left": 20}))
	_push(_snapshot("me", {"turn_time_left": 20, "is_over": true}))
	assert_eq(_strip().time_text(), "")


func test_넘김_안내를_번역한다() -> void:
	var message := {"key": "combat.turn_timed_out",
		"params": {"actor": {"en": "Whitefrost", "ko": "하얀서리"}, "actor_id": "me"}}
	assert_eq(_translator.render(message), "⏳ 하얀서리의 차례가 시간이 지나 넘어갔습니다.")
	_translator.set_locale("en")
	assert_eq(_translator.render(message), "⏳ Whitefrost's turn timed out.")
	assert_eq(_translator.t("ui.combat.turn_time", {"seconds": 9}), "⏳ 9s")
