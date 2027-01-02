extends TestCase

## 탐험 화면 4분할(UI/UX tasks 3.2·3.3·3.6, 아이소 tasks 1.8·1.9).
##
## 아이소 배치에서 목록이 아코디언 패널로 옮겨 가고, 옛 서버에서는 목록형 화면이
## MainArea 를 채우는지, 대화 모달이 기록을 쌓고 닫힐 때 로그로 넘기는지, Esc 가
## 위에서부터 닫는지 고정한다. 화면을 트리에 붙여 `_ready` 와 신호 연결을 거친다.

const MAIN_SCENE := preload("res://scenes/main/main.tscn")
const RoomCase := preload("res://tests/cases/test_room_view.gd")
const TranscriptCase := preload("res://tests/cases/test_dialogue_transcript.gd")
const DIALOGUE_ID := "9c4e1a55-0000-0000-0000-000000000007"


## 보낸 액션을 모은다. 실제로 보내지 않는다
class FakeConnection:
	extends Connection

	var sent: Array[Dictionary] = []

	func send(payload: Dictionary) -> bool:
		sent.append(payload)
		return true


var _state: GameStateStore = null
var _translator: TranslatorService = null
var _sender: ActionSender = null
var _connection: FakeConnection = null
var _dispatcher: Dispatcher = null
var _main: MainScreen = null


func before_each() -> void:
	for node: Node in [_main, _sender, _connection, _state, _translator]:
		if node != null:
			node.free()
	KeyBindings.ensure()
	_state = GameStateStore.new()
	_dispatcher = Dispatcher.new()
	_dispatcher.state = _state
	_translator = TranslatorService.new()
	_translator.load_translations()
	_translator.set_locale("ko")
	_connection = FakeConnection.new()
	_sender = ActionSender.new()
	_sender.connection = _connection
	_sender.set_dispatcher(_dispatcher)
	_main = MAIN_SCENE.instantiate()
	_notify_ready(_main)
	_main.bind(_state, _translator, _sender)


## 러너는 루트가 트리에 들어가기 전에 돈다. 엔진처럼 자식부터 READY 를 보낸다
func _notify_ready(node: Node) -> void:
	for child: Node in node.get_children():
		_notify_ready(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)


func _send(payload: Dictionary) -> void:
	_dispatcher.handle_frame(JSON.stringify(payload))


func _enter_room(features: Variant) -> void:
	var room := RoomCase.new()
	_send(room._welcome(features))
	_send(room._player_state([4, 1]))
	_send(room._room_info())


func _area() -> MainArea:
	return _main.get_node("%MainArea") as MainArea


func _modal() -> DialogueModal:
	return _main.get_node("%DialogueModal") as DialogueModal


func _ctl(unique: String) -> Control:
	return _main.get_node("%" + unique) as Control


func _parent_name(unique: String) -> String:
	return String(_main.get_node("%" + unique).get_parent().name)


func _dialogue(choices: Array, active: bool = true) -> Dictionary:
	var payload := TranscriptCase.dialogue(DIALOGUE_ID, "Psst.", choices)
	payload["type"] = "dialogue"
	payload["is_active"] = active
	return payload


# 배치

func test_아이소면_목록이_패널로_옮겨_가고_패널은_닫혀_시작한다() -> void:
	_enter_room(["room_cells"])
	var area := _area()
	assert_true(area.is_iso())
	assert_false(area.is_panel_open(), "로그인 때마다 닫힌 상태")
	assert_false(_ctl("ListModeView").visible)
	assert_true(_ctl("ListHandle").visible)
	assert_true(_ctl("MapCorner").visible, "월드 미니맵은 오른쪽 위 모서리")
	assert_eq(_parent_name("Minimap"), "CornerBox")
	var panel := area.panel()
	assert_eq(_main.get_node("%CreatureZone").get_parent(), panel.creature_body())
	assert_eq(_main.get_node("%ObjectsZone").get_parent(), panel.object_body())
	assert_eq(_main.get_node("%DescriptionLabel").get_parent(), panel.description_body())


## 출구 버튼과 휴식 버튼은 미니맵 바로 아래다(이슈 #46). 머리줄에는 휴식 버튼이 없다
func test_출구와_휴식_버튼은_미니맵_아래에_쌓인다() -> void:
	for features: Variant in [["room_cells"], null]:
		_enter_room(features)
		var parent := _main.get_node("%Minimap").get_parent()
		assert_eq(String(parent.name), "CornerBox" if features != null else "ListRight")
		assert_eq(_main.get_node("%ExitsPad").get_parent(), parent)
		assert_eq(_main.get_node("%RestButton").get_parent(), parent)
		assert_eq(_main.get_node("%Minimap").get_index(), 0)
		assert_eq(_main.get_node("%ExitsPad").get_index(), 1)
		assert_eq(_main.get_node("%RestButton").get_index(), 2)
	assert_false(_main.get_node("%Hud").is_ancestor_of(_main.get_node("%RestButton")))


## 미니맵을 접어도 출구·휴식 버튼은 보이고 누를 수 있다
func test_미니맵을_접어도_출구와_휴식_버튼이_남는다() -> void:
	_enter_room(["room_cells"])
	(_main.get_node("%Minimap") as Minimap).set_expanded(false)
	var north: Button = _main.get_node("%NorthButton")
	var rest: Button = _main.get_node("%RestButton")
	assert_true(north.visible and _ctl("ExitsPad").visible)
	assert_false(north.disabled, "북쪽 출구는 쓸 수 있다")
	assert_true(rest.visible)
	rest.pressed.emit()
	assert_eq(Protocol.as_dict(_connection.sent.back()).get("verb"), "rest")
	north.pressed.emit()
	var sent := Protocol.as_dict(_connection.sent.back())
	assert_eq(sent.get("verb"), "move")
	assert_eq(Protocol.as_dict(sent.get("params")).get("direction"), "north")


func test_옛_서버는_목록형_화면이_MainArea_를_채운다() -> void:
	_enter_room(null)
	var area := _area()
	assert_false(area.is_iso())
	assert_true(_ctl("ListModeView").visible)
	assert_false(_ctl("RoomView").visible)
	assert_false(_ctl("ListHandle").visible)
	assert_false(_ctl("ListPanel").visible)
	assert_eq(_parent_name("CreatureZone"), "CreaturePane")
	assert_eq(_parent_name("Minimap"), "ListRight")
	area.set_panel_open(true)
	assert_false(area.is_panel_open(), "목록형에서는 패널을 열지 않는다")


func test_패널을_열면_손잡이가_패널_옆으로_가고_개수_배지가_붙는다() -> void:
	_enter_room(["room_cells"])
	var area := _area()
	area.set_panel_open(true)
	assert_true(_ctl("ListPanel").visible)
	assert_eq((_main.get_node("%ListHandle") as Control).offset_left, ListPanel.WIDTH)
	var creatures: AccordionSection = _main.get_node("%ListPanel").get_node("%CreatureSection")
	# 약탈자, 쥐, 나
	assert_contains(creatures.header_text(), "(3)")
	assert_true(_main.get_node("%ListPanel").get_node_or_null("%ExitSection") == null,
		"출구는 패널이 아니라 미니맵 아래에 있다")


func test_팝오버는_패널이_열리면_행_아래_닫히면_아이소_위에_뜬다() -> void:
	_enter_room(["room_cells"])
	var area := _area()
	var popover: ActionPopover = _main.get_node("%ActionPopover")
	_main._on_entity_selected(RoomCase.RAIDER)
	assert_true(popover.visible)
	assert_eq(_parent_name("ActionPopover"), "PopoverLayer")
	area.set_panel_open(true)
	assert_eq(popover.get_parent().get_parent(), _main.get_node("%CreatureZone"),
		"패널 안 엔티티 목록")


func test_떠_있는_팝오버는_대상이_걸어도_제자리에_있다() -> void:
	# QA 3번. 따라 움직이면 누르려던 동사 버튼이 달아난다
	_enter_room(["room_cells"])
	var popover: ActionPopover = _main.get_node("%ActionPopover")
	_main._on_entity_selected(RoomCase.RAIDER)
	popover.position = Vector2(200, 40)
	popover.custom_minimum_size.x = 1.0
	_state.entities_changed.emit()
	assert_true(popover.visible)
	assert_eq(popover.position, Vector2(200, 40))
	assert_eq(popover.custom_minimum_size.x, 1.0, "자리를 다시 잡지 않는다")
	_state.entities.erase(RoomCase.RAIDER)
	_state.entities_changed.emit()
	assert_false(popover.visible, "대상이 사라지면 닫는다")


func test_패널_안_팝오버는_행을_다시_만들어도_행_아래에_있다() -> void:
	_enter_room(["room_cells"])
	_area().set_panel_open(true)
	var popover: ActionPopover = _main.get_node("%ActionPopover")
	_main._on_entity_selected(RoomCase.RAIDER)
	_state.entities_changed.emit()
	assert_true(popover.visible)
	assert_eq(popover.get_parent().get_parent(), _main.get_node("%CreatureZone"))


func test_팝오버는_미니맵과_목록_손잡이를_덮지_않는다() -> void:
	# QA 8번
	_enter_room(["room_cells"])
	var area := _area()
	area.size = Vector2(1232, 429)
	var corner := _ctl("MapCorner")
	corner.position.x = 1000.0
	var box := Vector2(MainArea.FLOAT_WIDTH, 200)
	assert_eq(area._inside(Vector2(900, 100), box).x + box.x, 1000.0 - MainArea.FLOAT_MARGIN)
	assert_eq(area._inside(Vector2(-50, 100), box).x, 48.0 + MainArea.FLOAT_MARGIN)
	area.set_panel_open(true)
	assert_eq(area._inside(Vector2(0, 100), box).x, ListPanel.WIDTH + 48.0 + MainArea.FLOAT_MARGIN)


func test_방_화면은_지도_모서리를_뺀_가운데이고_미니맵을_접어도_그대로다() -> void:
	# item 271. 던전처럼 미니맵이 숨어도 같은 값이라 좌우로 튀지 않는다
	_enter_room(["room_cells"])
	var view: RoomView = _main.get_node("%RoomView")
	var corner := _ctl("MapCorner")
	assert_eq(view.right_inset, 232.0)
	assert_eq(view.right_inset, -corner.offset_left)
	view.size = Vector2(1232, 429)
	view._on_resized()
	var before := view.view_offset()
	var me := view.cell_position(Vector2i(4, 1))
	assert_true(absf(me.x - 500.0) < 0.01, "%s" % me)
	_ctl("Minimap").visible = false
	view._on_resized()
	assert_eq(view.view_offset(), before)


func test_Esc_는_팝오버_다음_패널_순으로_닫는다() -> void:
	_enter_room(["room_cells"])
	var area := _area()
	area.set_panel_open(true)
	_main._on_entity_selected(RoomCase.RAIDER)
	assert_true(_main.handle_escape())
	assert_false((_main.get_node("%ActionPopover") as Control).visible)
	assert_true(area.is_panel_open())
	assert_true(_main.handle_escape())
	assert_false(area.is_panel_open())
	assert_false(_main.handle_escape(), "닫을 것이 없으면 라우터에 넘긴다")


# 대화 모달

func test_대화가_오면_모달이_뜨고_뒤_화면_키를_막는다() -> void:
	_enter_room(["room_cells"])
	_main._on_entity_selected(RoomCase.RAIDER)
	_send(_dialogue(TranscriptCase.two_choices()))
	var modal := _modal()
	assert_true(modal.visible)
	assert_false((_main.get_node("%ActionPopover") as Control).visible, "팝오버는 닫힌다")
	assert_false((_main.get_node("%RoomView") as RoomView).keys_enabled)
	assert_eq(modal.mouse_filter, Control.MOUSE_FILTER_STOP, "막이 아래 입력을 막는다")
	var buttons := modal.get_node("%ChoiceButtons").get_children()
	assert_eq(buttons.size(), 2)
	assert_eq((buttons[0] as Button).text, "1  보여줘.")


func test_선택하면_선택지가_막히고_서버_index_를_보낸다() -> void:
	_enter_room(["room_cells"])
	_send(_dialogue(TranscriptCase.two_choices()))
	var modal := _modal()
	modal.choose(2)
	var last: Dictionary = _connection.sent.back()
	assert_eq(last.get("verb"), "dialogue_choice")
	assert_eq(Protocol.as_dict(last.get("params")).get("choice"), 7)
	for child: Node in modal.get_node("%ChoiceButtons").get_children():
		if not child.is_queued_for_deletion():
			assert_true((child as Button).disabled)
	var sent := _connection.sent.size()
	modal.choose(1)
	assert_eq(_connection.sent.size(), sent, "응답 전 중복 전송 없음")


func test_대화가_끝나면_기록을_로그_대화_탭으로_옮기고_모달을_닫는다() -> void:
	_enter_room(["room_cells"])
	_send(_dialogue(TranscriptCase.two_choices()))
	_modal().choose(1)
	_send(_dialogue([], false))
	assert_false(_modal().visible)
	assert_true((_main.get_node("%RoomView") as RoomView).keys_enabled)
	var log: EventLog = _main.get_node("%EventLog")
	log.select_filter(EventLog.CHANNEL_CHAT)
	var text := (log.get_node("%LogView") as RichTextLabel).get_parsed_text()
	assert_contains(text, "밀수꾼: \"Psst.\"")
	assert_contains(text, "나: \"보여줘.\"")


func test_Esc_는_대화를_두_번에_걸쳐_끝낸다() -> void:
	_enter_room(["room_cells"])
	_send(_dialogue(TranscriptCase.two_choices()))
	_modal()._topics.now_ms = func() -> int: return Time.get_ticks_msec() + DialogueTopics.LOCK_MS
	var sent := _connection.sent.size()
	assert_true(_main.handle_escape())
	assert_eq(_connection.sent.size(), sent, "첫 Esc 는 확인만")
	assert_eq((_modal().get_node("%DialogueEnd") as Button).text,
		_translator.t("ui.dialogue.end_confirm"))
	assert_true(_main.handle_escape())
	assert_eq(Protocol.as_dict(_connection.sent.back()).get("verb"), "dialogue_end")


# 라우터와 키

func test_라우터는_안쪽부터_닫고_돌아가기를_부른다() -> void:
	var router := ScreenRouter.new()
	var home := Control.new()
	var sub := Control.new()
	var calls: Array[String] = []
	var inner_open := [true]
	router.add(home, Callable(), func() -> bool:
		calls.append("inner")
		var was: bool = inner_open[0]
		inner_open[0] = false
		return was)
	router.add(sub, func() -> void:
		calls.append("back")
		router.show_only(home))
	router.show_only(sub)
	assert_eq(router.current(), sub)
	assert_false(home.visible)
	assert_true(router.escape())
	assert_eq(router.current(), home)
	assert_true(router.escape(), "안쪽 층을 닫았다")
	assert_false(router.escape(), "탐험 화면은 Esc 로 바뀌지 않는다")
	assert_eq(calls, ["back", "inner", "inner"] as Array[String])
	for node: Node in [router, home, sub]:
		node.free()


func test_숫자키는_선택지_순번이다() -> void:
	for pair: Array in [[KEY_1, 1], [KEY_9, 9], [KEY_KP_3, 3], [KEY_A, 0], [KEY_0, 0]]:
		var event := InputEventKey.new()
		event.physical_keycode = pair[0]
		event.pressed = true
		assert_eq(KeyBindings.choice_number(event), pair[1], str(pair[0]))
	assert_false(KeyBindings.is_typing(null))
	for action: String in [KeyBindings.CLOSE, KeyBindings.SPEAK, KeyBindings.TOGGLE_LIST]:
		assert_true(InputMap.has_action(action), action)


# 이동 안내(이슈 #45)

func _log_text() -> String:
	var log: EventLog = _main.get_node("%EventLog")
	return (log.get_node("%LogView") as RichTextLabel).get_parsed_text()


func test_갈_수_없는_칸_안내는_알림_줄이_아니라_로그에_남는다() -> void:
	_enter_room(["room_cells"])
	var notices: Array[String] = []
	_main.notice_requested.connect(
		func(key: String, _p: Dictionary) -> void: notices.append(key))
	(_main.get_node("%RoomView") as RoomView).refuse(Vector2i(0, 0))
	assert_eq(notices, [] as Array[String], "알림 줄로 보내지 않는다")
	assert_contains(_log_text(), _translator.t(RoomView.NOTICE_UNREACHABLE))



## 거절 사유(휴식 거절 등)는 로그 "전체" 에 system 줄로 남는다(item 79)
func test_거절_안내는_로그_전체에_남는다() -> void:
	_enter_room(["room_cells"])
	_main.log_notice("ui.rejection.WRONG_STATE")
	assert_contains(_log_text(), _translator.t("ui.rejection.WRONG_STATE"))


# 감정 표현(이슈 #47)

## 고른 그룹의 감정 표현마다 버튼이 하나씩 있고 누르면 바로 보낸다
func test_감정_표현은_항목마다_버튼을_바로_누른다() -> void:
	_enter_room(["room_cells"])
	var social: SocialBar = _main.get_node("%SocialBar")
	var buttons := social.emote_buttons()
	assert_eq(buttons.size(), Emotes.ids_of("action").size())
	assert_eq(buttons[0].text, _translator.t("ui.emote.wave"))
	assert_eq(buttons[0].focus_mode, Control.FOCUS_NONE, "방향키를 먹지 않는다")
	buttons[1].pressed.emit()
	var sent := Protocol.as_dict(_connection.sent.back())
	assert_eq(sent.get("verb"), "emote")
	assert_eq(Protocol.as_dict(sent.get("params")).get("emote_id"), "bow")

	var groups: OptionButton = social.get_node("%GroupOptions")
	groups.select(Emotes.GROUPS.find("reply"))
	groups.item_selected.emit(groups.selected)
	buttons = social.emote_buttons()
	assert_eq(buttons.size(), Emotes.ids_of("reply").size())
	assert_eq(String(buttons[0].name), "yes")
	_translator.set_locale("en")
	assert_eq(buttons[0].text, _translator.t("ui.emote.yes"))


## 감정 표현 줄이 두 줄로 감싸이면 늘어난 만큼 로그 본문이 내준다(owner 결정, item 76)
class TallBar:
	extends SocialBar

	var extra := 0.0

	func extra_height() -> float:
		return extra


func test_감정_표현_줄이_감싸이면_로그_본문이_그만큼_줄어든다() -> void:
	_enter_room(["room_cells"])
	var log: EventLog = _main.get_node("%EventLog")
	assert_eq(log.view_height(), EventLog.COMPACT_HEIGHT, "한 줄이면 그대로")
	var bar := TallBar.new()
	log.yield_height_to(bar)
	bar.extra = 39.0
	bar.minimum_size_changed.emit()
	assert_eq(log.view_height(), EventLog.COMPACT_HEIGHT - 39.0)
	bar.extra = 500.0
	bar.minimum_size_changed.emit()
	assert_eq(log.view_height(), EventLog.MIN_VIEW_HEIGHT, "한 줄은 남긴다")
	bar.free()


## 대화 창이 열려 있는 동안만 채팅 줄 몫을 로그 본문이 내준다. 채팅 줄은 접지 않는다
func test_대화_중의_채팅_줄_높이는_로그_본문이_내준다() -> void:
	_enter_room(["room_cells"])
	var log: EventLog = _main.get_node("%EventLog")
	var chat: ChatBar = _main.get_node("%ChatBar")
	log.select_filter(EventLog.CHANNEL_CHAT)
	assert_eq(log.view_height(), EventLog.COMPACT_HEIGHT, "대화 창이 없으면 그대로")
	_send(_dialogue(TranscriptCase.two_choices()))
	assert_true(chat.visible, "대화하면서도 채팅을 쓴다")
	assert_true(chat.row_height() > 0.0)
	assert_eq(log.view_height(), EventLog.COMPACT_HEIGHT - chat.row_height())
	log.select_filter(EventLog.CHANNEL_ALL)
	assert_eq(log.view_height(), EventLog.COMPACT_HEIGHT, "채팅 줄이 없으면 내줄 것도 없다")
	log.select_filter(EventLog.CHANNEL_CHAT)
	assert_eq(log.view_height(), EventLog.COMPACT_HEIGHT - chat.row_height(), "대화 중에 탭을 바꿔도")
	_send(_dialogue([], false))
	assert_eq(log.view_height(), EventLog.COMPACT_HEIGHT, "대화가 끝나면 돌아온다")


func test_로그_본문은_온전한_줄까지만_높이를_쓴다() -> void:
	# QA 11번. 17px 줄 여섯 개(102px)는 96px 에 다섯 개만 온전히 들어간다
	var even: Array[float] = [0.0, 17.0, 34.0, 51.0, 68.0, 85.0]
	assert_eq(EventLog.whole_height(even, 102.0, 96.0), 85.0)
	assert_eq(EventLog.whole_height(even, 102.0, 102.0), 102.0, "다 들어가면 그대로")
	var mixed: Array[float] = [0.0, 17.0, 40.0]
	assert_eq(EventLog.whole_height(mixed, 57.0, 45.0), 40.0, "높이가 다른 줄(이모지)")
	assert_eq(EventLog.whole_height(even, 102.0, 10.0), 10.0, "한 줄도 안 들어가면 칸 높이")


func test_로그_본문은_이름표와_같은_글자_크기다() -> void:
	_enter_room(["room_cells"])
	var log: EventLog = _main.get_node("%EventLog")
	assert_eq(log.view_font_size(), RoomLabels.font_size_of(log))


func test_출구에는_제목을_달지_않는다() -> void:
	_enter_room(["room_cells"])
	assert_true(_main.get_node_or_null("%ExitsTitle") == null)
