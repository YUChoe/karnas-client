class_name TitleScreen
extends CanvasLayer

## 실행하면 먼저 보이는 'noizze games' 화면.
##
## 부트 씬의 마지막 자식으로 로그인 화면 위를 덮었다가 사라진다. 연결과 자동
## 로그인은 그 아래에서 그대로 진행된다. 자동 로그인 설정이 있어도 한 번은 보인다.
## 클릭이나 아무 키로 바로 넘긴다. 떠 있는 동안 키와 클릭은 아래 화면에 닿지 않는다.

signal finished

## 바탕과 글자 색. 참고 이미지(noizze.net 로고)에서 뽑았다
const BACKGROUND_COLOR := Color("#3d3d77")
const LOGO_COLOR := Color("#ffff00")
## 로고 글꼴은 이 글자만 담은 서브셋이다. 바꾸면 `scripts/build-fonts.py` 의 TITLE_FONT 도 바꾼다
const LOGO_TEXT := "noizze games"
const LOGO_FONT: FontFile = preload("res://resources/fonts/Anton-Title.woff2")
const LOGO_SIZE := 112
## 바닥선에서 가장 높은 글자 끝('i' 의 점)까지의 높이를 글자 크기로 나눈 값. 글꼴의
## ascent 는 악센트 자리까지 포함해 그것으로 가운데를 잡으면 아래로 처진다
const LOGO_TOP := 0.8
## 글자를 세로로만 늘리는 배율. 폭은 그대로다(owner 결정 2026-12-02)
const LOGO_STRETCH := 1.2
## 밑줄 두께와 글자 바닥선에서 떨어진 거리(px). 늘린 글자 높이에 맞춘 값이다
const UNDERLINE_WIDTH := 8.0
const UNDERLINE_GAP := 12.0
## 밑줄이 'g' 아래 꼬리를 지날 때 꼬리 둘레를 비우는 폭(px). 브라우저의 skip-ink 와 같다
const SKIP_INK := 10
## 빛 번짐. 테두리를 굵은 것부터 옅게 겹쳐 그린다
const GLOW_SIZES: Array[int] = [16, 9, 4]
const GLOW_ALPHA := 0.1

var _timeline := TitleTimeline.new()
var _done := false

@onready var _screen: Control = $Screen


## 넘김으로 볼 입력인가. 누름만 센다. 뗌과 자동 반복, 마우스 이동은 넘기지 않는다.
static func is_skip_event(event: InputEvent) -> bool:
	if event is InputEventKey:
		var key := event as InputEventKey
		return key.pressed and not key.echo
	if event is InputEventMouseButton or event is InputEventScreenTouch \
			or event is InputEventJoypadButton:
		return event.is_pressed()
	return false


func _ready() -> void:
	_screen.draw.connect(_draw_screen)
	_apply()


func _process(delta: float) -> void:
	_timeline.advance(delta)
	_apply()
	if _timeline.is_done():
		_finish()


func _input(event: InputEvent) -> void:
	if _done:
		return
	# 아래 로그인 화면의 입력란이 포커스를 갖고 있어도 키를 가로챈다
	if event is InputEventKey or event is InputEventMouseButton \
			or event is InputEventScreenTouch or event is InputEventJoypadButton:
		get_viewport().set_input_as_handled()
	if is_skip_event(event):
		_timeline.skip()
		_finish()


func _apply() -> void:
	_screen.modulate.a = _timeline.screen_alpha()
	_screen.queue_redraw()


func _finish() -> void:
	if _done:
		return
	_done = true
	finished.emit()
	queue_free()


func _draw_screen() -> void:
	_screen.draw_rect(Rect2(Vector2.ZERO, _screen.size), BACKGROUND_COLOR)

	var alpha := _timeline.logo_alpha()
	var width := LOGO_FONT.get_string_size(
		LOGO_TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, LOGO_SIZE).x
	var top := LOGO_SIZE * LOGO_TOP * LOGO_STRETCH
	# 글자 위끝부터 밑줄 아래끝까지를 한 덩어리로 가운데에 둔다
	var block := top + UNDERLINE_GAP + UNDERLINE_WIDTH
	var baseline := Vector2((_screen.size.x - width) / 2.0,
		(_screen.size.y - block) / 2.0 + top)
	var underline := Rect2(baseline.x, baseline.y + UNDERLINE_GAP, width, UNDERLINE_WIDTH)
	var glow := Color(LOGO_COLOR, GLOW_ALPHA * alpha)
	var color := Color(LOGO_COLOR, alpha)

	# 밑줄을 먼저 긋고 글자 둘레를 바탕색으로 비운 뒤 글자를 얹는다
	for outline: int in GLOW_SIZES:
		_screen.draw_rect(underline.grow(outline / 2.0), glow)
	_screen.draw_rect(underline, color)

	# 글자만 세로로 늘린다. 늘린 좌표계에서 같은 자리에 오도록 바닥선 y 를 나눈다
	_screen.draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, LOGO_STRETCH))
	var origin := Vector2(baseline.x, baseline.y / LOGO_STRETCH)
	_screen.draw_string_outline(LOGO_FONT, origin, LOGO_TEXT,
		HORIZONTAL_ALIGNMENT_LEFT, -1, LOGO_SIZE, SKIP_INK, BACKGROUND_COLOR)
	for outline: int in GLOW_SIZES:
		_screen.draw_string_outline(LOGO_FONT, origin, LOGO_TEXT,
			HORIZONTAL_ALIGNMENT_LEFT, -1, LOGO_SIZE, outline, glow)
	_screen.draw_string(LOGO_FONT, origin, LOGO_TEXT,
		HORIZONTAL_ALIGNMENT_LEFT, -1, LOGO_SIZE, color)
	_screen.draw_set_transform(Vector2.ZERO)
