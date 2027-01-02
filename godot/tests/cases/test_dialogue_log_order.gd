extends TestCase

## 대화를 마친 뒤 기록 창의 줄 순서와, 방에 있는 동안 바뀐 낮밤(item 271).
##
## 닫힌 뒤의 순서는 대사, 대화하는 동안 온 줄, "대화를 마칩니다" 다.

const ExploreCase := preload("res://tests/cases/test_explore_layout.gd")
const TranscriptCase := preload("res://tests/cases/test_dialogue_transcript.gd")

var _explore: ExploreCase = null
var _log: EventLog = null


func before_each() -> void:
	if _explore == null:
		_explore = ExploreCase.new()
	_explore.before_each()
	_explore._enter_room(["room_cells"])
	_log = _explore._main.get_node("%EventLog") as EventLog
	_log.clear()


func _view(log: EventLog) -> RichTextLabel:
	return log.get_node("%LogView") as RichTextLabel


## 본문의 줄들. 이어 그린 본문이 처음부터 그린 본문과 같은지도 본다
func _lines() -> Array[String]:
	var shown := _view(_log).get_parsed_text()
	_log._render()
	assert_eq(shown, _view(_log).get_parsed_text(), "다시 그린 본문")
	var lines: Array[String] = []
	lines.assign(Array(shown.split("\n")))
	return lines


func _open(id: String = TranscriptCase.FIRST, line: String = "어서 오게.") -> void:
	var payload := TranscriptCase.dialogue(id, line, TranscriptCase.two_choices())
	payload["type"] = "dialogue"
	_explore._send(payload)


func _close() -> void:
	_explore._send(_explore._dialogue([], false))


func _event(key: String, params: Dictionary = {}, category: String = "item") -> void:
	_explore._send({"type": "event", "category": category, "message": {"key": key, "params": params}})


func test_끝내기로_닫으면_대사_받은_것_마칩니다_순서다() -> void:
	_event("ui.rejection.WRONG_STATE")
	_open()
	_event("obj.get.success", {"name": "빵"})
	assert_contains(_view(_log).get_parsed_text(), "빵", "열려 있는 동안 바로 보인다")
	_explore._modal()._topics.now_ms = func() -> int: return Time.get_ticks_msec() + DialogueTopics.LOCK_MS
	_explore._modal()._send_end()
	_event("obj.get.success", {"name": "사과"})
	_close()
	var lines := _lines()
	assert_eq(lines.size(), 5, str(lines))
	assert_contains(lines[1], "어서 오게.")
	assert_contains(lines[2], "빵")
	assert_contains(lines[3], "사과")
	assert_eq(lines[4], "밀수꾼과의 대화를 마칩니다.")


func test_작별_선택지로_끝내도_끝에_마칩니다가_남는다() -> void:
	_explore._send(_explore._dialogue([{"index": 9, "text": {"ko": "이만 가겠소."}, "farewell": true}]))
	_explore._modal()._topics.now_ms = func() -> int: return Time.get_ticks_msec() + DialogueTopics.LOCK_MS
	_explore._modal()._send_end()
	assert_eq(Protocol.as_dict(_explore._connection.sent.back()).get("verb"), "dialogue_choice")
	_event("obj.get.success", {"name": "빵"})
	_close()
	var lines := _lines()
	assert_eq(lines.size(), 3, str(lines))
	assert_contains(lines[1], "빵")
	assert_eq(lines[2], "밀수꾼과의 대화를 마칩니다.")


func test_선택지나_서버가_닫으면_마칩니다_없이_대사_다음에_온_줄이다() -> void:
	_open()
	_explore._modal().choose(1)
	_event("obj.get.success", {"name": "빵"})
	_close()
	var lines := _lines()
	assert_eq(lines.size(), 3, str(lines))
	assert_contains(lines[0], "어서 오게.")
	assert_contains(lines[1], "보여줘.")
	assert_contains(lines[2], "빵")


func test_다른_사람과의_대화로_바뀌면_대화마다_따로_묶는다() -> void:
	_open()
	_event("obj.get.success", {"name": "빵"})
	_open(TranscriptCase.SECOND, "또 뵙네요.")
	_event("obj.get.success", {"name": "사과"})
	_close()
	var lines := _lines()
	assert_eq(lines.size(), 4, str(lines))
	assert_contains(lines[0], "어서 오게.")
	assert_contains(lines[1], "빵")
	assert_contains(lines[2], "또 뵙네요.")
	assert_contains(lines[3], "사과")


func test_같은_대화의_다음_응답은_자리를_옮기지_않는다() -> void:
	_open()
	_event("obj.get.success", {"name": "빵"})
	_open(TranscriptCase.FIRST, "더 볼 텐가?")
	_close()
	var lines := _lines()
	assert_contains(lines[1], "더 볼 텐가?")
	assert_contains(lines[2], "빵")


func test_대화_탭도_순서가_맞는다() -> void:
	_log.select_filter(EventLog.CHANNEL_CHAT)
	_open()
	_explore._send({"type": "chat", "channel": "room", "from": {"display_name": "길손"}, "message": "안녕"})
	_event("obj.get.success", {"name": "빵"})
	_close()
	var lines := _lines()
	assert_eq(lines.size(), 2, str(lines))
	assert_contains(lines[0], "어서 오게.")
	assert_contains(lines[1], "안녕")


func test_대화_중에_상한을_넘겨도_순서와_수가_맞는다() -> void:
	for i: int in EventLog.LIMIT - 2:
		_log.add_text("system", {"ko": "앞 %d" % i})
	_open()
	for i: int in 10:
		_log.add_text("system", {"ko": "동안 %d" % i})
	_close()
	var lines := _lines()
	assert_eq(_log.entry_count(), EventLog.LIMIT)
	assert_contains(lines[EventLog.LIMIT - 11], "어서 오게.")
	assert_eq(lines[EventLog.LIMIT - 12], "앞 %d" % (EventLog.LIMIT - 3))
	assert_eq(lines[EventLog.LIMIT - 1], "동안 9")
	# 대화하는 동안 온 줄만으로 상한을 채워도 끝 줄이 남는다
	_open()
	for i: int in EventLog.LIMIT + 5:
		_log.add_text("system", {"ko": "많이 %d" % i})
	_close()
	assert_eq(_log.entry_count(), EventLog.LIMIT)
	assert_eq(_lines()[EventLog.LIMIT - 1], "많이 %d" % (EventLog.LIMIT + 4))


func test_방에_있는_동안_낮밤이_바뀌면_미니맵과_바닥이_따라간다() -> void:
	var minimap := _explore._main.get_node("%Minimap") as Minimap
	var time := minimap.get_node("%TimeLabel") as Label
	var state := _explore._state
	_event("time.dusk", {}, "system")
	assert_eq(state.time_of_day, "night")
	assert_eq(time.text, _explore._translator.t("ui.room.time.night"))
	_event("time.dawn", {}, "system")
	assert_eq(state.time_of_day, "day")
	assert_eq(time.text, _explore._translator.t("ui.room.time.day"))


func test_방_정보가_없을_때_낮밤_알림이_와도_화면을_바꾸지_않는다() -> void:
	_explore.before_each()
	var time := _explore._main.get_node("%Minimap").get_node("%TimeLabel") as Label
	var before := time.text
	_event("time.dusk", {}, "system")
	assert_eq(time.text, before)
