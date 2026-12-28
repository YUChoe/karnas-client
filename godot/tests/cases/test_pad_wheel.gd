extends TestCase

## 방 화면의 바퀴(게임패드 4단계 4-2): 가리키기, 놓으면 실행, 가운데는 아무것도, B 취소,
## 동작 바퀴에서 감정 표현 바퀴로, 전투·대화가 시작되면 실행하지 않고 닫기.

const MAIN_SCENE := preload("res://scenes/main/main.tscn")
const COMBAT_START := {"combat_id": "c-test", "is_over": false, "round": 1, "combatants": []}

var _state: GameStateStore = null
var _translator: TranslatorService = null
var _main: MainScreen = null
var _sender: ActionSender = null
var _wheel: PadWheel = null
var _emotes: Array[String] = []


func before_each() -> void:
	for node: Node in [_main, _sender, _state, _translator]:
		if node != null:
			node.free()
	KeyBindings.ensure()
	PadInput.using_pad = true
	_state = GameStateStore.new()
	_translator = TranslatorService.new()
	_translator.load_translations()
	_translator.set_locale("ko")
	_main = MAIN_SCENE.instantiate()
	_notify_ready(_main)
	_sender = ActionSender.new()
	_main.bind(_state, _translator, _sender)
	_wheel = PadWheel.attach(_main, _state, _translator)
	_emotes = []
	(_main.get_node("%SocialBar") as SocialBar).emote_requested.connect(func(id: String) -> void: _emotes.append(id))


func _notify_ready(node: Node) -> void:
	for child: Node in node.get_children():
		_notify_ready(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)


func _button(index: JoyButton) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = index
	event.pressed = true
	return event


func test_감정_표현_바퀴는_가리킨_칸을_실행한다() -> void:
	_wheel.open(PadWheel.EMOTE, PadInput.TRIGGER_RIGHT)
	assert_eq(_wheel.items().size(), 8)
	_wheel.point(Vector2(0, -1))
	assert_eq(_wheel.selected(), 0, "위가 첫 칸")
	_wheel.point(Vector2(1, 0))
	assert_eq(_wheel.selected(), 2, "오른쪽은 셋째 칸(시계 방향)")
	_wheel.activate()
	assert_eq(_emotes, [PadWheel.EMOTES[2]] as Array[String])
	assert_false(_wheel.visible)
	PadInput.using_pad = false


func test_가운데에서_놓거나_B_면_아무것도_하지_않는다() -> void:
	_wheel.open(PadWheel.EMOTE, PadInput.TRIGGER_RIGHT)
	_wheel.point(Vector2(0.1, 0.1))
	assert_eq(_wheel.selected(), -1)
	_wheel.activate()
	_wheel.open(PadWheel.EMOTE, PadInput.TRIGGER_RIGHT)
	_wheel.point(Vector2(0, -1))
	assert_true(_wheel.handle(_button(JOY_BUTTON_B)))
	assert_false(_wheel.visible)
	assert_eq(_emotes, [] as Array[String])
	PadInput.using_pad = false


func test_동작_바퀴의_감정_표현_칸은_A_로_고르는_감정_바퀴를_연다() -> void:
	_wheel.open(PadWheel.ACTION, PadInput.TRIGGER_LEFT)
	var ids: Array[String] = []
	for item: Dictionary in _wheel.items():
		ids.append(str(item.get("id")))
	assert_eq(ids, ["rest", "map", "status", "journal", "list", "shop", "unfollow", "emote"] as Array[String])
	var opened: Array[String] = []
	_main.status_requested.connect(func() -> void: opened.append("status"))
	_wheel.point(Vector2(1, 1))
	assert_eq(_wheel.selected(), 3)
	_wheel.point(Vector2(0, 1))
	assert_eq(_wheel.selected(), 4)
	_wheel.point(Vector2(1, 0))
	_wheel.activate()
	assert_eq(opened, ["status"] as Array[String])
	_wheel.open(PadWheel.ACTION, PadInput.TRIGGER_LEFT)
	_wheel.point(Vector2(-1, -1))
	_wheel.activate()
	assert_eq(_wheel.kind, PadWheel.EMOTE, "감정 표현 바퀴로")
	assert_eq(_wheel.held, "", "트리거를 놓은 뒤라 A 로 고른다")
	_wheel.point(Vector2(0, -1))
	_wheel.point(Vector2.ZERO)  # 스틱을 놓아도 가리킨 칸이 남는다
	assert_true(_wheel.handle(_button(JOY_BUTTON_A)))
	assert_eq(_emotes, ["wave"] as Array[String])
	PadInput.using_pad = false


func test_못_쓰는_칸은_실행하지_않는다() -> void:
	_wheel.open(PadWheel.ACTION, PadInput.TRIGGER_LEFT)
	var unfollow: Dictionary = _wheel.items()[6]
	assert_false(bool(unfollow.get("enabled")), "따라가지 않을 때 따라가기 중단")
	PadInput.using_pad = false


func test_전투가_시작되면_실행하지_않고_닫는다() -> void:
	_wheel.open(PadWheel.EMOTE, PadInput.TRIGGER_RIGHT)
	_wheel.point(Vector2(0, -1))
	_state.apply_combat_state(COMBAT_START)
	assert_false(_wheel.visible)
	_wheel.activate()
	assert_eq(_emotes, [] as Array[String], "남은 가리킴으로 실행하지 않는다")
	PadInput.using_pad = false


func test_대화가_열리면_닫는다() -> void:
	_wheel.open(PadWheel.ACTION, PadInput.TRIGGER_LEFT)
	_state.apply_dialogue({"dialogue_id": "d", "speaker": {"id": "x", "name": {"en": "M", "ko": "M"}},
		"lines": [{"en": "Hi", "ko": "안녕"}], "choices": [], "is_active": true, "input": null})
	assert_false(_wheel.visible)
	PadInput.using_pad = false
