extends TestCase

## 시작 타이틀의 시간과 잡음 값을 넘기는 방식. 그리기는 보지 않는다.

var _timeline: TitleTimeline = null


func before_each() -> void:
	_timeline = TitleTimeline.new()


func _step(seconds: float, frames: int = 10) -> void:
	for i: int in frames:
		_timeline.advance(seconds / frames)


func test_전체_길이는_약_2_4초다() -> void:
	assert_true(TitleTimeline.TOTAL >= 2.3 and TitleTimeline.TOTAL <= 2.5, "2.3~2.5초")
	_step(TitleTimeline.TOTAL - 0.02, 20)
	assert_false(_timeline.is_done())
	_step(0.05, 5)
	assert_true(_timeline.is_done())


func test_시작에는_바탕이_화면을_덮고_잡음이_가득하다() -> void:
	var t := _timeline.elapsed
	assert_eq(TitleTimeline.screen_alpha(t), 1.0, "바탕이 처음부터 덮는다")
	assert_true(TitleTimeline.is_noisy(t))
	assert_eq(TitleTimeline.speck_count(t), TitleTimeline.SPECKS, "점이 전부")
	assert_eq(TitleTimeline.band_count(t), TitleTimeline.BANDS, "띠가 전부")


func test_잡음은_줄다가_로고가_맞는_때_없어진다() -> void:
	var before := TitleTimeline.speck_count(TitleTimeline.SNAP * 0.5)
	assert_true(before > 0 and before < TitleTimeline.SPECKS, "중간에는 일부")
	assert_eq(TitleTimeline.speck_count(TitleTimeline.SNAP), 0)
	assert_eq(TitleTimeline.band_count(TitleTimeline.SNAP), 0)
	var wide := TitleTimeline.speck_extent(0.0, 400.0, Vector2(1280, 720))
	var narrow := TitleTimeline.speck_extent(0.9, 400.0, Vector2(1280, 720))
	assert_true(narrow.x < wide.x and narrow.y < wide.y, "점이 흩어진 범위가 좁아진다")


func test_맞은_뒤_로고_어긋남은_0이다() -> void:
	# 흔들리는 구간은 제외하고 맞은 뒤 여러 시각에서 본다
	for t: float in [0.95, 1.0, 1.2, 1.44, 1.56, 1.8, 2.0, 2.4]:
		assert_false(TitleTimeline.is_noisy(t), "맞은 뒤 조각은 없다 %s" % t)
		for i: int in TitleTimeline.SLICES:
			assert_eq(TitleTimeline.slice_offset(i, TitleTimeline.noise_frame(t), t), 0.0,
				"어긋남 0 (t=%s, i=%d)" % [t, i])


func test_짧게_한_번_흔들린다() -> void:
	var shaken := 0.0
	for i: int in TitleTimeline.SLICES:
		shaken = maxf(shaken, absf(TitleTimeline.slice_offset(i, TitleTimeline.noise_frame(1.5), 1.5)))
	assert_true(shaken > 0.0, "1.5초에 어긋난다")
	assert_true(shaken <= TitleTimeline.SHAKE_LEVEL * 500.0 + 0.001, "세기가 작다")
	assert_eq(TitleTimeline.speck_count(1.5), 0, "점은 없다")
	assert_eq(TitleTimeline.band_count(1.5), 0, "띠는 없다")


func test_밑줄은_왼쪽에서_오른쪽으로_그어지고_번짐은_가라앉는다() -> void:
	assert_eq(TitleTimeline.underline_progress(TitleTimeline.SNAP), 0.0)
	var half := TitleTimeline.underline_progress((TitleTimeline.SNAP + TitleTimeline.UNDERLINE_END) / 2.0)
	assert_true(half > 0.0 and half < 1.0)
	assert_eq(TitleTimeline.underline_progress(TitleTimeline.UNDERLINE_END), 1.0)
	assert_eq(TitleTimeline.glow_boost(TitleTimeline.SNAP), 4.0, "맞는 순간 가장 밝다")
	assert_eq(TitleTimeline.glow_boost(TitleTimeline.GLOW_END), 1.0, "가라앉는다")


func test_화면_전체는_2초부터_사라진다() -> void:
	assert_eq(TitleTimeline.screen_alpha(TitleTimeline.FADE_START), 1.0)
	var mid := TitleTimeline.screen_alpha((TitleTimeline.FADE_START + TitleTimeline.TOTAL) / 2.0)
	assert_true(mid > 0.0 and mid < 1.0)
	assert_eq(TitleTimeline.screen_alpha(TitleTimeline.TOTAL), 0.0, "다 사라져 로그인 화면이 드러난다")


func test_잡음은_초당_18번만_바뀐다() -> void:
	assert_eq(TitleTimeline.NOISE_FPS, 18)
	assert_eq(TitleTimeline.noise_frame(0.0), 0)
	assert_eq(TitleTimeline.noise_frame(0.05), 0)
	assert_eq(TitleTimeline.noise_frame(0.056), 1)
	assert_eq(TitleTimeline.noise_frame(1.0), 18)


func test_같은_시각이면_같은_잡음_값이다() -> void:
	var area := Vector2(1280, 720)
	var frame := TitleTimeline.noise_frame(0.45)
	assert_eq(TitleTimeline.band_rect(7, frame, area), TitleTimeline.band_rect(7, frame, area))
	assert_eq(TitleTimeline.band_alpha(7, frame), TitleTimeline.band_alpha(7, frame))
	assert_eq(TitleTimeline.slice_offset(3, frame, 0.45), TitleTimeline.slice_offset(3, frame, 0.45))
	assert_eq(TitleTimeline.speck_buffer(frame, 300), TitleTimeline.speck_buffer(frame, 300))
	# 같은 그림 안(1/18 초) 두 시각은 같은 점과 띠를 쓴다
	var a := TitleTimeline.noise_frame(0.45)
	var b := TitleTimeline.noise_frame(0.46)
	assert_eq(a, b)
	assert_ne(TitleTimeline.speck_buffer(a, 300), TitleTimeline.speck_buffer(a + 1, 300),
		"다른 그림이면 다른 값")


func test_점_값은_범위_안이다() -> void:
	var buffer := TitleTimeline.speck_buffer(5, TitleTimeline.SPECKS)
	assert_eq(buffer.size(), TitleTimeline.SPECKS * TitleTimeline.SPECK_STRIDE)
	for i: int in TitleTimeline.SPECKS:
		var at := i * TitleTimeline.SPECK_STRIDE
		assert_true(buffer[at + 8] >= 0.0 and buffer[at + 8] < 1.0)
		assert_true(buffer[at + 9] >= 0.0 and buffer[at + 9] < 1.0)
		assert_true(buffer[at + 10] >= 0.0 and buffer[at + 10] < 1.0)
		# 화면 전체를 번쩍이지 않도록 점 하나의 불투명도는 시안의 옅은 값을 넘지 않는다
		assert_true(buffer[at + 11] >= 0.12 and buffer[at + 11] <= 0.62 + 0.0001)
	for i: int in TitleTimeline.BANDS:
		var alpha := TitleTimeline.band_alpha(i, 5)
		assert_true(alpha >= 0.05 and alpha <= 0.18 + 0.0001, "띠도 옅다")


func test_로고는_84로_시안의_75퍼센트다() -> void:
	assert_eq(TitleScreen.LOGO_SIZE, 84)
	assert_eq(TitleScreen.UNDERLINE_WIDTH, 6.0)
	assert_eq(TitleScreen.UNDERLINE_GAP, 9.0)
	assert_eq(TitleScreen.SKIP_INK, 30)
	assert_eq(TitleScreen.LOGO_STRETCH, 1.2, "세로 배율은 그대로")
	assert_eq(TitleScreen.BACKGROUND_COLOR, Color("#3d3d77"))
	assert_eq(TitleScreen.LOGO_COLOR, Color("#ffff00"))


func test_로고는_화면_가운데에_놓인다() -> void:
	var area := Vector2(1280, 720)
	var baseline := TitleScreen.logo_baseline(area)
	assert_true(absf(baseline.x * 2.0 + TitleScreen.logo_width() - area.x) < 0.001, "가로 가운데")
	var top := TitleScreen.LOGO_SIZE * TitleScreen.LOGO_TOP * TitleScreen.LOGO_STRETCH
	var block := top + TitleScreen.UNDERLINE_GAP + TitleScreen.UNDERLINE_WIDTH
	assert_true(absf((baseline.y - top) * 2.0 + block - area.y) < 0.001, "세로 가운데")


func test_넘기면_바로_끝난다() -> void:
	_step(0.1, 1)
	_timeline.skip()
	assert_true(_timeline.is_done())
	assert_eq(TitleTimeline.screen_alpha(_timeline.elapsed), 0.0)


func test_눌린_입력만_넘기기이다() -> void:
	var key := InputEventKey.new()
	key.keycode = KEY_SPACE
	key.pressed = true
	assert_true(TitleScreen.is_skip_event(key), "키 눌림")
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
	# 마지막 자식이어야 로그인 화면보다 위에 놓이고 입력을 먼저 받는다
	var text := FileAccess.get_file_as_string("res://scenes/boot/boot.tscn")
	var blocks := text.split("[node ")
	assert_true(blocks[blocks.size() - 1].begins_with('name="Title" parent="."'),
		"boot.tscn 의 마지막 노드가 Title 이 아니다")
	var title: Node = (load("res://scenes/title/title.tscn") as PackedScene).instantiate()
	assert_true(title is TitleScreen)
	assert_true((title as CanvasLayer).layer > 1, "다른 화면 위 층이다")
	title.free()
