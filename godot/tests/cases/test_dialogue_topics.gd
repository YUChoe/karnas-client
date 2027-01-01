extends TestCase

## 선택지를 주제로 묶기(item 308): 묶는 기준, 줄의 차례, 줄과 서버 `index` 의 짝, 머물기와 돌아가기, 조작.

const KeysCase := preload("res://tests/cases/test_dialogue_keys.gd")

const CHAPEL := "chapel"
const ESSENCE := "essence"

var _keys: KeysCase = null
var _modal: DialogueModal = null


func before_each() -> void:
	PadInput.using_pad = false
	if _keys != null:
		_keys._free_all()
	_keys = KeysCase.new()
	_keys.before_each()
	_modal = _keys._modal


static func _choice(index: int, text: String, extra: Dictionary = {}) -> Dictionary:
	return {"index": index, "text": {"en": text, "ko": text}}.merged(extra)


static func _topics(ids: Array = [CHAPEL, ESSENCE]) -> Dictionary:
	return {"topics": ids.map(func(id: String) -> Dictionary: return {"id": id, "text": {"en": id, "ko": id}})}


## 의뢰 둘, 예배당 셋, 정수 둘, 작별 하나(가운데 번호). 서버 순서로 여덟이다
static func _eight() -> Array:
	return [
		_choice(1, "예1", {"topic": CHAPEL}), _choice(2, "예2", {"topic": CHAPEL}), _choice(3, "예3", {"topic": CHAPEL}),
		_choice(4, "작별", {"farewell": true}), _choice(5, "의뢰1"), _choice(7, "의뢰2"),
		_choice(10, "정1", {"topic": ESSENCE}), _choice(11, "정2", {"topic": ESSENCE}),
	]


func _texts() -> Array[String]:
	var out: Array[String] = []
	for button: Button in _keys._buttons():
		out.append(button.text)
	return out


const FIRST: Array[String] = ["1  의뢰1", "2  의뢰2", "3  chapel (3) ▸", "4  essence (2) ▸", "5  작별"]
const OPENED: Array[String] = ["1  예1", "2  예2", "3  예3", "0  뒤로"]


func _title() -> String:
	return (_modal.get_node("%TopicLabel") as Label).text


# 묶는 기준과 차례

func test_일곱부터_묶고_첫_화면은_묶지_않은_답_주제_작별_순이다() -> void:
	_keys._talk(_eight(), _topics())
	assert_eq(_texts(), FIRST)
	var six := _eight().slice(0, 6)
	_keys._talk(six, _topics().merged({"dialogue_id": "other"}))
	assert_eq(_texts(), ["1  예1", "2  예2", "3  예3", "4  의뢰1", "5  의뢰2", "6  작별"] as Array[String], "여섯이면 묶지 않는다")


func test_주제가_오지_않는_옛_서버의_대화는_묶지_않는다() -> void:
	var plain := range(11).map(func(i: int) -> Dictionary: return _choice(i + 1, "답%d" % i))
	plain.append({"index": 12, "text": {"key": "npc.dialogue.farewell", "params": {}}})
	_keys._talk(plain)
	assert_eq(_texts().size(), 12)
	assert_eq(_texts()[10], "11  답10")
	assert_eq(_texts()[11], "12  " + _keys._translator.t("npc.dialogue.farewell"))
	_keys._talk(_eight(), {"dialogue_id": "named", "topics": null})
	assert_eq(_texts().size(), 8, "이름이 오지 않은 주제는 묶지 않는다")


func test_질문이_하나뿐인_주제는_그_질문을_바로_보인다() -> void:
	var choices := _eight()
	choices.remove_at(7)
	_keys._talk(choices, _topics())
	assert_eq(_texts(), ["1  의뢰1", "2  의뢰2", "3  정1", "4  chapel (3) ▸", "5  작별"] as Array[String])


func test_한_번_묶은_대화는_줄어도_묶고_새_대화는_새로_센다() -> void:
	_keys._talk(_eight(), _topics())
	_keys._talk(_eight().slice(0, 5), _topics())
	assert_eq(_texts(), ["1  의뢰1", "2  chapel (3) ▸", "3  작별"] as Array[String])
	_keys._talk(_eight().slice(0, 5), _topics().merged({"dialogue_id": "other"}))
	assert_eq(_texts().size(), 5)


func test_작별은_표시나_공용_키로_가린다() -> void:
	assert_true(DialogueTopics.is_farewell({"index": 1, "farewell": true}))
	assert_true(DialogueTopics.is_farewell({"index": 1, "text": {"key": "npc.dialogue.farewell", "params": {}}}))
	assert_false(DialogueTopics.is_farewell({"index": 1, "text": {"key": "npc.x.intro.choice.4", "params": {}}}))
	assert_false(DialogueTopics.is_farewell(_choice(1, "안녕히.")))


# 여닫기와 보내는 값

func test_숫자로_주제를_열고_질문은_원래_index_를_보낸다() -> void:
	_keys._talk(_eight(), _topics())
	_keys._press(KEY_3)
	assert_eq(_texts(), OPENED)
	assert_eq(_title(), CHAPEL)
	assert_eq(_keys._connection.sent.size(), 0, "여는 것은 보내지 않는다")
	_keys._press(KEY_2)
	assert_eq(_keys._sent_choices(), [2] as Array[int])
	_keys._talk(_eight(), _topics())
	assert_eq(_texts(), OPENED, "대답을 들은 뒤에도 머문다")


func test_첫_화면의_줄도_원래_index_를_보낸다() -> void:
	for pair: Array in [[KEY_1, 5], [KEY_2, 7], [KEY_5, 4]]:
		_keys._talk(_eight(), _topics())
		_keys._connection.sent.clear()
		var key: Key = pair[0]
		_keys._press(key)
		assert_eq(_keys._sent_choices(), [pair[1]], str(pair))


func test_영과_백스페이스와_Esc_와_뒤로_줄이_주제를_닫는다() -> void:
	_keys._talk(_eight(), _topics())
	var main := _keys._main
	for way: Callable in [_keys._press.bind(KEY_0), _keys._press.bind(KEY_KP_0), _keys._press.bind(KEY_BACKSPACE),
			main.handle_escape, func() -> void: _keys._buttons()[3].pressed.emit()]:
		_keys._press(KEY_3)
		assert_eq(_texts(), OPENED)
		way.call()
		assert_eq(_texts(), FIRST, str(way))
		assert_eq(_title(), "")
		assert_eq(_keys._focused(), 3, "그 주제의 줄로 돌아온다")
	assert_eq(_keys._connection.sent.size(), 0)
	# 첫 화면에서는 0 이 아무것도 하지 않고 Esc 는 끝내기 확인이다
	_keys._press(KEY_0)
	assert_eq(_texts(), FIRST)
	assert_true(main.handle_escape())
	assert_eq((_modal.get_node("%DialogueEnd") as Button).text, _keys._translator.t("ui.dialogue.end_confirm"))


func test_방향키와_Enter_로_열고_마지막_줄에서_돌아간다() -> void:
	_keys._talk(_eight(), _topics())
	for i: int in 3:
		_keys._press(KEY_DOWN)
	_keys._press(KEY_ENTER)
	assert_eq(_texts(), OPENED)
	assert_eq(_keys._focused(), 1, "첫 질문")
	for i: int in 5:
		_keys._press(KEY_DOWN)
	assert_eq(_keys._focused(), 4)
	_keys._press(KEY_ENTER)
	assert_eq(_texts(), FIRST)
	assert_eq(_keys._focused(), 3)


func test_의뢰_답이_새로_생기거나_주제가_없어지면_첫_화면으로_돌아간다() -> void:
	_keys._talk(_eight(), _topics())
	_keys._press(KEY_3)
	_keys._talk(_eight() + [_choice(8, "새 의뢰")], _topics())
	assert_eq(_texts()[2], "3  새 의뢰")
	_keys._press(KEY_4)
	assert_eq(_texts(), OPENED)
	_keys._talk(_eight(), _topics())
	assert_eq(_texts(), OPENED, "답이 없어지는 것은 괜찮다")
	_keys._talk(_eight() + [_choice(8, "새 의뢰")], _topics())
	assert_eq(_texts(), OPENED, "이미 본 답이 다시 나오는 것도 괜찮다")
	_keys._talk(_eight().slice(3), _topics())
	assert_eq(_texts(), ["1  의뢰1", "2  의뢰2", "3  essence (2) ▸", "4  작별"] as Array[String])


func test_언어를_바꾸거나_거절되어도_연_주제에_머문다() -> void:
	_keys._talk(_eight(), _topics())
	_keys._press(KEY_3)
	_keys._translator.set_locale("en")
	assert_eq(_texts()[3], "0  Back")
	_keys._translator.set_locale("ko")
	_keys._press(KEY_1)
	_modal._transcript.reject(null)
	_modal._render()
	assert_eq(_texts(), OPENED)


func test_화면이_바뀐_직후의_숫자와_누르기는_받지_않는다() -> void:
	_keys._talk(_eight(), _topics())
	_keys.tick_ms = 0
	_keys._clock[0] += DialogueTopics.LOCK_MS
	_keys._press(KEY_3)
	assert_eq(_texts(), OPENED)
	_keys._press(KEY_3)
	_keys._press(KEY_0)
	_keys._buttons()[1].pressed.emit()
	assert_eq(_texts(), OPENED)
	assert_eq(_keys._connection.sent.size(), 0)
	_keys._clock[0] += DialogueTopics.LOCK_MS
	_keys._press(KEY_3)
	assert_eq(_keys._sent_choices(), [3] as Array[int])


func test_응답을_기다리는_동안_주제를_열지_않는다() -> void:
	_keys._talk(_eight(), _topics())
	_keys._press(KEY_1)
	_keys._press(KEY_3)
	assert_eq(_texts(), FIRST)
	assert_eq(_keys._sent_choices().size(), 1)


func test_이미_물은_질문은_주제_안에서도_흐리다() -> void:
	_keys._talk(_eight(), _topics())
	_keys._press(KEY_3)
	_keys._press(KEY_2)
	_keys._talk(_eight(), _topics())
	var colours := _keys._buttons().map(func(button: Button) -> Color: return button.get_theme_color("font_color"))
	assert_eq(colours[1], DialogueChoices.ASKED)
	assert_ne(colours[0], DialogueChoices.ASKED)


func test_창이_가려졌다_돌아와도_연_주제와_줄이_그대로다() -> void:
	var window := _keys._windows()[0]
	_keys._talk(_eight(), _topics())
	_keys._press(KEY_3)
	_keys._buttons()[1].grab_focus()
	window.call("open")
	_keys._press(KEY_0)
	window.call("close")
	assert_eq(_texts(), OPENED)
	assert_eq(_keys._focused(), 2)
