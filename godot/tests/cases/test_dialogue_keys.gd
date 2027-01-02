extends TestCase

## 대화 선택지의 번호와 키. 물건 목록(아이콘이 있는 사기·팔기 목록)은 번호가 없고 숫자키로 고르지 않는다.
## 위아래 방향키와 Enter 는 어느 대화에서나 되고, 고른 뒤 이어 누른 Enter 는 아무것도 보내지 않는다.
## 화면을 트리에 붙이고 키를 창에 넣어 포커스 이동까지 거친다.

const MAIN_SCENE := preload("res://scenes/main/main.tscn")
const RoomCase := preload("res://tests/cases/test_room_view.gd")
const TranscriptCase := preload("res://tests/cases/test_dialogue_transcript.gd")
const LayoutCase := preload("res://tests/cases/test_explore_layout.gd")
const DIALOGUE_ID := "9c4e1a55-0000-0000-0000-000000000007"

var _state: GameStateStore = null
var _translator: TranslatorService = null
var _sender: ActionSender = null
var _connection: LayoutCase.FakeConnection = null
var _dispatcher: Dispatcher = null
var _main: MainScreen = null
var _modal: DialogueModal = null
## 시각을 물을 때마다 흐르는 시간(ms). 화면이 바뀐 직후의 잠금에 걸리지 않게 넉넉히 둔다
var tick_ms := 1000
var _clock: Array[int] = [0]


func before_each() -> void:
	_free_all()
	KeyBindings.ensure()
	PadInput.using_pad = false
	_state = GameStateStore.new()
	_dispatcher = Dispatcher.new()
	_dispatcher.state = _state
	_translator = TranslatorService.new()
	_translator.load_translations()
	_translator.set_locale("ko")
	_connection = LayoutCase.FakeConnection.new()
	_sender = ActionSender.new()
	_sender.connection = _connection
	_sender.set_dispatcher(_dispatcher)
	_main = MAIN_SCENE.instantiate()
	_root().add_child(_main)
	_main.bind(_state, _translator, _sender)
	_modal = _main.get_node("%DialogueModal")
	_modal._topics.now_ms = func() -> int:
		_clock[0] += tick_ms
		return _clock[0]
	var room := RoomCase.new()
	_send(room._welcome(["room_cells"]))
	_send(room._player_state([4, 1]))
	_send(room._room_info())
	_connection.sent.clear()


func _free_all() -> void:
	for node: Node in [_main, _sender, _connection, _state, _translator]:
		if node != null:
			node.free()
	_main = null
	_sender = null
	_connection = null
	_state = null
	_translator = null


func _root() -> Window:
	return (Engine.get_main_loop() as SceneTree).root


func _send(payload: Dictionary) -> void:
	_dispatcher.handle_frame(JSON.stringify(payload))


func _talk(choices: Array, extra: Dictionary = {}) -> void:
	var payload := TranscriptCase.dialogue(DIALOGUE_ID, "Psst.", choices)
	payload["type"] = "dialogue"
	payload.merge(extra, true)
	_send(payload)
	_settle()


## 러너는 프레임을 돌리지 않는다. 방향키가 화면 자리로 다음 줄을 찾으므로 컨테이너를 바로 배치한다
func _settle() -> void:
	_main.size = Vector2(1280, 720)
	for i: int in 3:
		_modal._fit_choices()
		_sort(_main)


func _sort(node: Node) -> void:
	if node is Container:
		node.notification(Container.NOTIFICATION_SORT_CHILDREN)
	for child: Node in node.get_children():
		_sort(child)


## 돌아가기 한 줄과 물건 `count` 줄
static func _goods(count: int = 2) -> Array:
	var out: Array = [{"index": 8, "text": {"key": "npc.shop.choice.back", "params": {}}}]
	for i: int in count:
		out.append({"index": 101 + i, "text": {"key": "npc.shop.item_plain", "params": {
			"item": {"en": "Health Potion", "ko": "체력 물약"}, "price": 20, "sprite": "object/health_potion"}}})
	return out


func _press(key: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = down
		_root().push_input(event)


func _buttons() -> Array[Button]:
	var out: Array[Button] = []
	for child: Node in _modal.get_node("%ChoiceButtons").get_children():
		out.append(child as Button)
	return out


## 포커스가 있는 선택지의 화면 순번. 없으면 0
func _focused() -> int:
	return _buttons().find(_root().gui_get_focus_owner() as Button) + 1


func _sent_choices() -> Array[int]:
	var out: Array[int] = []
	for payload: Dictionary in _connection.sent:
		if payload.get("verb") == DialogueModal.VERB_CHOICE:
			out.append(Protocol.as_int(Protocol.as_dict(payload.get("params")).get("choice")))
	return out


# 번호와 숫자키

func test_물건_목록에는_번호가_없고_숫자키가_아무것도_보내지_않는다() -> void:
	_talk(_goods())
	var buttons := _buttons()
	assert_eq(buttons.size(), 3)
	for i: int in buttons.size():
		assert_eq(buttons[i].text, _translator.text_of(Protocol.as_dict(_goods()[i]).get("text")), "글만 있다")
		assert_true(buttons[i].icon != null, "아이콘 자리가 있어 글 시작이 맞는다")
	for key: Key in [KEY_1, KEY_2, KEY_3, KEY_KP_2]:
		_press(key)
	assert_eq(_connection.sent.size(), 0)
	assert_true(_modal.transcript().choices_enabled(), "고르기 전 그대로다")


func test_보통_대화는_번호가_있고_숫자키로_고른다() -> void:
	_talk(TranscriptCase.two_choices())
	assert_eq(_buttons()[0].text, "1  보여줘.")
	assert_eq(_buttons()[1].text, "2  나중에.")
	_press(KEY_2)
	assert_eq(_sent_choices(), [7] as Array[int])


func test_아이콘_없는_상점_첫_화면은_번호가_남는다() -> void:
	_talk(_goods())
	_talk([{"index": 1, "text": {"en": "Buy", "ko": "산다"}}, {"index": 2, "text": {"en": "Sell", "ko": "판다"}}])
	assert_eq(_buttons()[0].text, "1  산다")
	assert_eq(_buttons()[1].text, "2  판다")
	_press(KEY_1)
	assert_eq(_sent_choices(), [1] as Array[int], "물건 목록 다음에도 숫자키가 된다")


# 방향키와 Enter

func test_방향키로_옮기고_Enter_로_고른다() -> void:
	for choices: Array in [_goods(), TranscriptCase.two_choices()]:
		_talk(choices)
		_connection.sent.clear()
		assert_eq(_focused(), 0, "열릴 때는 포커스가 없다")
		_press(KEY_DOWN)
		assert_eq(_focused(), 1, "첫 줄")
		_press(KEY_DOWN)
		assert_eq(_focused(), 2)
		_press(KEY_UP)
		assert_eq(_focused(), 1)
		_press(KEY_DOWN)
		assert_eq(_connection.sent.size(), 0, "옮기기만 해서는 보내지 않는다")
		_press(KEY_ENTER)
		assert_eq(_sent_choices(), [Protocol.as_int(Protocol.as_dict(choices[1]).get("index"))] as Array[int])


func test_위_방향키도_첫_줄에_포커스를_준다() -> void:
	_talk(_goods())
	_press(KEY_UP)
	assert_eq(_focused(), 1)


func test_첫_답에서_위로_눌러도_답에_남아_Enter_로_고른다() -> void:
	_talk(TranscriptCase.two_choices())
	_press(KEY_DOWN)
	for i: int in 3:
		_press(KEY_UP)
		assert_eq(_focused(), 1, "대사 칸으로 나가지 않는다")
	_press(KEY_ENTER)
	assert_eq(_sent_choices().size(), 1)


func test_답에_포커스가_있어도_PageUp_PageDown_으로_대사를_굴린다() -> void:
	var long: Array = []
	for i: int in 60:
		long.append({"ko": "대사 %d" % i, "en": "Line %d" % i})
	_talk(TranscriptCase.two_choices(), {"lines": long})
	_press(KEY_DOWN)
	var lines: RichTextLabel = _modal.get_node("%DialogueLines")
	lines.get_content_height()  # 이 러너는 프레임을 돌리지 않는다. 높이를 물어 줄을 재게 한다
	var bar := lines.get_v_scroll_bar()
	bar.value = bar.max_value
	var bottom := bar.value
	_press(KEY_PAGEUP)
	assert_true(bar.value < bottom, "위로 굴린다 %s %s" % [bar.value, bottom])
	_press(KEY_PAGEDOWN)
	assert_eq(bar.value, bottom)
	assert_eq(_focused(), 1, "고르던 답은 그대로다")


func test_입력칸이_있으면_첫_답의_위는_입력칸이다() -> void:
	_talk(TranscriptCase.two_choices(), {"input": {"kind": "display_name", "max_length": 20}})
	_buttons()[0].grab_focus()
	_press(KEY_UP)
	assert_eq(_root().gui_get_focus_owner(), _modal.get_node("%DialogueInput"))


func test_고른_뒤_이어_누른_Enter_는_아무것도_보내지_않는다() -> void:
	_talk(_goods())
	_press(KEY_DOWN)
	_press(KEY_DOWN)
	_press(KEY_ENTER)
	assert_eq(_connection.sent.size(), 1)
	_press(KEY_ENTER)
	_press(KEY_ENTER)
	assert_eq(_connection.sent.size(), 1, "응답을 기다리는 동안")
	_talk(_goods())
	assert_eq(_focused(), 0, "다시 그린 목록에는 포커스가 없다")
	for i: int in 3:
		_press(KEY_ENTER)
	assert_eq(_connection.sent.size(), 1, "다시 그린 뒤")


func test_응답을_기다리는_동안_방향키와_Enter_는_아무것도_하지_않는다() -> void:
	_talk(_goods())
	_modal.choose(2)
	_connection.sent.clear()
	for key: Key in [KEY_DOWN, KEY_UP, KEY_ENTER]:
		_press(key)
		var focus := _root().gui_get_focus_owner()
		assert_true(focus == null, "%d: 포커스가 생기지 않는다 %s" % [key, focus])
	assert_eq(_connection.sent.size(), 0)


func test_이름_입력칸에_쓰는_동안_방향키는_포커스를_옮기지_않는다() -> void:
	_talk(TranscriptCase.two_choices(), {"input": {"kind": "display_name", "max_length": 20}})
	var input: LineEdit = _modal.get_node("%DialogueInput")
	input.grab_focus()
	input.edit()
	for key: Key in [KEY_DOWN, KEY_UP, KEY_1]:
		_press(key)
		assert_eq(_root().gui_get_focus_owner(), input)
	assert_eq(_sent_choices().size(), 0)


func test_긴_목록은_고른_줄이_보이게_스크롤한다() -> void:
	_talk(_goods(40))
	var scroll: ScrollContainer = _modal.get_node("%ChoiceScroll")
	for i: int in 30:
		_press(KEY_DOWN)
		_sort(scroll)
	assert_eq(_focused(), 30)
	assert_true(scroll.scroll_vertical > 0, "스크롤됐다")
	assert_true(scroll.get_global_rect().grow(1.0).encloses(_buttons()[29].get_global_rect()), "고른 줄이 보인다")
	for i: int in 20:
		_press(KEY_DOWN)
	assert_eq(_focused(), 41, "마지막 줄에서 멈춘다")


func test_포커스가_없으면_Enter_는_전처럼_말하기를_연다() -> void:
	_talk(TranscriptCase.two_choices())
	_press(KEY_ENTER)
	assert_true(KeyBindings.is_typing(_root()), "채팅 칸에 쓴다")
	assert_eq(_connection.sent.size(), 0)


func test_대화가_닫히면_방향키로_다시_걷는다() -> void:
	_talk(TranscriptCase.two_choices())
	_press(KEY_DOWN)
	assert_eq(_connection.sent.size(), 0, "대화 중에는 걷지 않는다")
	_talk([], {"is_active": false})
	assert_true(_root().gui_get_focus_owner() == null)
	_press(KEY_DOWN)
	assert_eq(_connection.sent.size(), 1)
	assert_eq(Protocol.as_dict(_connection.sent[0]).get("verb"), RoomWalker.VERB_MOVE_TO)


func test_소지품_창이_위에_있으면_방향키를_대화로_넘기지_않는다() -> void:
	var inventory := InventoryEntry.create(_main)
	InventoryEntry.wire(inventory, _main, _state, _translator,
		func(_verb: String, _target: String, _params: Dictionary) -> void: pass,
		func(_key: String, _params: Dictionary) -> void: pass)
	_talk(TranscriptCase.two_choices())
	inventory.open()
	_press(KEY_DOWN)
	assert_eq(_focused(), 0)
	_free_all()


# 대화 위에 열린 창

## 소지품, 상태, 기록 창. 앞의 둘과 달리 소지품은 가운데 영역 안에 뜬다
func _windows() -> Array[Control]:
	var act := func(_verb: String, _target: String, _params: Dictionary) -> void: pass
	var inventory := InventoryEntry.create(_main)
	InventoryEntry.wire(inventory, _main, _state, _translator, act, func(_key: String, _params: Dictionary) -> void: pass)
	var journal := JournalEntry.create(_main)
	JournalEntry.wire(journal, _main, _state, _translator, act)
	journal.set_gate(true)
	var status := StatusEntry.create(_main)
	StatusEntry.wire(status, _main, _state, _translator, act, inventory, journal)
	status.set_gate(true)
	return [inventory, status, journal]


func _tick_keepers(window: Control) -> void:
	for node: Node in window.find_children("FocusKeeper", "", true, false):
		var keeper: FocusKeeper = node
		keeper.tick()


func test_위에_창이_열리면_뒤의_선택지가_골라지지_않는다() -> void:
	for window: Control in _windows():
		_talk(_goods())
		_connection.sent.clear()
		_press(KEY_DOWN)
		_press(KEY_DOWN)
		assert_eq(_focused(), 2)
		window.call("open")
		_tick_keepers(window)
		for key: Key in [KEY_DOWN, KEY_UP, KEY_SPACE, KEY_ENTER]:
			_press(key)
			assert_eq(_focused(), 0, "%s 키 %d" % [window.name, key])
		assert_eq(_sent_choices().size(), 0, window.name)
		window.call("close")
		_tick_keepers(window)
		# 소지품 창에서 누른 Enter 는 전처럼 채팅 칸을 연다. 그 포커스를 치운다
		_root().gui_release_focus()
		_press(KEY_DOWN)
		assert_eq(_focused(), 1, "%s 을 닫으면 첫 줄부터" % window.name)
	_free_all()


## 창 안의 컨트롤에서 방향키로 옮겨도 가려진 선택지로 나가지 않는다
func test_창_안의_포커스가_뒤의_선택지로_새지_않는다() -> void:
	for window: Control in _windows():
		_talk(_goods(12))
		window.call("open")
		_settle()
		for node: Node in window.find_children("*", "Button", true, false):
			var button: Button = node
			if not button.is_visible_in_tree() or button.focus_mode == Control.FOCUS_NONE:
				continue
			for key: Key in [KEY_DOWN, KEY_UP, KEY_LEFT, KEY_RIGHT]:
				button.grab_focus()
				_press(key)
				assert_eq(_focused(), 0, "%s/%s 키 %d" % [window.name, button.name, key])
		window.call("close")
		_root().gui_release_focus()
	_free_all()


func test_패드로_열고_닫으면_고르던_줄로_돌아온다() -> void:
	for window: Control in _windows():
		_talk(_goods())
		PadInput.using_pad = true
		_buttons()[1].grab_focus()
		window.call("open")
		_tick_keepers(window)
		assert_true(window.is_ancestor_of(_root().gui_get_focus_owner()), "%s 안으로" % window.name)
		window.call("close")
		_tick_keepers(window)
		assert_eq(_focused(), 2, window.name)
	PadInput.using_pad = false
	_free_all()
