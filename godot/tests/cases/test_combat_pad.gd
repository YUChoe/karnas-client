extends TestCase

## 전투 화면의 패드 조작(게임패드 2단계): 키보드와 같은 길, 400ms 유예, 열린 직후 유예, 도주·턴 넘기기는
## 한 번 누름이 아님, 패드 표기는 패드를 쓸 때만, 끝 알림 넘기기.

const COMBAT_SCENE := preload("res://scenes/combat/combat.tscn")

var _translator: TranslatorService = null
var _state: GameStateStore = null
var _combat: CombatScreen = null
var _pad: CombatPad = null
var _sent: Array = []
var _notices: Array[String] = []
var _now := 1000


func before_each() -> void:
	for node: Node in [_combat, _state, _translator]:
		if node != null:
			node.free()
	KeyBindings.ensure()
	PadInput.using_pad = true
	_translator = TranslatorService.new()
	_translator.load_translations()
	_translator.set_locale("ko")
	_state = GameStateStore.new()
	_state.player = {"id": "me", "display_name": "하얀서리"}
	_combat = COMBAT_SCENE.instantiate()
	_notify_ready(_combat)
	_combat.bind(_state, _translator)
	_pad = CombatPad.attach(_combat)
	_now = 1000
	var clock := func() -> int: return _now
	_combat.flow().clock = clock
	_pad.now_ms = clock
	_sent = []
	_notices = []
	_combat.action_requested.connect(func(verb: String, target: String, _p: Dictionary) -> void:
		_sent.append([verb, target]))
	_combat.notice_requested.connect(func(key: String, _p: Dictionary) -> void: _notices.append(key))
	_apply([_rat("r1"), _rat("r2")])


func _notify_ready(node: Node) -> void:
	for child: Node in node.get_children():
		_notify_ready(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)


func _rat(id: String, alive: bool = true) -> Dictionary:
	return {"id": id, "name": {"ko": "작은 쥐", "en": "Small Rat"}, "hp": 6 if alive else 0, "max_hp": 6,
		"is_alive": alive, "combatant_type": "monster"}


func _apply(enemies: Array, turn: String = "me") -> void:
	var order: Array = ["me"]
	for enemy: Variant in enemies:
		order.append(Protocol.as_dict(enemy).get("id"))
	_state.apply_combat_state({"combat_id": "c1", "round": 1, "turn_number": 1, "current_turn": turn,
		"is_my_turn": turn == "me", "turn_order": order,
		"allies": [{"id": "me", "name": {"ko": "하얀서리"}, "hp": 12, "max_hp": 15, "is_alive": true}],
		"enemies": enemies, "is_over": false})
	_combat.settle()


func _press(button: JoyButton, pressed: bool = true) -> bool:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = pressed
	return _pad.handle(event)


func _tap(button: JoyButton) -> void:
	_press(button)
	_press(button, false)


func test_A_는_키보드처럼_공격을_고르고_대상을_친다() -> void:
	_tap(JOY_BUTTON_A)
	assert_eq(_combat.flow().stage, CombatFlow.Stage.TARGET)
	_tap(JOY_BUTTON_DPAD_DOWN)
	_tap(JOY_BUTTON_A)
	assert_eq(_sent, [[CombatKeys.ATTACK, "r2"]])


func test_X_는_공격_RB_는_대상_넘기기다() -> void:
	_tap(JOY_BUTTON_X)
	assert_eq(_combat.flow().stage, CombatFlow.Stage.TARGET)
	_tap(JOY_BUTTON_RIGHT_SHOULDER)
	assert_eq(_combat.flow().current_target(), "r2")
	_tap(JOY_BUTTON_LEFT_SHOULDER)
	assert_eq(_combat.flow().current_target(), "r1")


func test_Y_는_아이템이다() -> void:
	_tap(JOY_BUTTON_Y)
	assert_eq(_notices, [CombatFlow.NO_ITEM] as Array[String], "아이템이 없으면 키보드 4 와 같은 안내")


func test_대상이_쓰러진_직후의_A_는_버린다() -> void:
	_tap(JOY_BUTTON_A)
	_apply([_rat("r1", false), _rat("r2")])
	assert_eq(_combat.flow().current_target(), "r2")
	_tap(JOY_BUTTON_A)
	assert_eq(_sent, [], "400ms 유예")
	_now += CombatFlow.HOLD_MS
	_tap(JOY_BUTTON_A)
	assert_eq(_sent, [[CombatKeys.ATTACK, "r2"]])


func test_화면이_열린_직후와_차례가_막_온_직후의_A_는_받지_않는다() -> void:
	_pad.tick()
	_tap(JOY_BUTTON_A)
	_tap(JOY_BUTTON_X)
	assert_eq(_combat.flow().stage, CombatFlow.Stage.COMMAND, "방 화면에서 연달아 누른 A")
	_now += CombatPad.GUARD_MS
	_apply([_rat("r1"), _rat("r2")], "r1")
	_pad.tick()
	_apply([_rat("r1"), _rat("r2")], "me")
	_pad.tick()
	_tap(JOY_BUTTON_A)
	assert_eq(_combat.flow().stage, CombatFlow.Stage.COMMAND, "내 차례가 막 왔다")
	_now += CombatPad.GUARD_MS
	_tap(JOY_BUTTON_A)
	assert_eq(_combat.flow().stage, CombatFlow.Stage.TARGET)


func test_도주와_턴_넘기기는_A_한_번으로_되지_않는다() -> void:
	for index: int in [2, 3]:
		_combat.flow().command_index = index
		_tap(JOY_BUTTON_A)
		assert_eq(_sent, [], "커서가 %s" % CombatKeys.ORDER[index])
	assert_contains(_combat._commands.hint_text(), "LT+B")


func test_LT_를_누른_채_B_는_도주다() -> void:
	assert_false(_press(JOY_BUTTON_B), "LT 없이 B 는 라우터의 뒤로")
	Input.action_press(PadInput.TRIGGER_LEFT)
	assert_true(_press(JOY_BUTTON_B))
	Input.action_release(PadInput.TRIGGER_LEFT)
	assert_eq(_sent, [[CombatKeys.FLEE, ""]])


func test_Menu_를_1초_누르고_있어야_턴을_넘긴다() -> void:
	_press(JOY_BUTTON_START)
	_now += 500
	_pad.tick()
	assert_contains(_combat._commands.hint_text(), "50%", "남은 정도")
	assert_eq(_sent, [])
	_press(JOY_BUTTON_START, false)
	_now += 1000
	_pad.tick()
	assert_eq(_sent, [], "중간에 놓으면 넘기지 않는다")
	_press(JOY_BUTTON_START)
	_now += CombatPad.HOLD_END_MS
	_pad.tick()
	assert_eq(_sent, [[CombatKeys.END_TURN, ""]])


func test_명령_줄의_패드_표기는_패드를_쓸_때만_보인다() -> void:
	_tap(JOY_BUTTON_DPAD_DOWN)
	_tap(JOY_BUTTON_DPAD_UP)
	assert_eq(_combat._commands.key_texts(), ["X", "Y", "LT+B", "Menu"] as Array[String])
	assert_eq(_combat._commands.hint_text(), _translator.t("ui.combat.pad_hint.command"))
	PadInput.using_pad = false
	_pad.tick()
	assert_eq(_combat._commands.key_texts(), ["1", "4", "3", "9"] as Array[String], "키보드·마우스")
	assert_eq(_combat._commands.hint_text(), _translator.t("ui.combat.hint.command"))


func test_키보드만_쓰면_패드_표기가_없다() -> void:
	PadInput.using_pad = false
	_combat.settle()
	_pad.tick()
	assert_eq(_combat._commands.key_texts(), ["1", "4", "3", "9"] as Array[String])


func test_끝_알림은_뜬_직후가_지나야_패드로_넘긴다() -> void:
	var done: Array[bool] = []
	_combat.end_notice().play("끝", func() -> void: done.append(true))
	_pad.tick()
	_tap(JOY_BUTTON_A)
	assert_true(_combat.end_notice().is_playing(), "전투 중 연타하던 A")
	_now += CombatPad.GUARD_MS
	_tap(JOY_BUTTON_A)
	assert_false(_combat.end_notice().is_playing())
	assert_eq(done, [true] as Array[bool])


func test_전투_전부터_누르던_LT_는_놓을_때까지_도주에_쓰지_않는다() -> void:
	Input.action_press(PadInput.TRIGGER_LEFT)  # 방 화면에서 동작 바퀴를 열던 LT
	_pad._shown = false
	_pad.tick()
	assert_false(_press(JOY_BUTTON_B), "바퀴의 LT 가 전투의 LT+B 로 이어지지 않는다")
	Input.action_release(PadInput.TRIGGER_LEFT)
	_pad.tick()
	Input.action_press(PadInput.TRIGGER_LEFT)
	assert_true(_press(JOY_BUTTON_B), "새로 누른 LT 는 도주")
	Input.action_release(PadInput.TRIGGER_LEFT)
	assert_eq(_sent, [[CombatKeys.FLEE, ""]])