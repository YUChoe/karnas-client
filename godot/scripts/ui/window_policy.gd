class_name WindowPolicy
extends Node

## 창 크기 정책.
##
## 창모드만 지원한다. 최대화와 전체 화면은 되돌린다. 레이아웃을 넓은 범위에서
## 검증하지 않았으므로 크기 범위를 좁혀 두는 편이 낫다.
##
## 되돌리는 일을 `size_changed` 안에서 하면 안 된다. 창은 줄어들지만 캔버스가
## 이전 크기로 남아 배치가 어긋난다. 헤더와 오른쪽 열이 화면 밖으로 나가는
## 증상이 그것이었다. 다음 프레임으로 미뤄야 한다.
##
## 최대화는 크기가 그대로일 수도 있어 신호만으로는 잡히지 않는다. 그래서 주기로
## 상태를 확인한다. 속성 하나를 읽는 일이라 값이 싸다.
##
## 웹 빌드에는 적용하지 않는다. 캔버스 크기를 페이지가 정하고 창 개념이 없다.

## 창모드 최대 크기
const MAX_SIZE := Vector2i(1920, 760)

## 이보다 작아지면 내용이 잘린다
const MIN_SIZE := Vector2i(1024, 600)

## 창 상태를 확인하는 주기 (초)
const CHECK_INTERVAL := 0.5

var _window: Window = null
var _elapsed := 0.0
## 되돌리기를 예약했다. 프레임마다 다시 예약하지 않는다
var _pending := false


## 조립 지점이 자식으로 붙인다.
static func attach(parent: Node) -> WindowPolicy:
	var policy := WindowPolicy.new()
	policy.name = "WindowPolicy"
	parent.add_child(policy)
	return policy


func _ready() -> void:
	if OS.has_feature("web"):
		return

	_window = get_window()
	DisplayServer.window_set_min_size(MIN_SIZE)
	DisplayServer.window_set_max_size(MAX_SIZE)

	print("창 정책: %s ~ %s, 현재 %s" % [MIN_SIZE, MAX_SIZE, _window.size])
	_enforce()


func _process(delta: float) -> void:
	if _window == null:
		return

	_elapsed += delta
	if _elapsed < CHECK_INTERVAL:
		return
	_elapsed = 0.0
	_enforce()


## 크기와 모드를 정책 안으로 되돌린다. 실제 변경은 다음 프레임에 한다.
func _enforce() -> void:
	if _pending:
		return

	var windowed := _window.mode == Window.MODE_WINDOWED
	var clamped := clamped_size(_window.size)

	if windowed and clamped == _window.size:
		return

	print("창 정책 적용: 모드 %d, 창 %s -> %s" % [
		int(_window.mode), _window.size, clamped])

	_pending = true
	_apply.call_deferred(clamped)


func _apply(size: Vector2i) -> void:
	if _window.mode != Window.MODE_WINDOWED:
		_window.mode = Window.MODE_WINDOWED

	if _window.size != size:
		_window.size = size

	_pending = false


static func clamped_size(size: Vector2i) -> Vector2i:
	return Vector2i(
		clampi(size.x, MIN_SIZE.x, MAX_SIZE.x),
		clampi(size.y, MIN_SIZE.y, MAX_SIZE.y))
