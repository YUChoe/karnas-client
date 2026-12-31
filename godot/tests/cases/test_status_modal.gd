extends TestCase

## 상태 모달(item 203). 화면 전체를 덮는 막 위 창의 여닫기, 소지품·기록과 겹치지 않음,
## 뒤 화면 입력 차단, 전투·대화 시작 때 닫힘, 창 크기를 고정한다.

const MAIN_SCENE := preload("res://scenes/main/main.tscn")
const TranscriptCase := preload("res://tests/cases/test_dialogue_transcript.gd")

var _state: GameStateStore = null
var _translator: TranslatorService = null
var _main: MainScreen = null
var _sender: ActionSender = null
var _root: Node = null
var _inventory: InventoryScreen = null
var _journal: JournalScreen = null
var _modal: StatusScreen = null
## [verb, target, params]
var _actions: Array = []


func before_each() -> void:
	for node: Node in [_root, _main, _sender, _state, _translator]:
		if node != null:
			node.free()
	KeyBindings.ensure()
	_state = GameStateStore.new()
	_translator = TranslatorService.new()
	_translator.load_translations()
	_translator.set_locale("ko")
	_actions = []
	_main = MAIN_SCENE.instantiate()
	_notify_ready(_main)
	_sender = ActionSender.new()
	_main.bind(_state, _translator, _sender)
	_inventory = InventoryEntry.create(_main)
	_notify_ready(_inventory)
	InventoryEntry.wire(_inventory, _main, _state, _translator, _record,
		func(_key: String, _params: Dictionary) -> void: pass)
	_journal = JournalEntry.create(_main)
	_notify_ready(_journal)
	JournalEntry.wire(_journal, _main, _state, _translator, _record)
	_journal.set_gate(true)
	_root = Node.new()
	_modal = StatusEntry.create(_root)
	_notify_ready(_modal)
	StatusEntry.wire(_modal, _main, _state, _translator, _record, _inventory, _journal)
	_modal.set_gate(true)


## 러너는 루트가 트리에 들어가기 전에 돈다. 엔진처럼 자식부터 READY 를 보낸다
func _notify_ready(node: Node) -> void:
	for child: Node in node.get_children():
		_notify_ready(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)


func _record(verb: String, target: String, params: Dictionary) -> void:
	_actions.append([verb, target, params])


func _key(action: String) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = (InputMap.action_get_events(action)[0] as InputEventKey).physical_keycode
	event.pressed = true
	return event


func _room_keys() -> bool:
	return (_main.get_node("%RoomView") as RoomView).keys_enabled


func test_머리줄_버튼으로_열고_닫기_버튼으로_닫는다() -> void:
	assert_false(_modal.visible)
	_main.status_requested.emit()
	assert_true(_modal.visible)
	assert_eq(_actions.back(), ["request_state", "", {}], "열 때 최신 상태를 요청한다")
	assert_false(_room_keys(), "뒤 화면 키를 막는다")
	(_modal.get_node("%StatusClose") as Button).pressed.emit()
	assert_false(_modal.visible)
	assert_true(_room_keys(), "닫으면 푼다")


func test_C_키로_열고_다시_누르면_닫는다() -> void:
	assert_true(InputMap.has_action(KeyBindings.TOGGLE_STATUS))
	_modal._unhandled_key_input(_key(KeyBindings.TOGGLE_STATUS))
	assert_true(_modal.visible)
	_modal._unhandled_key_input(_key(KeyBindings.TOGGLE_STATUS))
	assert_false(_modal.visible)


func test_Esc_로_닫고_닫혀_있으면_넘긴다() -> void:
	_modal.open()
	assert_true(_modal.handle_escape())
	assert_false(_modal.visible)
	assert_false(_modal.handle_escape())


func test_가리는_막이_마우스를_받는다() -> void:
	assert_eq(_modal.mouse_filter, Control.MOUSE_FILTER_STOP)
	assert_eq((_modal.get_node("Dim") as ColorRect).mouse_filter, Control.MOUSE_FILTER_STOP)
	assert_eq(_modal.anchor_right, 1.0)
	assert_eq(_modal.anchor_bottom, 1.0)


func test_소지품과_기록은_상태와_겹쳐_열리지_않는다() -> void:
	_inventory.open()
	_modal.open()
	assert_true(_modal.visible)
	assert_false(_inventory.visible, "상태를 열면 소지품이 닫힌다")
	assert_false(_room_keys(), "소지품이 닫혀도 상태가 열려 있으면 키를 막는다")
	_inventory.open()
	assert_true(_inventory.visible)
	assert_false(_modal.visible, "소지품을 열면 상태가 닫힌다")
	_modal.open()
	_journal.open()
	assert_false(_modal.visible, "기록을 열면 상태가 닫힌다")
	_modal.open()
	assert_false(_journal.visible)


func test_탐험_화면이_가려져_있으면_열리지_않는다() -> void:
	_modal.set_gate(false)
	_main.status_requested.emit()
	assert_false(_modal.visible)
	_modal.set_gate(true)
	_modal.open()
	_modal.set_gate(false)
	assert_false(_modal.visible, "탐험 화면이 가려지면 닫힌다")


func test_전투가_시작되거나_대화가_오면_닫는다() -> void:
	_modal.open()
	_state.apply_dialogue(TranscriptCase.dialogue("9c4e1a55-0000-0000-0000-000000000007", "Psst."))
	assert_false(_modal.visible, "대화")
	_modal.open()
	_state.combat = {"combat_id": "c1", "is_over": false}
	_state.combat_changed.emit()
	assert_false(_modal.visible, "전투")


func test_창은_가운데에_놓이고_화면_안에_들어간다() -> void:
	var frame := _modal.get_node("%Frame") as Control
	for screen: Vector2 in [Vector2(1280, 720), Vector2(1920, 1080), Vector2(2560, 1440)]:
		_modal.size = screen
		_modal._fit()
		assert_true(Rect2(Vector2.ZERO, screen).encloses(Rect2(frame.position, frame.size)),
			"화면 밖: %s" % screen)
		assert_true(frame.size.x <= StatusScreen.MAX_SIZE.x and frame.size.y <= StatusScreen.MAX_SIZE.y)
		var off := (frame.position + frame.size / 2.0 - screen / 2.0).abs()
		assert_true(off.x <= 1.0 and off.y <= 1.0, "가운데 %s" % screen)
	var scroll := _modal.get_node("%Frame/Box/Scroll") as ScrollContainer
	assert_eq(scroll.horizontal_scroll_mode, ScrollContainer.SCROLL_MODE_DISABLED)


# 외형 고치기 단추와 재단사 안내

func _look_state(player: Dictionary) -> Array[bool]:
	player.merge({"display_name": "가나다라마바사아자차카타", "username": "wwwwwwwwwwwwwwww"})
	_state.player = player
	_state.player_changed.emit()
	return [(_modal.get_node("%LookButton") as Button).visible, (_modal.get_node("%LookGuide") as Label).visible]


func test_외형_단추가_숨으면_재단사_안내가_선다() -> void:
	assert_eq(_look_state({"look_free": true}), [true, false] as Array[bool], "튜토리얼 전: 단추만")
	assert_eq(_look_state({"look_free": false}), [false, true] as Array[bool], "튜토리얼 뒤: 안내만")
	assert_eq(_look_state({}), [false, false] as Array[bool], "옛 서버: 둘 다 없다")
	var guide: Label = _modal.get_node("%LookGuide")
	assert_eq(guide.text, "외형은 재단사 브리타에게서 바꿉니다.")
	_translator.set_locale("en")
	assert_eq(guide.text, "Visit Britta the Tailor to change your look.")


## 가장 긴 이름과 계정으로도 머리줄이 휴대폰 폭의 창(844 의 94%)에 들어간다
func test_재단사_안내가_머리줄을_넘치게_하지_않는다() -> void:
	for locale: String in ["ko", "en"]:
		_translator.set_locale(locale)
		_look_state({"look_free": false})
		var frame: Control = _modal.get_node("%Frame")
		var width := frame.get_combined_minimum_size().x
		assert_true(width <= 844 * StatusScreen.FILL, "%s: %s" % [locale, width])
