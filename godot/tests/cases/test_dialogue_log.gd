extends TestCase

## 기록 모달의 대화 탭(서버 `dialogue_log`, journal spec R9).
##
## 규칙(`DialogueLogModel`): 첫 쪽·다음 쪽 잇기, 요청 params, 대체 줄. 모달: 기능이 있을 때만
## 탭, 요청 verb, 거르기, 더 보기, 언어 바꿈 다시 그리기, 외침 칸.

const MAIN_SCENE := preload("res://scenes/main/main.tscn")
const VERB := "request_dialogue_log"

var _state: GameStateStore = null
var _translator: TranslatorService = null
var _main: MainScreen = null
var _sender: ActionSender = null
var _modal: JournalScreen = null
## [verb, target, params]
var _actions: Array = []


func before_each() -> void:
	for node: Node in [_main, _sender, _state, _translator]:
		if node != null:
			node.free()
	KeyBindings.ensure()
	_state = GameStateStore.new()
	_translator = TranslatorService.new()
	_translator.load_translations()
	_translator.set_locale("ko")
	# 대사 묶음을 흉내 낸다. `npc.marcus.gone` 은 일부러 뺐다(키가 사라진 옛 기록)
	_translator.apply_bundle(ContentBundle.DIALOGUE, {
		"npc.marcus.hello": {"en": "Peace be with you.", "ko": "평안이 함께하길."},
		"npc.marcus.ask": {"en": "Who are you?", "ko": "누구십니까?"},
		"npc.marcus.bye": {"en": "Mind the road.", "ko": "길 조심하게."},
		"npc.lieutenant.shout.patrol": {"en": "Keep watch!", "ko": "경계를 서라!"},
	})
	_actions = []
	_main = MAIN_SCENE.instantiate()
	_notify_ready(_main)
	_sender = ActionSender.new()
	_main.bind(_state, _translator, _sender)
	_modal = JournalEntry.create(_main)
	_notify_ready(_modal)
	JournalEntry.wire(_modal, _main, _state, _translator, _record)
	_modal.set_gate(true)


## 러너는 루트가 트리에 들어가기 전에 돈다. 엔진처럼 자식부터 READY 를 보낸다
func _notify_ready(node: Node) -> void:
	for child: Node in node.get_children():
		_notify_ready(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)


func _record(verb: String, target: String, params: Dictionary) -> void:
	_actions.append([verb, target, params])


static func _msg(key: String) -> Dictionary:
	return {"key": key, "params": {}}


static func _marcus(id: int, day: int) -> Dictionary:
	return {
		"id": id, "game_day": day,
		"speaker": {"name": {"en": "Brother Marcus", "ko": "마르쿠스 수도사"}, "npc_key": "marcus"},
		"lines": [
			{"who": "npc", "text": _msg("npc.marcus.hello")},
			{"who": "me", "text": _msg("npc.marcus.ask")},
			{"who": "me", "text": "Rowan"},
			{"who": "npc", "text": _msg("npc.marcus.gone")},
		],
	}


static func _knight(id: int, day: int) -> Dictionary:
	return {
		"id": id, "game_day": day,
		"speaker": {"name": {"en": "Knight Lieutenant", "ko": "기사 부관"}, "npc_key": "lieutenant"},
		"lines": [{"who": "npc", "text": _msg("npc.marcus.bye")}],
	}


## 서버 문서의 첫 쪽 모양. 최근순 12, 9
static func _first_page(more: bool = true) -> Dictionary:
	return {
		"type": "dialogue_log", "seq": 3, "more": more,
		"records": [_marcus(12, 14), _knight(9, 10)],
		"speakers": [
			{"npc_key": "marcus", "name": {"en": "Brother Marcus", "ko": "마르쿠스 수도사"}},
			{"npc_key": "lieutenant", "name": {"en": "Knight Lieutenant", "ko": "기사 부관"}},
		],
		"shouts": [{"key": "npc.lieutenant.shout.patrol",
			"speaker": {"name": {"en": "Knight Lieutenant", "ko": "기사 부관"}}, "game_day": 9}],
	}


func _enable() -> void:
	_state.apply_welcome({"features": [Protocol.FEATURE_JOURNAL, Protocol.FEATURE_DIALOGUE_LOG]})
	_state.apply_quest_log({"type": "quest_log", "quests": []})


func _view() -> DialogueLogView:
	return _find_view(_modal)


func _find_view(node: Node) -> DialogueLogView:
	for child: Node in node.get_children():
		if child is DialogueLogView:
			return child as DialogueLogView
		var found := _find_view(child)
		if found != null:
			return found
	return null


## 보이는 모든 Label 과 Button 글
func _texts(node: Node) -> Array[String]:
	var out: Array[String] = []
	for child: Node in node.get_children():
		if child.is_queued_for_deletion():
			continue
		if child is Label:
			out.append((child as Label).text)
		elif child is Button and not child is OptionButton:
			out.append((child as Button).text)
		out.append_array(_texts(child))
	return out


func _button(text: String) -> Button:
	return _find_button(_view(), text)


func _find_button(node: Node, text: String) -> Button:
	for child: Node in node.get_children():
		if child is Button and (child as Button).text == text and not child.is_queued_for_deletion():
			return child as Button
		var found := _find_button(child, text)
		if found != null:
			return found
	return null


func _filter() -> OptionButton:
	return _find_option(_view())


func _find_option(node: Node) -> OptionButton:
	for child: Node in node.get_children():
		if child is OptionButton:
			return child as OptionButton
		var found := _find_option(child)
		if found != null:
			return found
	return null


# 규칙

func test_첫_쪽은_바꾸고_다음_쪽은_뒤에_붙인다() -> void:
	var model := DialogueLogModel.new()
	model.apply(_first_page())
	assert_eq(model.records.size(), 2)
	assert_eq(model.speakers.size(), 2)
	assert_eq(model.shouts.size(), 1)
	assert_true(model.more)
	assert_true(model.is_expanded(12), "가장 최근 묶음은 펼쳐 둔다")
	assert_false(model.is_expanded(9))
	# 다음 쪽 응답에는 speakers·shouts 가 없다
	model.apply({"type": "dialogue_log", "records": [_knight(7, 5), _knight(9, 10)], "more": false})
	assert_eq(model.records.map(func(r: Dictionary) -> int: return r.id), [12, 9, 7],
		"이미 있는 id 는 다시 넣지 않는다")
	assert_eq(model.speakers.size(), 2, "다음 쪽이 화자 목록을 지우지 않는다")
	assert_eq(model.shouts.size(), 1)
	assert_false(model.more)
	# 다시 첫 쪽이 오면 처음부터
	model.apply(_first_page(false))
	assert_eq(model.records.size(), 2)


func test_다음_쪽은_받은_쪽의_가장_작은_id_를_before_id_로_보낸다() -> void:
	var model := DialogueLogModel.new()
	model.apply(_first_page())
	assert_eq(model.oldest_id(), 9)
	assert_eq(model.first_page_params(), {})
	assert_eq(model.next_page_params(), {"before_id": 9})
	model.filter = "marcus"
	assert_eq(model.first_page_params(), {"npc_key": "marcus"})
	assert_eq(model.next_page_params(), {"npc_key": "marcus", "before_id": 9})


func test_기다리는_동안과_더_없을_때는_더_받지_않는다() -> void:
	var model := DialogueLogModel.new()
	assert_false(model.can_load_more(), "아직 아무것도 없다")
	model.apply(_first_page())
	assert_true(model.can_load_more())
	model.loading = true
	assert_false(model.can_load_more())
	model.apply(_first_page(false))
	assert_false(model.can_load_more())


func test_번역하지_못한_키는_키_문자열_대신_대체_줄이다() -> void:
	var gone := {"who": "npc", "text": _msg("npc.marcus.gone")}
	var speaker := {"en": "Brother Marcus", "ko": "마르쿠스 수도사"}
	var shown := DialogueLogModel.line_text(gone, speaker, _translator)
	assert_contains(shown, "…기억나지 않는 말이다.")
	assert_false(shown.contains("npc.marcus.gone"))
	assert_contains(shown, "마르쿠스 수도사", "화자 호칭은 서버가 준 이름")
	var typed := DialogueLogModel.line_text({"who": "me", "text": "Rowan"}, speaker, _translator)
	assert_eq(typed, "나: \"Rowan\"", "입력한 글은 그대로")
	_translator.set_locale("en")
	assert_eq(DialogueLogModel.line_text(
		{"who": "npc", "text": _msg("npc.marcus.hello")}, speaker, _translator),
		"Brother Marcus: \"Peace be with you.\"")


# 디스패치·탭

func test_dialogue_log_를_디스패처가_저장소에_넣는다() -> void:
	var dispatcher := Dispatcher.new()
	dispatcher.state = _state
	dispatcher.handle_frame(JSON.stringify(_first_page()))
	assert_eq(_state.dialogue_log.records.size(), 2)
	_state.reset_session()
	assert_eq(_state.dialogue_log.records.size(), 0, "세션이 비면 지운다")
	assert_false(_state.dialogue_log.received)


func test_기능을_알린_서버에서만_대화_탭이_보인다() -> void:
	var tab := _modal.get_node("%DialogueTab") as Button
	_state.apply_welcome({"features": [Protocol.FEATURE_JOURNAL]})
	_state.apply_quest_log({"type": "quest_log", "quests": []})
	assert_false(tab.visible, "옛 서버")
	_modal.select_tab(JournalModel.TAB_DIALOGUE)
	assert_eq(_modal.current_tab(), JournalModel.TAB_ACTIVE, "기능이 없으면 들어갈 수 없다")
	_enable()
	assert_true(tab.visible)
	assert_eq(tab.text, "대화")


func test_탭에_들어가면_첫_쪽을_요청한다() -> void:
	_enable()
	_modal.open()
	_actions.clear()
	_modal.select_tab(JournalModel.TAB_DIALOGUE)
	assert_eq(_actions, [[VERB, "", {}]])
	assert_true(_view().visible)
	_state.apply_dialogue_log(_first_page())
	var texts := _texts(_view())
	assert_true(texts.has("▾ 마르쿠스 수도사 · 14일째"), "펼친 묶음")
	assert_true(texts.has("▸ 기사 부관 · 10일째"), "접힌 묶음")
	assert_true(texts.has("마르쿠스 수도사: \"평안이 함께하길.\""))
	assert_true(texts.has("나: \"누구십니까?\""))
	assert_true(texts.has("나: \"Rowan\""))
	assert_true(texts.has("마르쿠스 수도사: \"…기억나지 않는 말이다.\""))
	assert_false(texts.has("기사 부관: \"길 조심하게.\""), "접힌 묶음의 줄은 그리지 않는다")


func test_탭을_열어_둔_채_다시_열면_첫_쪽을_다시_요청한다() -> void:
	_enable()
	_modal.open()
	_modal.select_tab(JournalModel.TAB_DIALOGUE)
	_modal.close()
	_actions.clear()
	_modal.open()
	assert_eq(_actions, [["request_quests", "", {}], [VERB, "", {}]])


func test_묶음을_눌러_펼치고_접는다() -> void:
	_enable()
	_modal.open()
	_modal.select_tab(JournalModel.TAB_DIALOGUE)
	_state.apply_dialogue_log(_first_page())
	_button("▸ 기사 부관 · 10일째").pressed.emit()
	assert_true(_texts(_view()).has("기사 부관: \"길 조심하게.\""))
	_button("▾ 기사 부관 · 10일째").pressed.emit()
	assert_false(_texts(_view()).has("기사 부관: \"길 조심하게.\""))


func test_화자를_고르면_npc_key_로_첫_쪽을_다시_받는다() -> void:
	_enable()
	_modal.open()
	_modal.select_tab(JournalModel.TAB_DIALOGUE)
	_state.apply_dialogue_log(_first_page())
	var filter := _filter()
	assert_eq(filter.item_count, 3, "모두 + 화자 둘")
	assert_eq(filter.get_item_text(0), "모두")
	assert_eq(filter.get_item_text(2), "기사 부관", "화자 호칭은 서버가 준 이름")
	_actions.clear()
	filter.select(2)
	filter.item_selected.emit(2)
	assert_eq(_actions, [[VERB, "", {"npc_key": "lieutenant"}]])
	assert_true(filter.disabled, "기다리는 동안 잠근다")
	# 거른 첫 쪽 응답
	_state.apply_dialogue_log({"type": "dialogue_log", "more": false,
		"records": [_knight(9, 10)], "speakers": _first_page().speakers, "shouts": _first_page().shouts})
	assert_eq(_filter().selected, 2, "고른 화자를 유지한다")
	assert_false(_filter().disabled)
	assert_false(_texts(_view()).has("들은 외침"), "거르면 외침 칸은 감춘다")


func test_더_보기는_가장_작은_id_로_이전_쪽을_요청하고_붙인다() -> void:
	_enable()
	_modal.open()
	_modal.select_tab(JournalModel.TAB_DIALOGUE)
	_state.apply_dialogue_log(_first_page())
	_actions.clear()
	_button("더 보기").pressed.emit()
	assert_eq(_actions, [[VERB, "", {"before_id": 9}]])
	assert_true(_button("더 보기").disabled, "기다리는 동안 다시 누르지 못한다")
	_button("더 보기").pressed.emit()
	assert_eq(_actions.size(), 1)
	_state.apply_dialogue_log({"type": "dialogue_log", "more": false, "records": [_knight(7, 5)]})
	assert_eq(_state.dialogue_log.records.size(), 3)
	assert_true(_texts(_view()).has("▸ 기사 부관 · 5일째"))
	assert_true(_button("더 보기") == null, "더 없으면 단추를 없앤다")


func test_외침_칸은_처음_들은_외침을_화자와_날짜로_보인다() -> void:
	_enable()
	_modal.open()
	_modal.select_tab(JournalModel.TAB_DIALOGUE)
	_state.apply_dialogue_log(_first_page())
	var texts := _texts(_view())
	assert_true(texts.has("들은 외침"))
	assert_true(texts.has("기사 부관: \"경계를 서라!\"  (9일째)"))


func test_언어를_바꾸면_키로_다시_그린다() -> void:
	_enable()
	_modal.open()
	_modal.select_tab(JournalModel.TAB_DIALOGUE)
	_state.apply_dialogue_log(_first_page())
	_translator.set_locale("en")
	var texts := _texts(_view())
	assert_true(texts.has("▾ Brother Marcus · Day 14"), "이름은 서버가 준 영어 호칭")
	assert_true(texts.has("Brother Marcus: \"Peace be with you.\""))
	assert_true(texts.has("You: \"Who are you?\""))
	assert_true(texts.has("Brother Marcus: \"…you cannot recall what was said.\""))
	assert_true(texts.has("Shouts you have heard"))
	assert_true(texts.has("Knight Lieutenant: \"Keep watch!\"  (Day 9)"))
	assert_eq((_modal.get_node("%DialogueTab") as Button).text, "Conversations")


func test_기록이_없으면_빈_상태_문구를_보인다() -> void:
	_enable()
	_modal.open()
	_modal.select_tab(JournalModel.TAB_DIALOGUE)
	assert_false(_texts(_view()).has("아직 기록된 대화가 없다."), "응답 전에는 보이지 않는다")
	_state.apply_dialogue_log({"type": "dialogue_log", "records": [], "more": false,
		"speakers": [], "shouts": []})
	assert_true(_texts(_view()).has("아직 기록된 대화가 없다."))


func test_퀘스트_탭으로_돌아오면_목록이_다시_보인다() -> void:
	_enable()
	_modal.open()
	_modal.select_tab(JournalModel.TAB_DIALOGUE)
	_modal.select_tab(JournalModel.TAB_DONE)
	assert_false(_view().visible)
	assert_true((_modal.get_node("%EntryList") as Control).get_parent_control().visible)
