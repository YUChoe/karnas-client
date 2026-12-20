extends TestCase

## 기록(저널) 모달(journal spec R8, tasks 3.x).
##
## 표시 규칙(`JournalModel`): 탭 나누기, 서버 순서 유지, 실패 꼬리표, 단계 문구 없는 항목.
## 모달: 진입점 감춤(기능·첫 quest_log), 여닫기(머리줄·J·Esc·닫기·대화·전투), 다시 요청,
## 번역하지 못한 단계 키는 줄을 그리지 않음. 퀘스트 문장은 quest 묶음으로만 들어온다.

const MAIN_SCENE := preload("res://scenes/main/main.tscn")
const TranscriptCase := preload("res://tests/cases/test_dialogue_transcript.gd")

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
	# 서버 quest 묶음을 흉내 낸다. 단계 키 하나(`junkyard_rift.stage.seal`)는 일부러 뺐다
	_translator.apply_bundle(ContentBundle.QUEST, {
		"quest.ch1_failing_fields.title": {"en": "Failing Fields", "ko": "시드는 밭"},
		"quest.ch1_failing_fields.summary": {"en": "A shard.", "ko": "낯선 쇳조각."},
		"quest.ch1_failing_fields.stage.appraise": {"en": "Show it.", "ko": "상인 노인에게 보인다."},
		"quest.ch1_junkyard_rift.title": {"en": "Rift", "ko": "쓰레기장의 틈"},
		"quest.ch1_junkyard_rift.summary": {"en": "A rift.", "ko": "틈."},
		"quest.tutorial_basic_equipment.title": {"en": "Basic Equipment", "ko": "기본 장비"},
		"quest.tutorial_basic_equipment.summary": {"en": "Essences.", "ko": "정수."},
		"quest.tutorial_basic_equipment.stage.done": {"en": "Gave.", "ko": "건넸다."},
		"quest.ch1_expedition_testimony.title": {"en": "Testimony", "ko": "원정의 증언"},
		"quest.ch1_expedition_testimony.summary": {"en": "A witness.", "ko": "증인."},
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


static func _quest(id: String, status: String, stage: Variant, started: int, completed: Variant) -> Dictionary:
	return {
		"id": id, "status": status,
		"title": _msg("quest.%s.title" % id), "summary": _msg("quest.%s.summary" % id),
		"stage_text": _msg("quest.%s.stage.%s" % [id, stage]) if stage is String else null,
		"started_day": started, "completed_day": completed,
	}


## server design 5.1 의 모양. 진행 중 둘(시작 내림차순), 끝난 일 둘(완료 내림차순)
static func _log() -> Dictionary:
	return {"type": "quest_log", "seq": 7, "quests": [
		_quest("ch1_failing_fields", "in_progress", "appraise", 14, null),
		_quest("ch1_junkyard_rift", "in_progress", "seal", 12, null),
		_quest("tutorial_basic_equipment", "completed", "done", 1, 3),
		_quest("ch1_expedition_testimony", "failed", null, 2, 2),
	]}


func _enable() -> void:
	_state.apply_welcome({"features": ["room_cells", Protocol.FEATURE_JOURNAL]})
	_state.apply_quest_log(_log())


func _button() -> Button:
	return _main.get_node("%JournalButton") as Button


func _list() -> VBoxContainer:
	return _modal.get_node("%EntryList") as VBoxContainer


## 목록에 그려진 항목 상자(빈 상태 문구 제외)
func _rows() -> Array[VBoxContainer]:
	var rows: Array[VBoxContainer] = []
	for child: Node in _list().get_children():
		if child is VBoxContainer and not child.is_queued_for_deletion():
			rows.append(child as VBoxContainer)
	return rows


## 항목 상자 안 모든 Label 글
func _texts(row: Node) -> Array[String]:
	var out: Array[String] = []
	for child: Node in row.get_children():
		if child is Label:
			out.append((child as Label).text)
		out.append_array(_texts(child))
	return out


# 표시 규칙

func test_진행_중과_끝난_일로_나누고_서버_순서를_지킨다() -> void:
	var quests := Protocol.as_array(_log().get("quests"))
	var active := JournalModel.entries(quests, JournalModel.TAB_ACTIVE)
	var done := JournalModel.entries(quests, JournalModel.TAB_DONE)
	assert_eq(active.map(func(q: Dictionary) -> String: return q.id),
		["ch1_failing_fields", "ch1_junkyard_rift"])
	assert_eq(done.map(func(q: Dictionary) -> String: return q.id),
		["tutorial_basic_equipment", "ch1_expedition_testimony"])
	assert_eq(JournalModel.entries([{"id": "x", "status": "offered"}], JournalModel.TAB_ACTIVE).size(), 0,
		"모르는 상태는 어느 탭에도 넣지 않는다")


func test_날짜는_진행_중은_시작일_끝난_일은_완료일이다() -> void:
	var quests := Protocol.as_array(_log().get("quests"))
	assert_eq(JournalModel.day_of(quests[0]), 14)
	assert_eq(JournalModel.day_of(quests[2]), 3)
	assert_eq(JournalModel.day_of({"status": "completed", "completed_day": null}), -1)


func test_실패는_꼬리표이고_단계_문구가_없다() -> void:
	var failed := _quest("q", "failed", "done", 1, 2)
	assert_true(JournalModel.is_failed(failed))
	assert_eq(JournalModel.stage_text(failed), {}, "서버가 실어 보내도 그리지 않는다")
	assert_false(JournalModel.is_failed(_quest("q", "completed", "done", 1, 2)))
	assert_eq(JournalModel.stage_text(_quest("q", "in_progress", null, 1, null)), {})


func test_시작_완료_알림만_목록을_다시_받게_한다() -> void:
	assert_true(JournalModel.is_notice({"category": "system", "message": _msg("system.quest.started")}))
	assert_true(JournalModel.is_notice({"category": "system", "message": _msg("system.quest.completed")}))
	assert_false(JournalModel.is_notice({"category": "system", "message": _msg("system.stamina_exhausted")}))


# 디스패치·진입점

func test_quest_log_를_디스패처가_저장소에_넣는다() -> void:
	var dispatcher := Dispatcher.new()
	dispatcher.state = _state
	dispatcher.handle_frame(JSON.stringify(_log()))
	assert_true(_state.quest_log_received)
	assert_eq(_state.quests.size(), 4)


func test_기능과_첫_quest_log_가_있어야_진입점이_보인다() -> void:
	assert_false(_button().visible, "처음에는 감춘다")
	_state.apply_quest_log(_log())
	assert_false(_button().visible, "기능을 알리지 않은 서버")
	_state.apply_welcome({"features": [Protocol.FEATURE_JOURNAL]})
	_state.reset_session()
	assert_false(_button().visible, "기능만 있고 quest_log 전")
	_state.apply_quest_log({"type": "quest_log", "quests": []})
	assert_true(_button().visible, "빈 목록도 받은 것이다")
	_state.reset_session()
	assert_false(_button().visible, "세션이 비면 다시 감춘다")


func test_게임_진입_때_기능이_있는_서버에만_묻는다() -> void:
	_modal.prime()
	assert_eq(_actions, [], "기능 없음")
	_state.apply_welcome({"features": [Protocol.FEATURE_JOURNAL]})
	_modal.prime()
	assert_eq(_actions, [["request_quests", "", {}]])
	assert_false(_modal.visible, "묻기만 하고 열지 않는다")


# 모달

func test_머리줄_버튼으로_열고_다시_누르면_닫는다() -> void:
	_enable()
	var area := _main.get_node("%MainArea") as MainArea
	assert_ne(_modal.get_parent(), area, "가운데 영역 위가 아니라 화면 전체를 덮는 모달이다")
	assert_eq(_button().text, "기록")
	_button().pressed.emit()
	assert_true(_modal.visible)
	assert_false(_room_keys(), "뒤 화면 키를 막는다")
	assert_eq(_actions.back(), ["request_quests", "", {}], "열 때 최신 목록을 요청한다")
	_button().pressed.emit()
	assert_false(_modal.visible)
	assert_true(_room_keys(), "닫으면 푼다")


func _key(action: String) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = (InputMap.action_get_events(action)[0] as InputEventKey).physical_keycode
	event.pressed = true
	return event


func _room_keys() -> bool:
	return (_main.get_node("%RoomView") as RoomView).keys_enabled


func test_가리는_막이_마우스를_받고_화면_전체를_덮는다() -> void:
	assert_eq(_modal.mouse_filter, Control.MOUSE_FILTER_STOP)
	assert_eq((_modal.get_node("Dim") as ColorRect).mouse_filter, Control.MOUSE_FILTER_STOP)
	assert_eq(_modal.anchor_right, 1.0)
	assert_eq(_modal.anchor_bottom, 1.0)


func test_J_키로_열고_닫고_다른_키는_뒤로_보내지_않는다() -> void:
	_enable()
	_modal._unhandled_key_input(_key(KeyBindings.TOGGLE_JOURNAL))
	assert_true(_modal.visible)
	_modal._unhandled_key_input(_key(KeyBindings.CLOSE))
	assert_false(_modal.visible, "Esc 로 닫는다")
	_modal.open()
	_modal._unhandled_key_input(_key(KeyBindings.TOGGLE_JOURNAL))
	assert_false(_modal.visible, "J 를 다시 누르면 닫는다")


func test_진입점이_꺼져_있으면_J_로_열리지_않는다() -> void:
	_modal._unhandled_key_input(_key(KeyBindings.TOGGLE_JOURNAL))
	assert_false(_modal.visible)


func test_열려_있을_때_상태나_소지품을_열면_기록이_닫힌다() -> void:
	_enable()
	var status_root := Node.new()
	var inventory := InventoryEntry.create(_main)
	_notify_ready(inventory)
	InventoryEntry.wire(inventory, _main, _state, _translator, _record,
		func(_key_name: String, _params: Dictionary) -> void: pass)
	# 소지품과 기록이 서로 닫는 것은 조립 지점(`boot.gd`)이 잇는다
	inventory.open_changed.connect(func(open: bool) -> void: if open: _modal.close())
	var status := StatusEntry.create(status_root)
	_notify_ready(status)
	StatusEntry.wire(status, _main, _state, _translator, _record, inventory, _modal)
	status.set_gate(true)
	_modal.open()
	status._unhandled_key_input(_key(KeyBindings.TOGGLE_STATUS))
	assert_true(status.visible, "기록이 열려 있어도 C 는 상태로 넘어간다")
	assert_false(_modal.visible)
	assert_false(_room_keys(), "상태가 열려 있는 동안 뒤 화면 키를 막는다")
	status.close()
	_modal.open()
	inventory.open()
	assert_false(_modal.visible, "소지품을 열면 기록이 닫힌다")
	status_root.free()


func test_탐험_화면이_가려져_있으면_열리지_않는다() -> void:
	_enable()
	_modal.set_gate(false)
	_button().pressed.emit()
	assert_false(_modal.visible)
	_modal.set_gate(true)
	_modal.open()
	_modal.set_gate(false)
	assert_false(_modal.visible, "탐험 화면이 가려지면 닫힌다")
	assert_true(_room_keys())


func test_창은_상태_모달과_같은_크기로_가운데에_놓인다() -> void:
	_modal.size = Vector2(1280, 720)
	_modal._fit()
	var frame := _modal.get_node("%Frame") as Control
	assert_eq(frame.size.x, minf(1280 * StatusScreen.FILL, StatusScreen.MAX_SIZE.x))
	assert_eq(frame.position, ((_modal.size - frame.size) / 2.0).floor())
	_modal.size = Vector2(800, 600)
	_modal._fit()
	assert_true(frame.size.x <= 800 and frame.size.y <= 600, "작은 화면 안에 들어간다")


func test_진행_중_탭은_제목_요약_단계_문구_시작일을_그린다() -> void:
	_enable()
	_modal.open()
	var rows := _rows()
	assert_eq(rows.size(), 2)
	assert_eq(_texts(rows[0]), ["시드는 밭", "14일째", "낯선 쇳조각.", "▸ 상인 노인에게 보인다."])
	assert_eq(_texts(rows[1]), ["쓰레기장의 틈", "12일째", "틈."],
		"번역하지 못한 단계 키는 줄을 그리지 않는다")
	assert_false((_modal.get_node("%JournalEmpty") as Label).visible)


func test_끝난_일_탭은_완료일과_최종_단계_실패는_그만둔_일() -> void:
	_enable()
	_modal.open()
	_modal.select_tab(JournalModel.TAB_DONE)
	assert_true((_modal.get_node("%DoneTab") as Button).button_pressed)
	assert_false((_modal.get_node("%ActiveTab") as Button).button_pressed, "눌린 탭은 하나")
	var rows := _rows()
	assert_eq(rows.size(), 2)
	assert_eq(_texts(rows[0]), ["기본 장비", "3일째", "정수.", "▸ 건넸다."])
	assert_eq(_texts(rows[1])[0], "원정의 증언")
	assert_eq(_texts(rows[1])[1], "그만둔 일")
	assert_eq(_texts(rows[1])[2], "2일째")


func test_빈_탭은_빈_상태_문구를_보인다() -> void:
	_state.apply_welcome({"features": [Protocol.FEATURE_JOURNAL]})
	_state.apply_quest_log({"type": "quest_log", "quests": []})
	_modal.open()
	var empty := _modal.get_node("%JournalEmpty") as Label
	assert_true(empty.visible)
	assert_eq(empty.text, _translator.t("ui.journal.empty.active"))
	_modal.select_tab(JournalModel.TAB_DONE)
	assert_eq(empty.text, _translator.t("ui.journal.empty.done"))


func test_열려_있을_때_알림이_오면_다시_요청한다() -> void:
	_enable()
	_state.apply_event({"type": "event", "category": "system",
		"message": {"key": "system.quest.started", "params": {"quest": _msg("quest.ch1_failing_fields.title")}}})
	assert_eq(_actions, [], "닫혀 있으면 묻지 않는다")
	_modal.open()
	_actions.clear()
	_state.apply_event({"type": "event", "category": "system",
		"message": {"key": "system.quest.completed", "params": {"quest": _msg("quest.ch1_failing_fields.title")}}})
	assert_eq(_actions, [["request_quests", "", {}]])


func test_알림_문장은_퀘스트_제목을_넣어_서술형으로_보인다() -> void:
	var line := _translator.render({"key": "system.quest.started",
		"params": {"quest": _msg("quest.ch1_failing_fields.title")}})
	assert_eq(line, "새 일을 맡는다: 시드는 밭")
	line = _translator.render({"key": "system.quest.completed",
		"params": {"quest": _msg("quest.ch1_failing_fields.title")}})
	assert_eq(line, "일을 마친다: 시드는 밭")


func test_Esc_와_닫기_버튼으로_닫는다() -> void:
	_enable()
	_modal.open()
	assert_true(_modal.handle_escape())
	assert_false(_modal.visible)
	assert_false(_modal.handle_escape(), "닫혀 있으면 Esc 를 넘긴다")
	_modal.open()
	(_modal.get_node("%JournalClose") as Button).pressed.emit()
	assert_false(_modal.visible)


func test_대화가_오거나_전투가_시작되면_닫는다() -> void:
	_enable()
	_modal.open()
	_state.apply_dialogue(TranscriptCase.dialogue("9c4e1a55-0000-0000-0000-000000000007", "Psst."))
	assert_false(_modal.visible, "대화")
	_modal.open()
	_state.combat = {"combat_id": "c1", "is_over": false}
	_state.combat_changed.emit()
	assert_false(_modal.visible, "전투")


func test_J_키가_등록되어_있다() -> void:
	assert_true(InputMap.has_action(KeyBindings.TOGGLE_JOURNAL))
	var event := InputEventKey.new()
	event.physical_keycode = KEY_J
	event.pressed = true
	assert_true(event.is_action_pressed(KeyBindings.TOGGLE_JOURNAL))


func test_영어로_바꾸면_다시_그린다() -> void:
	_enable()
	_modal.open()
	_translator.set_locale("en")
	assert_eq(_button().text, "Journal")
	assert_eq(_texts(_rows()[0]), ["Failing Fields", "Day 14", "A shard.", "▸ Show it."])
