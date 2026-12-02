class_name TitleTimeline
extends RefCounted

## 시작 타이틀의 진행. 그리기와 떼어 시간만 다룬다.
##
## 바탕은 처음부터 덮여 있고 글자가 나타난다(FADE_IN). 잠시 머문 뒤(HOLD) 바탕까지
## 화면 전체가 사라지며(FADE_OUT) 아래 로그인 화면이 드러난다.

## 글자가 나타나는 시간(초)
const FADE_IN := 0.35
## 다 나타난 뒤 머무는 시간(초)
const HOLD := 0.75
## 화면 전체가 사라지는 시간(초)
const FADE_OUT := 0.4
const TOTAL := FADE_IN + HOLD + FADE_OUT

var elapsed := 0.0


func advance(delta: float) -> void:
	elapsed = minf(elapsed + delta, TOTAL)


## 클릭이나 키로 넘겼다. 사라지는 과정 없이 바로 끝낸다.
func skip() -> void:
	elapsed = TOTAL


func is_done() -> bool:
	return elapsed >= TOTAL


## 글자와 밑줄의 불투명도
func logo_alpha() -> float:
	return clampf(elapsed / FADE_IN, 0.0, 1.0)


## 바탕을 포함한 화면 전체의 불투명도
func screen_alpha() -> float:
	return clampf((TOTAL - elapsed) / FADE_OUT, 0.0, 1.0)
