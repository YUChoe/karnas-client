class_name TitleStrip
extends Control

## 로고를 가로로 자른 띠 하나. 띠마다 좌우로 어긋나 그려서 로고가 찢어진 듯 보인다.
##
## 노드 영역(clip_contents)이 곧 자르는 틀이다. 글자는 화면 좌표 그대로 그리고 이 노드의
## 위치만큼 위로 올려 같은 자리에 맞춘다. 옅은 보라 그림자가 뒤에서 조금 덜 어긋난다.

const GHOST_SHIFT := 0.35
const GHOST_ALPHA := 0.35
## 앞 조각의 번짐은 로고가 맞은 뒤(TitleScreen.GLOW_ALPHA)보다 옅다
const GLOW_SCALE := 0.6

## 맞았을 때 글자 바닥선의 화면 좌표
var baseline := Vector2.ZERO
## 앞 조각이 가로로 어긋난 정도(px)
var offset := 0.0
## 앞 조각의 불투명도
var alpha := 1.0


func _init() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var stretch := TitleScreen.LOGO_STRETCH
	draw_set_transform(Vector2(0.0, -position.y), 0.0, Vector2(1.0, stretch))
	var y := baseline.y / stretch
	_text(Vector2(baseline.x - offset * GHOST_SHIFT, y), TitleScreen.GHOST_COLOR, GHOST_ALPHA, 0.0)
	_text(Vector2(baseline.x + offset, y), TitleScreen.LOGO_COLOR, alpha,
		TitleScreen.GLOW_ALPHA * GLOW_SCALE)
	draw_set_transform(Vector2.ZERO)


func _text(origin: Vector2, color: Color, opacity: float, glow: float) -> void:
	if glow > 0.0:
		var halo := Color(TitleScreen.LOGO_COLOR, glow * opacity)
		for outline: int in TitleScreen.GLOW_SIZES:
			draw_string_outline(TitleScreen.LOGO_FONT, origin, TitleScreen.LOGO_TEXT,
				HORIZONTAL_ALIGNMENT_LEFT, -1, TitleScreen.LOGO_SIZE, outline, halo)
	draw_string(TitleScreen.LOGO_FONT, origin, TitleScreen.LOGO_TEXT,
		HORIZONTAL_ALIGNMENT_LEFT, -1, TitleScreen.LOGO_SIZE, Color(color, opacity))
