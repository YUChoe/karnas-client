extends TestCase

## 대화 창 대사 칸의 스크롤 자리(`DialogueScroll`). 짧은 응답은 맨 아래, 긴 응답은 그 응답의 첫 줄이 맨 위,
## 다시 그리거나 칸 크기가 바뀌어도 플레이어가 둔 자리를 지킨다.
##
## RichTextLabel 은 한 프레임 뒤에야 줄을 재므로(이 러너는 프레임을 돌리지 않는다) 줄마다 높이를 정한 가짜
## 칸으로 잰다. 줄바꿈한 줄은 높이가 여러 줄 몫이다.

const ROW := 23.0
const PAGE := 120.0
const MODAL_SCENE := preload("res://scenes/dialogue/dialogue_modal.tscn")


## 문단마다 높이를 정한 대사 칸
class FakeView:
	extends DialogueScroll.View

	var heights: Array[float] = []
	var view_page := PAGE
	var scroll := 0.0

	func paragraph_count() -> int:
		return heights.size()

	func paragraph_offset(paragraph: int) -> float:
		var y := 0.0
		for i: int in mini(paragraph, heights.size()):
			y += heights[i]
		return y

	func content_height() -> float:
		return paragraph_offset(heights.size())

	func page() -> float:
		return view_page

	func value() -> float:
		return scroll

	func set_value(target: float) -> void:
		scroll = clampf(target, 0.0, maxf(0.0, content_height() - view_page))


var _view: FakeView = null
var _scroll: DialogueScroll = null


func before_each() -> void:
	_view = FakeView.new()
	_scroll = DialogueScroll.new()


## 한 줄짜리 문단 n 개. `rows` 는 줄바꿈으로 차지하는 줄 수
func _add(count: int, rows: int = 1) -> void:
	for i: int in count:
		_view.heights.append(ROW * rows)


# 규칙

func test_다_들어가면_맨_아래_아니면_첫_줄() -> void:
	assert_eq(DialogueScroll.target(500.0, 100.0, 430.0), 400.0, "끝까지 70px: 맨 아래")
	assert_eq(DialogueScroll.target(500.0, 100.0, 400.0), 400.0, "꼭 맞으면 맨 아래")
	assert_eq(DialogueScroll.target(500.0, 100.0, 300.0), 300.0, "끝까지 200px: 첫 줄이 맨 위")
	assert_eq(DialogueScroll.target(80.0, 100.0, 0.0), 0.0, "칸보다 짧은 글")


func test_응답의_첫_줄은_바로_앞의_내_말부터다() -> void:
	var transcript := DialogueTranscript.new()
	transcript.apply({"dialogue_id": "d1", "speaker": {"name": "A"}, "lines": ["a", "b"],
		"choices": [{"index": 1, "text": "go"}], "is_active": true})
	assert_eq(transcript.response_start, 0)
	transcript.choose(1)
	transcript.apply({"dialogue_id": "d1", "speaker": {"name": "A"}, "lines": ["c", "d", "e"],
		"choices": [], "is_active": true})
	assert_eq(transcript.response_start, 2, "나: go 줄")
	assert_eq(transcript.lines[2].get("who"), DialogueTranscript.WHO_ME)
	transcript.apply({"dialogue_id": "d2", "speaker": {"name": "B"}, "lines": ["x"], "choices": [], "is_active": true})
	assert_eq(transcript.response_start, 0, "새 대화는 처음부터")


# 짧은 응답·긴 응답

func test_짧은_응답은_맨_아래() -> void:
	_add(10)
	_add(3)
	_scroll.place_response(_view, 10)
	assert_eq(_view.scroll, DialogueScroll.bottom(_view))
	assert_eq(_scroll.anchor, DialogueScroll.BOTTOM)
	assert_false(DialogueScroll.more_below(_view), "표시 없음")


func test_긴_응답은_첫_줄이_맨_위() -> void:
	_add(4)
	_add(12)
	_scroll.place_response(_view, 4)
	assert_eq(_view.scroll, 4 * ROW)
	assert_eq(DialogueScroll.top_paragraph(_view, _view.scroll), 4)
	assert_true(DialogueScroll.more_below(_view), "아래에 더 있다")


func test_줄바꿈한_높이로_판단한다() -> void:
	# 문단은 셋이지만 줄바꿈으로 여섯 줄 몫이라 칸(다섯 줄 남짓)을 넘는다
	_add(4)
	_add(3, 2)
	_scroll.place_response(_view, 4)
	assert_eq(_view.scroll, 4 * ROW)
	# 같은 문단 수가 한 줄씩이면 들어간다
	before_each()
	_add(4)
	_add(3)
	_scroll.place_response(_view, 4)
	assert_eq(_view.scroll, DialogueScroll.bottom(_view))


func test_글이_칸보다_짧으면_움직이지_않는다() -> void:
	_add(3)
	_scroll.place_response(_view, 0)
	assert_eq(_view.scroll, 0.0)
	assert_false(DialogueScroll.more_below(_view))


# 다시 그리기·칸 크기

func test_스크롤하기_전에는_다시_그려도_같은_규칙() -> void:
	_add(4)
	_add(12)
	_scroll.place_response(_view, 4)
	# 언어를 바꿔 모든 줄이 두 줄 몫이 됐다
	_view.heights.clear()
	_add(16, 2)
	_scroll.reapply(_view)
	assert_eq(_view.scroll, 8 * ROW, "같은 응답 첫 줄이 맨 위")
	# 선택지 칸이 줄어 칸이 커져 응답이 다 들어간다
	_view.heights.clear()
	_add(4)
	_add(4)
	_view.view_page = PAGE * 2.0
	_scroll.reapply(_view)
	assert_eq(_view.scroll, DialogueScroll.bottom(_view))


func test_스크롤한_자리는_다시_그려도_지킨다() -> void:
	_add(4)
	_add(12)
	_scroll.place_response(_view, 4)
	_view.set_value(9 * ROW + 5.0)
	_scroll.remember(_view)
	assert_eq(_scroll.anchor, 9)
	_view.heights.clear()
	_add(16, 2)
	_scroll.reapply(_view)
	assert_eq(DialogueScroll.top_paragraph(_view, _view.scroll), 9, "같은 줄이 맨 위")
	_view.view_page = PAGE * 0.7
	_scroll.reapply(_view)
	assert_eq(_view.scroll, _view.paragraph_offset(9), "칸 크기가 바뀌어도")


func test_끝까지_내리면_맨_아래를_지키고_표시가_사라진다() -> void:
	_add(4)
	_add(12)
	_scroll.place_response(_view, 4)
	assert_true(DialogueScroll.more_below(_view))
	_view.set_value(10000.0)
	_scroll.remember(_view)
	assert_eq(_scroll.anchor, DialogueScroll.BOTTOM)
	assert_false(DialogueScroll.more_below(_view))
	_add(5)
	_scroll.reapply(_view)
	assert_eq(_view.scroll, DialogueScroll.bottom(_view))


func test_마지막_줄_밑의_여백만_남으면_표시하지_않는다() -> void:
	_add(4)
	_add(12)
	_view.set_value(DialogueScroll.bottom(_view) - DialogueScroll.MORE_SLACK)
	assert_false(DialogueScroll.more_below(_view))
	_view.set_value(DialogueScroll.bottom(_view) - DialogueScroll.MORE_SLACK - 1.0)
	assert_true(DialogueScroll.more_below(_view))


func test_내_말이_붙으면_맨_아래() -> void:
	_add(4)
	_add(12)
	_scroll.place_response(_view, 4)
	_add(1)
	_scroll.to_bottom(_view)
	assert_eq(_view.scroll, DialogueScroll.bottom(_view))
	assert_eq(_scroll.fresh, -1)


# 모달

## 표시는 구분선과 그 위아래 간격 안에 들어간다. 대사 칸 안에 있으면 글자를 덮는다
func test_모달은_끝을_따라가지_않고_표시는_대사를_덮지_않는다() -> void:
	var modal: DialogueModal = MODAL_SCENE.instantiate()
	_notify_ready(modal)
	var lines: RichTextLabel = modal.get_node("%DialogueLines")
	assert_false(lines.scroll_following, "자리는 DialogueScroll 이 정한다")
	assert_true(lines.get_node_or_null("MoreBelow") == null, "대사 칸 안에 있다")
	var separator: HSeparator = modal.get_node("%ChoiceSeparator")
	assert_true(separator.get_index() > lines.get_index(), "대사 칸 아래")
	var more := separator.get_node_or_null("MoreBelow")
	assert_true(more is Label)
	if more is Label:
		var label: Label = more
		assert_false(label.visible, "처음엔 숨김")
		var gap := (separator.get_parent() as BoxContainer).get_theme_constant(&"separation")
		var room := separator.get_combined_minimum_size().y + gap * 2
		assert_true(label.get_combined_minimum_size().y <= room, "표시가 간격보다 높다")
	modal.free()


func _notify_ready(node: Node) -> void:
	for child: Node in node.get_children():
		_notify_ready(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)


## 대사 칸이 줄 높이의 배수라야 맨 아래로 내렸을 때 맨 윗줄이 잘리지 않는다
func test_대사_칸_높이는_온전한_줄이다() -> void:
	var translator := TranslatorService.new()
	translator.load_translations()
	var state := GameStateStore.new()
	var modal: DialogueModal = MODAL_SCENE.instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(modal)
	modal.bind(state, translator, null)
	var frame: Control = modal.get_node("Frame")
	var lines: Control = modal.get_node("%DialogueLines")
	var row := modal.row_height()
	for count: int in [0, 3, 15]:
		var choices: Array = range(count).map(func(i: int) -> Dictionary: return {"index": i + 1, "text": {"en": "item %d" % i}})
		state.dialogue = {"dialogue_id": "d%d" % count, "speaker": {"name": {"en": "A"}}, "lines": [{"en": "a"}],
			"choices": choices, "is_active": true}
		state.dialogue_changed.emit()
		for height: float in [444.0, 451.0, 460.0]:
			modal.size = Vector2(1232, height)
			modal._fit_choices()
			var rest := (height * (frame.anchor_bottom - frame.anchor_top)
				- frame.get_combined_minimum_size().y + lines.get_combined_minimum_size().y)
			var rows := rest / row
			# 창 높이의 소수 몫(1px 미만)만 남는다
			assert_true(fmod(rest + 0.01, row) < 1.0, "선택지 %d, 높이 %s: %s 줄" % [count, height, rows])
			assert_true(rows > DialogueModal.MIN_ROWS - 0.01, "%s 줄" % rows)
	modal.free()
	state.free()
	translator.free()
