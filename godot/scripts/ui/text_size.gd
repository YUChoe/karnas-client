class_name TextSize
extends RefCounted

## 글자 크기를 정하는 곳. 기본 크기는 테마(`theme.tres`)의 `default_font_size` 하나다.
##
## 화면 코드의 글자 크기와 줄 높이는 기본이 `DRAWN` 일 때의 값으로 적고 여기서 지금 기본에 맞춰 바꾼다.
## 테마의 기본 하나를 바꾸면 본문, 제목, 작은 글자, 줄 높이가 함께 따라간다. 단추와 입력창의 안쪽 여백은
## 테마의 `content_margin_*` 이라 테마에서 함께 고친다.

## 화면을 처음 배치할 때의 기본 크기
const DRAWN := 15.0
## 가장 작은 글자. 한글 획이 뭉치지 않는 크기다
const FLOOR := 11
## 누르는 줄의 가장 낮은 높이. 웹 판은 휴대폰에서도 연다
const MIN_TOUCH := 28.0


static func base() -> int:
	return ThemeDB.get_project_theme().default_font_size


## 기본이 15 일 때 `drawn` 이던 글자의 지금 크기
static func of(drawn: int) -> int:
	return maxi(FLOOR, roundi(px(drawn)))


## 기본이 15 일 때 `drawn` 이던 길이(글자를 담는 상자)의 지금 길이
static func px(drawn: float) -> float:
	return roundf(drawn * base() / DRAWN)


## 누르는 줄의 지금 높이
static func row(drawn: float) -> float:
	return maxf(MIN_TOUCH, px(drawn))


static func apply(control: Control, drawn: int) -> void:
	control.add_theme_font_size_override("font_size", of(drawn))
