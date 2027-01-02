extends TestCase

## 작별 선택지는 줄이 없고 [대화 끝내기]가 대신 보낸다(`DialogueEnd`). 작별에 한마디 하는 NPC, 거절과 무응답,
## Enter 와 패드, 연달아 누르기.

const KeysCase := preload("res://tests/cases/test_dialogue_keys.gd")
const CaptureChoice := preload("res://tools/capture/capture_choice.gd")
const BYE := {"index": 9, "text": {"en": "Farewell.", "ko": "이만 가겠소."}, "farewell": true}
const COMMON := {"index": 2, "text": {"key": "npc.dialogue.farewell", "params": {}}}

var _keys: KeysCase = null
var _modal: DialogueModal = null


func before_each() -> void:
	if _keys != null:
		_keys._free_all()
	_keys = KeysCase.new()
	_keys.before_each()
	_modal = _keys._modal


static func _ask(index: int, text: String) -> Dictionary:
	return {"index": index, "text": {"en": text, "ko": text}}


func _end() -> Button:
	return _modal.get_node("%DialogueEnd")


func _texts() -> Array:
	return _keys._buttons().map(func(button: Button) -> String: return button.text)


func _verbs() -> Array:
	return _keys._connection.sent.map(func(payload: Dictionary) -> String: return Protocol.as_string(payload.get("verb")))


func _last_seq() -> int:
	return Protocol.as_int(Protocol.as_dict(_keys._connection.sent.back()).get("seq"))


func _said() -> Array:
	return _modal.transcript().lines.map(func(line: Dictionary) -> String: return _keys._translator.text_of(line.get("text")))


func test_작별은_줄이_없고_번호는_1부터_이어진다() -> void:
	_keys._talk([_ask(4, "가"), BYE, _ask(7, "나중에 하겠습니다.")])
	assert_eq(_texts(), ["1  가", "2  나중에 하겠습니다."], "거절하는 답은 남는다")
	_keys._press(KEY_3)
	assert_eq(_verbs(), [])
	_keys._press(KEY_2)
	assert_eq(_keys._sent_choices(), [7] as Array[int])


func test_끝내기는_작별을_보내고_작별이_없으면_dialogue_end_다() -> void:
	_keys._talk([_ask(4, "가"), BYE])
	_end().pressed.emit()
	assert_eq(_keys._sent_choices(), [9] as Array[int])
	_end().pressed.emit()
	_keys._press(KEY_1)
	assert_eq(_verbs().size(), 1, "답을 기다리는 동안은 보내지 않는다")
	_keys._talk([], {"is_active": false})
	assert_false(_modal.is_open())
	_keys._connection.sent.clear()
	_keys._talk([_ask(4, "가")])
	_end().pressed.emit()
	assert_eq(_verbs(), ["dialogue_end"])


func test_작별에_답하는_NPC_는_한마디가_보인_뒤_한_번_더_끝낸다() -> void:
	_keys._talk([_ask(4, "가"), BYE])
	_end().pressed.emit()
	_keys._talk([COMMON], {"lines": [{"en": "Mind the road.", "ko": "길 조심하오."}]})
	assert_true(_modal.is_open())
	assert_eq(_said().slice(-2), ["이만 가겠소.", "길 조심하오."])
	assert_eq(_texts(), [])
	assert_true((_modal.get_node("%NoChoices") as Label).visible)
	# 두 번 누른 끝내기가 한마디를 지나치지 않는다
	_keys.tick_ms = 0
	_modal._topics.lock()
	_end().pressed.emit()
	assert_eq(_keys._sent_choices(), [9] as Array[int])
	_keys._clock[0] += DialogueTopics.LOCK_MS
	_end().pressed.emit()
	assert_eq(_keys._sent_choices(), [9, 2] as Array[int])


func test_작별이_거절되거나_답이_없으면_다음은_dialogue_end_다() -> void:
	for fail: Callable in [
			func(seq: int) -> void: _modal._on_request_rejected(seq, {"reason_code": "WRONG_STATE"}),
			func(seq: int) -> void: _modal._on_request_timed_out(seq, "")]:
		_keys._talk([_ask(4, "가"), BYE])
		_keys._connection.sent.clear()
		_end().pressed.emit()
		fail.call(_last_seq())
		assert_true(_modal.transcript().choices_enabled(), "선택지가 되살아난다")
		_end().pressed.emit()
		assert_eq(_verbs(), ["dialogue_choice", "dialogue_end"])


func test_다른_답을_기다리는_중에도_끝낼_수_있다() -> void:
	_keys._talk([_ask(4, "가"), BYE])
	_keys._press(KEY_1)
	_end().pressed.emit()
	assert_eq(_verbs(), ["dialogue_choice", "dialogue_end"])
	assert_eq(_keys._sent_choices(), [4] as Array[int])
	_modal._on_request_rejected(_last_seq(), {"reason_code": "WRONG_STATE"})
	assert_false(_modal.transcript().choices_enabled(), "고른 답은 그대로 기다린다")


func test_고를_것이_없으면_Enter_로_한_번만_끝낸다() -> void:
	for focused: bool in [false, true]:
		_keys._talk([COMMON])
		_keys._connection.sent.clear()
		if focused:
			_keys._press(KEY_DOWN)
			assert_eq(_keys._root().gui_get_focus_owner(), _end(), "방향키는 [끝내기]로 간다")
		_keys._press(KEY_ENTER)
		assert_eq(_keys._sent_choices(), [2] as Array[int], "포커스 %s" % focused)
		assert_false(KeyBindings.is_typing(_keys._root()), "말하기를 열지 않는다")
	# 작별도 없는 화면
	_keys._talk([])
	_keys._root().gui_release_focus()
	_keys._connection.sent.clear()
	_keys._press(KEY_ENTER)
	_keys._press(KEY_ENTER)
	assert_eq(_verbs(), ["dialogue_end"])


func test_이름을_적는_화면은_Enter_로_끝나지_않는다() -> void:
	_keys._talk([COMMON], {"input": {"kind": "display_name", "max_length": 20}})
	_keys._root().gui_release_focus()
	_keys._press(KEY_ENTER)
	assert_eq(_verbs(), [])
	assert_false((_modal.get_node("%NoChoices") as Label).visible)


func test_패드는_끝내기에_포커스를_받아_A_로_끝낸다() -> void:
	_keys._talk([COMMON])
	PadInput.using_pad = true
	assert_true(_modal.focus_first_choice(), "`MainPad` 가 포커스가 없을 때 부른다")
	assert_eq(_keys._root().gui_get_focus_owner(), _end())
	for down: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = JOY_BUTTON_A
		event.pressed = down
		_keys._root().push_input(event)
	assert_eq(_keys._sent_choices(), [2] as Array[int])
	PadInput.using_pad = false
	_keys._free_all()


func test_녹화_도구는_서버_순번의_선택지를_화면의_줄에서_찾는다() -> void:
	var group := {"topics": [{"id": "t", "text": {"en": "T", "ko": "주제"}}]}
	var choices: Array = [BYE] + range(6).map(func(i: int) -> Dictionary:
		return _ask(i + 1, "답%d" % i).merged({"topic": "t"} if i < 3 else {}))
	_keys._talk(choices, group)
	assert_eq(CaptureChoice.spot(_modal._topics, choices, 0), {"node": "DialogueEnd"})
	assert_eq(CaptureChoice.spot(_modal._topics, choices, 4), {"choice": 1})
	assert_eq(CaptureChoice.spot(_modal._topics, choices, 2), {"choice": 4, "first": true}, "주제를 먼저 연다")
	_keys._press(KEY_4)
	assert_eq(CaptureChoice.spot(_modal._topics, choices, 2), {"choice": 2})
	assert_eq(CaptureChoice.spot(_modal._topics, choices, 4), {"choice": 4, "first": true}, "뒤로 먼저 나간다")
