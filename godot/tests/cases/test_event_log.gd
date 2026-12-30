extends TestCase

## 기록 창은 새 줄만 덧붙이고 상한을 넘으면 맨 앞 항목만 지운다(item 271).
## 그렇게 이어 그린 본문이 처음부터 다시 그린 본문과 같은지 본다.

const LOG_SCENE := preload("res://scenes/main/event_log.tscn")
const LONG := "낡은 돌벽 틈으로 바람이 새어 들고 바닥에는 오래된 재가 얇게 깔려 있습니다. "

var _translator: TranslatorService = null
var _log: EventLog = null


func before_each() -> void:
	if _log != null:
		_log.free()
	_translator = TranslatorService.new()
	_translator.load_translations()
	_translator.set_locale("ko")
	_log = _new_log()


func _new_log() -> EventLog:
	var log: EventLog = LOG_SCENE.instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(log)
	log.size = Vector2(500, 200)
	log.bind(_translator)
	return log


func _view(log: EventLog) -> RichTextLabel:
	return log.get_node("%LogView") as RichTextLabel


## 채널과 모양이 다른 줄을 섞어 넣는다: 채팅(태그 글자), 접히는 긴 줄, 이모지, 여러 문단, 빈 줄, 전투
func _fill(log: EventLog, from: int, count: int) -> void:
	for i: int in range(from, from + count):
		match i % 7:
			0: log.add_chat({"from": {"display_name": "길손%d" % i, "name_color": "#ff8800"},
				"message": "[b]안녕[/b] [url]x[/url] [/color] %d" % i})
			1: log.add_text("room", {"ko": LONG.repeat(3) + str(i), "en": "Old ash lies on the floor. ".repeat(6) + str(i)})
			2: log.add_text("combat", {"ko": "🎲 굴림 %d\n  · 보너스 내역" % i, "en": "🎲 roll %d\n  · parts" % i})
			3: log.add_transcript([{"kind": "npc", "text": {"ko": "첫 문단 %d\n\n셋째 문단" % i, "en": "One %d\n\nThree" % i}}], "넬")
			4: log.add_event({"category": "system", "message": {"key": "ui.rejection.WRONG_STATE"}})
			5: log.add_text("party", {"ko": "파티 %d" % i, "en": "party %d" % i})
			6: log.add_text("combat", {"ko": "", "en": ""})


## 지금 본문이 같은 항목을 처음부터 그린 본문과 글자, 문단, 줄, 높이까지 같은가
func _assert_same_as_fresh(note: String) -> void:
	var fresh := _new_log()
	fresh._filter = _log._filter
	fresh._entries = _log._entries.duplicate()
	fresh._render()
	var mine := _view(_log)
	var other := _view(fresh)
	assert_true(mine.get_parsed_text() == other.get_parsed_text(), note + " 글자")
	assert_eq(mine.get_paragraph_count(), other.get_paragraph_count(), note + " 문단 수")
	assert_eq(mine.get_line_count(), other.get_line_count(), note + " 줄 수")
	assert_eq(mine.get_content_height(), other.get_content_height(), note + " 높이")
	var last := mine.get_line_count() - 1
	assert_eq(mine.get_line_offset(last), other.get_line_offset(last), note + " 끝 줄 자리")
	fresh.free()


func test_상한을_넘겨도_처음부터_그린_본문과_같다() -> void:
	for filter: String in EventLog.FILTERS:
		_log.clear()
		_log.select_filter(filter)
		_fill(_log, 0, EventLog.LIMIT + 60)
		assert_eq(_log.entry_count(), EventLog.LIMIT)
		_assert_same_as_fresh(filter)


func test_싸움_창도_같다() -> void:
	_log.set_fixed_filter("combat")
	_fill(_log, 0, EventLog.LIMIT + 60)
	_assert_same_as_fresh("combat")


func test_탭과_언어를_바꾸고_비운_뒤에도_같다() -> void:
	_fill(_log, 0, EventLog.LIMIT + 10)
	_log.select_filter(EventLog.CHANNEL_CHAT)
	_fill(_log, 1000, 20)
	_assert_same_as_fresh("탭")
	_translator.set_locale("en")
	_fill(_log, 2000, 20)
	_assert_same_as_fresh("언어")
	_log.clear()
	assert_eq(_view(_log).get_parsed_text(), "")
	_fill(_log, 3000, 20)
	_assert_same_as_fresh("비운 뒤")


func test_보이는_줄이_모두_지워지면_빈_본문에서_다시_시작한다() -> void:
	_log.select_filter(EventLog.CHANNEL_PARTY)
	_log.add_text("party", {"ko": "하나\n둘"})
	for i: int in EventLog.LIMIT:
		_log.add_text("combat", {"ko": str(i)})
	assert_eq(_view(_log).get_parsed_text(), "")
	_log.add_text("party", {"ko": "셋"})
	assert_eq(_view(_log).get_parsed_text(), "셋")
	_assert_same_as_fresh("다시 시작")


func test_숨은_동안은_그리지_않고_보일_때_한_번에_그린다() -> void:
	_fill(_log, 0, 10)
	var before := _view(_log).get_parsed_text()
	_log.visible = false
	_fill(_log, 10, EventLog.LIMIT)
	assert_true(_view(_log).get_parsed_text() == before, "숨은 동안 본문을 건드리지 않는다")
	_log.visible = true
	_assert_same_as_fresh("다시 보임")
	_fill(_log, 2000, 10)
	_assert_same_as_fresh("보인 뒤")


func test_채팅의_태그는_글자_그대로_보인다() -> void:
	var text := "[b]굵게[/b] [url=x]주소[/url] [/color][color=red]빨강"
	_log.add_chat({"from": {"display_name": "[i]길손", "name_color": "#ff8800"}, "message": text})
	_log.add_text("system", {"ko": "다음 줄"})
	var shown := _view(_log).get_parsed_text()
	assert_contains(shown, text)
	assert_contains(shown, "[i]길손")
	_assert_same_as_fresh("태그")


## 전투 기록 창: 넘친 기록이 온전한 줄만 보이고, 한 줄이 안 되는 나머지는 창이 줄어 없어진다
func test_넘친_기록은_창을_줄에_맞춘다() -> void:
	const ROOM := 130.0
	var panel := Control.new()
	var room: Control = _log.get_node("%LogRoom")
	_log.set_fixed_filter("combat")
	_log.trim_panel(panel)
	assert_eq(room.custom_minimum_size.y, EventLog.MIN_VIEW_HEIGHT, "최소 높이가 창을 떠받치지 않는다")
	room.size = Vector2(480, ROOM)
	_log.add_text("combat", {"ko": "한 줄"})
	_log._fit_now()
	assert_eq(panel.offset_top, 0.0, "넘치지 않으면 그대로")
	for i: int in 12:
		_log.add_text("combat", {"ko": "🎲 굴림 %d" % i})
	_log._fit_now()
	var view := _view(_log)
	var spare := panel.offset_top
	assert_true(spare > 0.0 and spare < view.get_line_offset(1), "나머지는 한 줄보다 작다: %s" % spare)
	var top := view.get_content_height() - (ROOM - spare)
	var tops := range(view.get_line_count()).map(func(line: int) -> float: return view.get_line_offset(line))
	assert_true(tops.has(top), "맨 윗줄이 온전하다")
	# 창이 줄어든 뒤 다시 재도 같다
	room.size = Vector2(480, ROOM - spare)
	_log._fit_now()
	assert_eq(panel.offset_top, spare)
	assert_eq(view.offset_top, 0.0, "맨 위에 빈 자리가 없다")
	panel.free()
