extends TestCase

## 시작 타이틀의 시간과 넘김 검증. 그리기는 보지 않는다.

var _timeline: TitleTimeline = null


func before_each() -> void:
	_timeline = TitleTimeline.new()


func _step(seconds: float, frames: int = 10) -> void:
	for i: int in frames:
		_timeline.advance(seconds / frames)


func test_전체_길이는_약_1_5초다() -> void:
	assert_true(TitleTimeline.TOTAL >= 1.3 and TitleTimeline.TOTAL <= 1.7, "1.3~1.7초")
	_step(TitleTimeline.TOTAL - 0.02, 20)
	assert_false(_timeline.is_done())
	_step(0.05, 5)
	assert_true(_timeline.is_done())


func test_글자가_나타난_뒤_머물고_화면이_사라진다() -> void:
	assert_eq(_timeline.logo_alpha(), 0.0, "처음엔 글자가 없다")
	assert_eq(_timeline.screen_alpha(), 1.0, "바탕은 처음부터 덮는다")
	_step(TitleTimeline.FADE_IN * 0.5, 1)
	assert_true(_timeline.logo_alpha() > 0.0 and _timeline.logo_alpha() < 1.0)
	_step(TitleTimeline.FADE_IN * 0.5 + TitleTimeline.HOLD * 0.5, 1)
	assert_eq(_timeline.logo_alpha(), 1.0)
	assert_eq(_timeline.screen_alpha(), 1.0, "머무는 동안 화면이 그대로다")
	_step(TitleTimeline.HOLD * 0.5 + TitleTimeline.FADE_OUT * 0.5, 1)
	assert_true(_timeline.screen_alpha() > 0.0 and _timeline.screen_alpha() < 1.0)
	_step(TitleTimeline.FADE_OUT, 1)
	assert_eq(_timeline.screen_alpha(), 0.0)


func test_넘기면_바로_끝난다() -> void:
	_step(0.1, 1)
	_timeline.skip()
	assert_true(_timeline.is_done())
	assert_eq(_timeline.screen_alpha(), 0.0)


func test_누름만_넘김으로_본다() -> void:
	var key := InputEventKey.new()
	key.keycode = KEY_SPACE
	key.pressed = true
	assert_true(TitleScreen.is_skip_event(key), "키 누름")
	key.echo = true
	assert_false(TitleScreen.is_skip_event(key), "자동 반복")
	key.echo = false
	key.pressed = false
	assert_false(TitleScreen.is_skip_event(key), "키 뗌")

	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	assert_true(TitleScreen.is_skip_event(click), "클릭")
	assert_false(TitleScreen.is_skip_event(InputEventMouseMotion.new()), "마우스 이동")


func test_부트_씬의_마지막_자식이_타이틀이다() -> void:
	# 마지막 자식이어야 로그인 화면보다 먼저 받고 위에 그린다
	var text := FileAccess.get_file_as_string("res://scenes/boot/boot.tscn")
	var blocks := text.split("[node ")
	assert_true(blocks[blocks.size() - 1].begins_with('name="Title" parent="."'),
		"boot.tscn 의 마지막 노드가 Title 이 아니다")
	var title: Node = (load("res://scenes/title/title.tscn") as PackedScene).instantiate()
	assert_true(title is TitleScreen)
	assert_true((title as CanvasLayer).layer > 1, "다른 화면 위 층이다")
	title.free()
