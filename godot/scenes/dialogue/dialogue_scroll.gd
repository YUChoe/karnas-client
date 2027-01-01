class_name DialogueScroll
extends RefCounted

## 대화 창 대사 칸의 스크롤 자리.
##
## 새 응답이 칸에 다 들어가면 맨 아래로 내린다. 다 들어가지 않으면 그 응답의 첫 줄(바로 앞이 내가 고른
## 말이면 그 줄)이 칸 맨 위에 오게 해 앞부분을 먼저 읽게 한다. 들어가는지는 줄바꿈이 끝난 실제 높이
## (`get_paragraph_offset`, 스크롤 막대의 `page`)로 판단한다. 대사 한 줄이 RichTextLabel 의 문단 하나다.
## RichTextLabel 은 한 프레임 뒤에야 줄을 잰다. 그래서 모달은 그린 다음 프레임에 이것을 부른다.
##
## 플레이어가 스크롤하기 전까지 응답 자리는 "새로 온 응답" 이다. 창 크기나 선택지 칸이 바뀌거나 언어를
## 바꿔 다시 그리면 같은 규칙으로 다시 놓는다. 플레이어가 스크롤한 뒤에는 그때 맨 위에 있던 줄(또는 맨
## 아래)을 지킨다.

const BOTTOM := -1
## 맨 아래로 보는 여유(px)
const SLACK := 1.0
## 아래에 글이 더 있다고 보지 않는 나머지(px). 마지막 줄 글자 밑의 빈 여백만큼이다
const MORE_SLACK := 4.0
## 아래에 글이 더 있다는 표시의 색과 오른쪽 여백
const MORE_COLOUR := Color(0.83, 0.66, 0.29)
const MORE_MARGIN := 14.0

## 지킬 자리. 문단 번호 또는 BOTTOM
var anchor := BOTTOM
## 아직 스크롤하지 않은 새 응답의 첫 문단. 없으면 -1
var fresh := -1


## 대사 칸의 높이 정보. 시험은 줄 높이를 정한 가짜로 바꾼다
class View:
	extends RefCounted

	func paragraph_count() -> int:
		return 1

	func paragraph_offset(_paragraph: int) -> float:
		return 0.0

	func content_height() -> float:
		return 0.0

	func page() -> float:
		return 0.0

	func value() -> float:
		return 0.0

	func set_value(_value: float) -> void:
		pass


## RichTextLabel 의 실제 높이
class LabelView:
	extends View

	var label: RichTextLabel

	func _init(target: RichTextLabel) -> void:
		label = target

	func paragraph_count() -> int:
		return label.get_paragraph_count()

	func paragraph_offset(paragraph: int) -> float:
		return label.get_paragraph_offset(paragraph)

	func content_height() -> float:
		return float(label.get_content_height())

	func page() -> float:
		return label.get_v_scroll_bar().page

	func value() -> float:
		return label.get_v_scroll_bar().value

	func set_value(target: float) -> void:
		label.get_v_scroll_bar().value = target


## 응답 첫 줄의 위치(`start`)에서 끝까지가 칸(`page`)에 들어가면 맨 아래, 아니면 첫 줄이 맨 위인 스크롤 값
static func target(content: float, page: float, start: float) -> float:
	if content - start <= page:
		return maxf(0.0, content - page)
	return start


## 새 응답을 놓는다
func place_response(view: View, start: int) -> void:
	fresh = clampi(start, 0, maxi(0, view.paragraph_count() - 1))
	_place_fresh(view)


## 내가 고른 말처럼 끝에 한 줄이 붙었다. 맨 아래로
func to_bottom(view: View) -> void:
	fresh = -1
	anchor = BOTTOM
	view.set_value(bottom(view))


## 다시 그렸거나 칸 크기가 바뀌었다. 지키던 자리로
func reapply(view: View) -> void:
	if fresh >= 0:
		_place_fresh(view)
	elif anchor == BOTTOM:
		view.set_value(bottom(view))
	else:
		view.set_value(view.paragraph_offset(mini(anchor, view.paragraph_count() - 1)))


## 플레이어가 스크롤했다. 지금 맨 위 줄(끝이면 맨 아래)을 지킨다
func remember(view: View) -> void:
	fresh = -1
	anchor = BOTTOM if view.value() >= bottom(view) - SLACK else top_paragraph(view, view.value())


## 아래에 아직 보지 않은 글이 있는가
static func more_below(view: View) -> bool:
	return view.value() < bottom(view) - MORE_SLACK


## 아래에 글이 더 있다는 표시를 대사 칸 바로 아래 빈 줄(`separator`) 오른쪽에 숨긴 채로 만든다
static func more_label(separator: Control) -> Label:
	var more := Label.new()
	more.name = "MoreBelow"
	more.mouse_filter = Control.MOUSE_FILTER_IGNORE
	more.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT, Control.PRESET_MODE_KEEP_SIZE)
	more.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	more.grow_vertical = Control.GROW_DIRECTION_BOTH
	more.offset_right = -MORE_MARGIN
	more.add_theme_color_override("font_color", MORE_COLOUR)
	TextSize.apply(more, ItemCell.SMALL_FONT)
	var back := StyleBoxFlat.new()
	back.bg_color = DialogueVoice.BACKGROUND
	back.set_content_margin_all(0.0)
	back.content_margin_left = 6.0
	back.content_margin_right = 6.0
	more.add_theme_stylebox_override("normal", back)
	more.visible = false
	separator.add_child(more)
	# 빈 줄과 그 위아래 간격 안에 표시가 들어간다. 모자란 만큼은 보이든 아니든 늘 비워 두어
	# 표시가 켜지고 꺼져도 대사 칸 높이가 흔들리지 않는다
	var gap := (separator.get_parent() as BoxContainer).get_theme_constant(&"separation")
	separator.custom_minimum_size.y = maxf(0.0, more.get_combined_minimum_size().y - gap * 2)
	return more


## 스크롤 값 `value` 에서 칸 맨 위에 걸린 문단
static func top_paragraph(view: View, value: float) -> int:
	var count := view.paragraph_count()
	for p: int in range(1, count):
		if view.paragraph_offset(p) > value + SLACK:
			return p - 1
	return maxi(0, count - 1)


static func bottom(view: View) -> float:
	return maxf(0.0, view.content_height() - view.page())


func _place_fresh(view: View) -> void:
	var value := target(view.content_height(), view.page(), view.paragraph_offset(fresh))
	anchor = BOTTOM if value >= bottom(view) - SLACK else fresh
	view.set_value(value)
