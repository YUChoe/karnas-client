class_name DialogueLayout
extends RefCounted

## 대화 창의 자리와 크기. 가운데 영역의 아래쪽과 로그를 덮고, 내 아바타와 말하기 줄은 덮지 않는다.
##
## 고정된 숫자가 아니라 가운데 영역과 로그의 지금 자리에서 셈한다. 로그 높이가 바뀌거나 감정 표현이 두 줄이
## 되거나 말하기 줄이 열리면 창이 따라 움직인다. 내 아바타의 몸은 늘 가운데 영역의 가운데 높이에 있다(`RoomCamera`).

## 내 몸 가운데에서 창 윗변까지. 발과, 바로 아래 칸에 선 상대의 윗몸이 보인다
const CLEAR := 62.0
## 창의 가장 낮은 높이. 모자라면 방을 더 덮는다
const MIN_HEIGHT := 240.0
## 대화하는 동안 누를 수 없는 것(지도 모서리, 목록)의 짙기
const FADED := 0.4


## 창의 사각형. `area` 는 가운데 영역, `bottom` 은 로그의 아랫변, `fixed` 는 창 높이에서 대사 칸이 아닌 몫,
## `row` 는 대사 한 줄의 높이다. 대사 칸이 온전한 줄만 보이게 한 줄이 안 되는 나머지만큼 윗변을 내린다.
static func frame_rect(area: Rect2, bottom: float, fixed: float, row: float) -> Rect2:
	var tall := maxf(MIN_HEIGHT, bottom - area.get_center().y - CLEAR)
	tall -= fposmod(tall - fixed, row)
	if tall < MIN_HEIGHT:
		tall += row
	return Rect2(area.position.x, bottom - tall, area.size.x, tall)


## 탐험 화면에 잇는다: 창의 아랫변이 되는 로그, 누를 수 없는 것 흐리게 하기, 소식 줄.
static func attach(main: MainScreen, translator: TranslatorService) -> void:
	var modal: DialogueModal = main.get_node("%DialogueModal")
	var log: EventLog = main.get_node("%EventLog")
	modal.rest_on(log)
	DialogueNews.attach(modal, log, translator, main.open_speak)
	modal.visibility_changed.connect(func() -> void:
		for path: String in ["%MapCorner", "%ListHandle", "%ListPanel"]:
			(main.get_node(path) as Control).modulate.a = FADED if modal.visible else 1.0)
