extends TestCase

## 대화 창의 자리(item 308): 로그까지 덮는 아래 창, 온전한 줄, 다른 창이 열렸을 때, 소식 줄, 이미 고른 답.

const MAIN_SCENE := preload("res://scenes/main/main.tscn")
const KeysCase := preload("res://tests/cases/test_dialogue_keys.gd")

var _keys: KeysCase = null
var _modal: DialogueModal = null
var _main: MainScreen = null


## 화면을 트리에 붙이고 키와 메시지를 넣는 일은 키 시험의 것을 쓴다
func before_each() -> void:
	if _keys != null:
		_keys._free_all()
	_keys = KeysCase.new()
	_keys.before_each()
	_modal = _keys._modal
	_main = _keys._main


func _frame() -> Control:
	return _modal.get_node("Frame") as Control


func _questions(count: int) -> Array:
	return range(count).map(func(i: int) -> Dictionary: return {"index": i + 1, "text": {"en": "Q%d" % i, "ko": "질문 %d" % i}})


## 대사 칸의 높이를 셈해 줄 높이로 나눈 나머지가 없는지 본다
func _rows() -> float:
	var frame := _frame()
	var box: Control = _modal.get_node("Frame/Margin/Row/Box")
	var row: Control = _modal.get_node("Frame/Margin/Row")
	var lines: Control = _modal.get_node("%DialogueLines")
	return (frame.size.y - frame.get_combined_minimum_size().y + row.get_combined_minimum_size().y
		- box.get_combined_minimum_size().y + lines.get_combined_minimum_size().y) / _modal.row_height()


# 자리를 정하는 규칙

func test_윗변은_몸_가운데에서_떨어지고_아랫변은_로그를_따른다() -> void:
	var area := Rect2(24, 70, 1232, 444)
	var rect := DialogueLayout.frame_rect(area, 658.0, 60.0, 20.0)
	assert_eq(rect.end, Vector2(1256, 658))
	assert_true(rect.position.y >= area.get_center().y + DialogueLayout.CLEAR, str(rect))
	assert_eq(fposmod(rect.size.y - 60.0, 20.0), 0.0, "온전한 줄")
	assert_eq(DialogueLayout.frame_rect(area, 618.0, 60.0, 20.0).end.y, 618.0)


func test_자리가_모자라면_높이를_먼저_지킨다() -> void:
	for bottom: float in [380.0, 500.0, 594.0]:
		for fixed: float in [55.0, 61.0, 88.5]:
			var rect := DialogueLayout.frame_rect(Rect2(0, 70, 1232, 444), bottom, fixed, 20.0)
			assert_true(rect.size.y >= DialogueLayout.MIN_HEIGHT, "%s %s: %s" % [bottom, fixed, rect])
			assert_true(rect.size.y < DialogueLayout.MIN_HEIGHT + 20.0 or rect.position.y >= 292.0 + DialogueLayout.CLEAR, str(rect))
			assert_true(is_zero_approx(fposmod(rect.size.y - fixed + 0.001, 20.0) - 0.001), str(rect))


func test_창은_가운데_영역의_폭으로_로그를_덮고_말하기_줄은_덮지_않는다() -> void:
	var log: Control = _main.get_node("%EventLog")
	var area: Control = _main.get_node("%MainArea")
	for choices: Array in [_questions(0), _questions(2), _questions(30), KeysCase._goods(40)]:
		_keys._talk(choices)
		var rect := _frame().get_global_rect()
		assert_eq(rect.end.y, log.get_global_rect().end.y, "%d" % choices.size())
		assert_eq(rect.size.x, area.size.x)
		assert_true(rect.position.y >= area.get_global_rect().get_center().y + DialogueLayout.CLEAR, str(rect))
		assert_true(absf(_rows() - roundf(_rows())) < 0.01, "%s 줄" % _rows())


func test_말하기_줄을_열고_감정_표현이_두_줄이_되어도_따라간다() -> void:
	_keys._talk(_questions(3))
	var log: EventLog = _main.get_node("%EventLog")
	var before := _frame().get_global_rect().end.y
	_main.open_speak()
	_keys._settle()
	var open := _frame().get_global_rect()
	assert_true(open.end.y < before, "말하기 줄만큼 올라간다")
	assert_eq(open.end.y, log.get_global_rect().end.y)
	assert_true(open.end.y <= (_main.get_node("%SocialBar") as Control).global_position.y)
	assert_true(absf(_rows() - roundf(_rows())) < 0.01)
	(_main.get_node("%SocialBar") as Control).custom_minimum_size.y = 62.0
	_keys._settle()
	assert_eq(_frame().get_global_rect().end.y, log.get_global_rect().end.y)
	assert_true(_frame().size.y >= DialogueLayout.MIN_HEIGHT)


func test_옛_서버의_목록형_화면에서도_같은_자리다() -> void:
	_keys._talk(_questions(3))
	var iso := _frame().get_global_rect()
	_keys._send({"type": "dialogue", "seq": null, "dialogue_id": KeysCase.DIALOGUE_ID, "is_active": false})
	(_main.get_node("%MainArea") as MainArea).set_iso(false)
	_keys._talk(_questions(3))
	assert_eq(_frame().get_global_rect(), iso)


func test_이름_입력칸은_대사_줄을_줄이고_창은_그대로다() -> void:
	_keys._talk(_questions(2))
	var size := _frame().size
	var rows := roundi(_rows())
	_keys._talk(_questions(2), {"input": {"kind": "display_name", "max_length": 12}})
	assert_true((_modal.get_node("%InputRow") as Control).visible)
	assert_true(roundi(_rows()) < rows)
	assert_true(absf(_rows() - roundf(_rows())) < 0.01)
	assert_true(absf(_frame().size.y - size.y) < _modal.row_height(), "한 줄이 안 되는 차이만 난다")


# 선택지 칸

func test_넘치는_목록은_온전한_줄까지만_보인다() -> void:
	var rows: Array[float] = [28.0, 28.0, 28.0, 28.0]
	assert_eq(DialogueChoices.whole_height(rows, 1.0, 100.0), 86.0)
	assert_eq(DialogueChoices.whole_height(rows, 1.0, 115.0), 115.0, "다 들어가면 그대로")
	assert_eq(DialogueChoices.whole_height(rows, 1.0, 20.0), 20.0, "한 줄도 안 들어가면 그대로")
	assert_eq(DialogueChoices.whole_height([28.0, 48.0, 28.0] as Array[float], 1.0, 90.0), 77.0, "두 줄짜리 답")
	assert_eq(DialogueChoices.row_step(rows, 1.0), 29.0)
	assert_eq(DialogueChoices.row_step([28.0, 48.0] as Array[float], 1.0), 1.0)
	assert_eq(DialogueChoices.row_step([] as Array[float], 1.0), 1.0)


func test_상점_목록은_어디까지_굴려도_줄이_잘리지_않는다() -> void:
	_keys._talk(KeysCase._goods(40))
	var scroll: ScrollContainer = _modal.get_node("%ChoiceScroll")
	_keys._sort(scroll)
	var bar := scroll.get_v_scroll_bar()
	assert_true(bar.max_value > bar.page, "넘치는 목록이다 %s %s" % [bar.max_value, bar.page])
	var view := scroll.get_global_rect()
	for at: float in [0.0, 50.0, 333.0, 99999.0]:
		bar.value = at
		_keys._sort(scroll)
		for button: Button in _keys._buttons():
			var rect := button.get_global_rect()
			var inside := minf(rect.end.y, view.end.y) - maxf(rect.position.y, view.position.y)
			assert_true(inside <= 1.0 or inside >= rect.size.y - 1.0, "%s: %s 가 %s 만 보인다" % [at, button.text, inside])


# 이미 고른 답

func _dimmed() -> Array[String]:
	var out: Array[String] = []
	for button: Button in _keys._buttons():
		if button.has_theme_color_override("font_color"):
			out.append(button.text)
	return out


func test_고른_답은_다시_나오면_흐리고_번호는_그대로다() -> void:
	_keys._talk(_questions(3))
	assert_eq(_dimmed(), [] as Array[String])
	_modal.choose(2)
	_keys._talk(_questions(3))
	assert_eq(_dimmed(), ["2  질문 1"] as Array[String])
	_keys._translator.set_locale("en")
	assert_eq(_dimmed(), ["2  Q1"] as Array[String], "언어를 바꿔도 같은 답")
	_keys._translator.set_locale("ko")
	_keys._talk(_questions(3), {"dialogue_id": "other"})
	assert_eq(_dimmed(), [] as Array[String], "새 대화")


func test_거절된_답과_상점_물건은_흐리게_하지_않는다() -> void:
	_keys._talk(_questions(3))
	_modal.choose(2)
	_modal._transcript.reject({"key": "ui.notice.request_timeout", "params": {"label": "x"}})
	_modal._render()
	assert_eq(_dimmed(), [] as Array[String])
	_keys._talk(KeysCase._goods())
	_modal.choose(2)
	_keys._talk(KeysCase._goods())
	assert_eq(_dimmed(), [] as Array[String])


# 다른 창이 열렸을 때

func test_다른_창이_열리면_숨고_닫히면_고르던_줄로_돌아온다() -> void:
	for window: Control in _keys._windows():
		_keys._talk(_questions(3))
		_keys._buttons()[1].grab_focus()
		var rect := _frame().get_global_rect()
		window.call("open")
		assert_false(_frame().is_visible_in_tree(), "%s: 숨는다" % window.name)
		assert_false((_modal.get_node("DialogueNews") as Control).is_visible_in_tree())
		assert_true(_modal.is_open(), "대화는 그대로 열려 있다")
		_keys._connection.sent.clear()
		_keys._press(KEY_2)
		assert_eq(_keys._sent_choices().size(), 0, "%s: 숨은 답을 고르지 않는다" % window.name)
		window.call("close")
		_keys._settle()
		assert_true(_frame().is_visible_in_tree())
		assert_eq(_frame().get_global_rect(), rect)
		assert_eq(_keys._focused(), 2, window.name)
		_keys._root().gui_release_focus()


func test_숨은_동안_대화가_끝나고_새로_와도_보인다() -> void:
	var windows := _keys._windows()
	_keys._talk(_questions(2))
	windows[0].call("open")
	_keys._send({"type": "dialogue", "seq": null, "dialogue_id": KeysCase.DIALOGUE_ID, "is_active": false})
	assert_false(_modal.is_open())
	_keys._talk(_questions(2), {"dialogue_id": "other"})
	assert_false(windows[0].visible, "새 대화가 오면 창을 닫는다")
	assert_true(_frame().is_visible_in_tree())


func test_누를_수_없는_지도와_목록은_대화하는_동안_흐리다() -> void:
	var corner: Control = _main.get_node("%MapCorner")
	_keys._talk(_questions(2))
	assert_true(is_equal_approx(corner.modulate.a, DialogueLayout.FADED))
	_keys._send({"type": "dialogue", "seq": null, "dialogue_id": KeysCase.DIALOGUE_ID, "is_active": false})
	assert_eq(corner.modulate.a, 1.0)


# 소식 줄

func _chat(text: String) -> void:
	_keys._send({"type": "chat", "channel": "room", "from": {"id": "x", "display_name": "세린"}, "message": text})


func test_대화하는_동안_온_줄만_마지막_셋을_보인다() -> void:
	_chat("앞의 말")
	_keys._talk(_questions(2))
	var news: DialogueNews = _modal.get_node("DialogueNews")
	assert_eq(news.shown_lines(), [] as Array[String])
	assert_true(news.is_visible_in_tree(), "단추는 남는다")
	for text: String in ["하나", "둘", "셋", "넷"]:
		_chat(text)
	var lines := news.shown_lines()
	assert_eq(lines.size(), DialogueNews.ROWS)
	assert_contains(lines[0], "둘")
	assert_contains(lines[2], "넷")
	_keys._send({"type": "dialogue", "seq": null, "dialogue_id": KeysCase.DIALOGUE_ID, "is_active": false})
	assert_false(news.is_visible_in_tree())
	_keys._talk(_questions(2), {"dialogue_id": "other"})
	assert_eq(news.shown_lines(), [] as Array[String], "새 대화에서 비운다")


func test_말하기_단추로_말하기_줄을_연다() -> void:
	_keys._talk(_questions(2))
	var news: DialogueNews = _modal.get_node("DialogueNews")
	var speak: Button = news.find_child("SpeakButton", true, false)
	assert_eq(speak.text, "말하기")
	assert_eq(speak.focus_mode, Control.FOCUS_NONE, "방향키로 가지 않는다")
	speak.pressed.emit()
	assert_true((_main.get_node("%ChatBar") as Control).visible)
	assert_true(KeyBindings.is_typing(_keys._root()))


# 게임패드

func test_오른쪽_스틱으로_대사를_굴려도_고르던_답은_그대로다() -> void:
	var long := range(60).map(func(i: int) -> Dictionary: return {"ko": "대사 %d" % i, "en": "Line %d" % i})
	_keys._talk(_questions(2), {"lines": long})
	_keys._buttons()[1].grab_focus()
	var lines: RichTextLabel = _modal.get_node("%DialogueLines")
	lines.get_content_height()
	var bar := lines.get_v_scroll_bar()
	bar.value = 0.0
	_modal.scroll_lines(45.0)
	assert_eq(bar.value, 45.0)
	assert_eq(_keys._focused(), 2)
