class_name TitleScreen
extends CanvasLayer

## 실행하면 먼저 보이는 'noizze games' 화면.
##
## 화면 전체의 노란 점과 보라 띠가 로고 쪽으로 모이며 로고가 맞고, 밑줄이 그어진 뒤 화면
## 전체가 사라지며 로그인 화면이 드러난다. 연결과 자동 로그인은 그 밑에서 그대로 진행된다.
## 자동 로그인 설정이 있어도 한 번은 보인다. 클릭이나 아무 키로 바로 넘긴다. 도는 동안
## 키와 클릭은 아래 화면에 닿지 않는다.
##
## 시간과 잡음 값은 TitleTimeline 이 정하고 여기서는 그리기만 한다. 점은 MultiMesh 하나로,
## 로고 조각은 TitleStrip 띠로 그린다.

signal finished

## 바탕과 글자 색. 참고 이미지(noizze.net 로고)에서 뽑았다
const BACKGROUND_COLOR := Color("#3d3d77")
const LOGO_COLOR := Color("#ffff00")
## 어긋난 로고 조각의 뒤 그림자와 옅은 띠 색
const GHOST_COLOR := Color("#8a8ad6")
## 로고 글꼴은 이 글자만 담은 서브셋이다. 바꾸면 `scripts/build-fonts.py` 의 TITLE_FONT 도 바꾼다
const LOGO_TEXT := "noizze games"
const LOGO_FONT: FontFile = preload("res://resources/fonts/Anton-Title.woff2")
const LOGO_SIZE := 84
## 바닥선에서 가장 높은 글자('i' 점)까지 높이를 글자 크기로 나눈 값. 글꼴의
## ascent 가 아니라 실제 글자 높이를 쓴다. 이 값으로 가운데에 놓는다
const LOGO_TOP := 0.8
## 글자를 세로로만 늘리는 배율(owner 결정 2026-12-02)
const LOGO_STRETCH := 1.2
## 밑줄 두께와 글자 바닥선에서 떨어진 거리(px)
const UNDERLINE_WIDTH := 6.0
const UNDERLINE_GAP := 9.0
## 밑줄이 'g' 아래 꼬리를 지날 때 꼬리 둘레를 비우는 폭. 브라우저의 skip-ink 와 같다.
## 시안의 선 굵기 15px(112px 일 때 20px 의 75%)에 해당한다. Godot 의 outline 크기는 화면에 번지는
## 폭의 2 배로 맞아야 시안과 같아져(실측) 15 의 2 배인 30 을 쓴다.
const SKIP_INK := 30
## 글자 번짐. 둘레가 굵은 것부터 옅게 겹쳐 그린다. 시안의 선 굵기 24, 13.5, 6px(112px 일 때 32, 18, 8 의
## 75%)에 해당하는 값을 같은 이유로 2 배 한 정수다
const GLOW_SIZES: Array[int] = [48, 27, 12]
const GLOW_ALPHA := 0.1
## 어긋난 로고 조각의 높이(px)와, 로고 윗줄에서 첫 조각까지의 여유(px)
const SLICE_HEIGHT := 10.0
const SLICE_MARGIN := 8.0
## 점 한 개의 세로 위치 기준을 글자 바닥선에서 올리는 정도(글자 크기 배)
const SPECK_RISE := 0.45
const SPECKS_SHADER: Shader = preload("res://scenes/title/title_specks.gdshader")

var _timeline := TitleTimeline.new()
var _done := false
var _strips: Array[TitleStrip] = []
var _specks: MultiMeshInstance2D = null
var _specks_frame := -1

@onready var _screen: Control = $Screen


## 키와 클릭 입력인지. 눌릴 때만 센다. 키 자동 반복, 마우스 이동은 넘기지 않는다.
static func is_skip_event(event: InputEvent) -> bool:
	if event is InputEventKey:
		var key := event as InputEventKey
		return key.pressed and not key.echo
	if event is InputEventMouseButton or event is InputEventScreenTouch \
			or event is InputEventJoypadButton:
		return event.is_pressed()
	return false


## 글자 폭(px)
static func logo_width() -> float:
	return LOGO_FONT.get_string_size(
		LOGO_TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, LOGO_SIZE).x


## 맞았을 때 글자 바닥선의 왼쪽 끝. 글자 윗끝부터 밑줄 아래까지를 한 덩어리로 가운데에 놓는다.
static func logo_baseline(area: Vector2) -> Vector2:
	var top := LOGO_SIZE * LOGO_TOP * LOGO_STRETCH
	var block := top + UNDERLINE_GAP + UNDERLINE_WIDTH
	return Vector2((area.x - logo_width()) / 2.0, (area.y - block) / 2.0 + top)


func _ready() -> void:
	_screen.draw.connect(_draw_screen)
	for i: int in TitleTimeline.SLICES:
		var strip := TitleStrip.new()
		_screen.add_child(strip)
		_strips.append(strip)
	_build_specks()
	_apply()


func _process(delta: float) -> void:
	_timeline.advance(delta)
	_apply()
	if _timeline.is_done():
		_finish()


## 시각을 정해 그리고 흐름을 멈춘다. 캡처가 쓴다.
func seek(seconds: float) -> void:
	set_process(false)
	_timeline.elapsed = clampf(seconds, 0.0, TitleTimeline.TOTAL)
	_apply()


func _input(event: InputEvent) -> void:
	if _done:
		return
	# 아래 로그인 화면의 입력창이 포커스를 갖고 있어도 키를 가로챈다
	if event is InputEventKey or event is InputEventMouseButton \
			or event is InputEventScreenTouch or event is InputEventJoypadButton:
		get_viewport().set_input_as_handled()
	if is_skip_event(event):
		_timeline.skip()
		_finish()


func _build_specks() -> void:
	var mesh := QuadMesh.new()
	mesh.size = Vector2.ONE
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_2D
	multi.use_custom_data = true
	multi.mesh = mesh
	multi.instance_count = TitleTimeline.SPECKS
	multi.visible_instance_count = 0
	var material := ShaderMaterial.new()
	material.shader = SPECKS_SHADER
	material.set_shader_parameter("speck_color", LOGO_COLOR)
	_specks = MultiMeshInstance2D.new()
	_specks.multimesh = multi
	_specks.material = material
	_screen.add_child(_specks)


func _apply() -> void:
	var t := _timeline.elapsed
	_screen.modulate.a = TitleTimeline.screen_alpha(t)
	_screen.queue_redraw()
	_apply_slices(t)
	_apply_specks(t)


func _apply_slices(t: float) -> void:
	var noisy := TitleTimeline.is_noisy(t)
	var frame := TitleTimeline.noise_frame(t)
	var baseline := logo_baseline(_screen.size)
	var first_y := baseline.y - LOGO_SIZE * LOGO_STRETCH - SLICE_MARGIN
	for i: int in _strips.size():
		var strip := _strips[i]
		strip.visible = noisy
		if not noisy:
			continue
		strip.position = Vector2(0.0, first_y + i * SLICE_HEIGHT)
		strip.size = Vector2(_screen.size.x, SLICE_HEIGHT)
		strip.baseline = baseline
		strip.offset = TitleTimeline.slice_offset(i, frame, t)
		strip.alpha = TitleTimeline.slice_alpha(t)
		strip.queue_redraw()


func _apply_specks(t: float) -> void:
	var count := TitleTimeline.speck_count(t)
	_specks.visible = count > 0
	if count == 0:
		return
	var multi := _specks.multimesh
	var frame := TitleTimeline.noise_frame(t)
	if frame != _specks_frame:
		_specks_frame = frame
		# 점 값은 한 그림(초당 18번)마다 한 번만 만든다. 위치만 프레임마다 셰이더가 정한다
		multi.buffer = TitleTimeline.speck_buffer(frame, TitleTimeline.SPECKS)
	multi.visible_instance_count = count
	var baseline := logo_baseline(_screen.size)
	var material := _specks.material as ShaderMaterial
	material.set_shader_parameter("centre",
		Vector2(_screen.size.x / 2.0, baseline.y - LOGO_SIZE * SPECK_RISE))
	material.set_shader_parameter("extent",
		TitleTimeline.speck_extent(t, logo_width(), _screen.size))


func _finish() -> void:
	if _done:
		return
	_done = true
	finished.emit()
	queue_free()


func _draw_screen() -> void:
	_screen.draw_rect(Rect2(Vector2.ZERO, _screen.size), BACKGROUND_COLOR)
	var t := _timeline.elapsed
	if TitleTimeline.is_noisy(t):
		_draw_bands(t)
	else:
		_draw_logo(t)


## 화면 전체를 가로지르는 옅은 보라 띠
func _draw_bands(t: float) -> void:
	var frame := TitleTimeline.noise_frame(t)
	for i: int in TitleTimeline.band_count(t):
		_screen.draw_rect(TitleTimeline.band_rect(i, frame, _screen.size),
			Color(GHOST_COLOR, TitleTimeline.band_alpha(i, frame)))


## 맞은 로고. 밑줄을 먼저 긋고 글자 둘레를 바탕색으로 비운 뒤 글자를 쓴다.
func _draw_logo(t: float) -> void:
	var baseline := logo_baseline(_screen.size)
	var width := logo_width()
	var underline := Rect2(baseline.x, baseline.y + UNDERLINE_GAP,
		width * TitleTimeline.underline_progress(t), UNDERLINE_WIDTH)
	_screen.draw_rect(underline, LOGO_COLOR)

	# 글자만 세로로 늘린다. 늘린 좌표계에서 같은 자리에 오도록 바닥선 y 를 나눈다.
	_screen.draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, LOGO_STRETCH))
	var origin := Vector2(baseline.x, baseline.y / LOGO_STRETCH)
	_screen.draw_string_outline(LOGO_FONT, origin, LOGO_TEXT,
		HORIZONTAL_ALIGNMENT_LEFT, -1, LOGO_SIZE, SKIP_INK, BACKGROUND_COLOR)
	var glow := Color(LOGO_COLOR, GLOW_ALPHA * TitleTimeline.glow_boost(t))
	for outline: int in GLOW_SIZES:
		_screen.draw_string_outline(LOGO_FONT, origin, LOGO_TEXT,
			HORIZONTAL_ALIGNMENT_LEFT, -1, LOGO_SIZE, outline, glow)
	_screen.draw_string(LOGO_FONT, origin, LOGO_TEXT,
		HORIZONTAL_ALIGNMENT_LEFT, -1, LOGO_SIZE, LOGO_COLOR)
	_screen.draw_set_transform(Vector2.ZERO)
