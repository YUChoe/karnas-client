class_name WindowPolicy
extends Node

## 창 크기 정책.
##
## 크기를 기본값 하나로 고정한다. 창 크기 조절을 끄면 최대화 버튼도 사라지고
## 전체 화면으로 넘어갈 경로가 없어진다. 배치를 한 크기로 확정할 수 있어 화면을
## 넓은 범위에서 검증할 필요가 사라진다.
##
## 늘이기는 `keep` 이다. 캔버스가 언제나 1280×720 이며 창 크기가 달라지면 비율을
## 지키며 통째로 축소되고 남는 자리는 띠가 된다. 웹 빌드처럼 창 크기를 정할 수
## 없는 곳에서도 배치가 같다.
##
## 그래도 모드를 감시한다. 창 관리자가 강제로 바꿀 수 있고, 그때 창모드로
## 되돌려야 제목줄이 돌아온다. 되돌리는 일은 다음 프레임에 한다. 신호 안에서
## 바꾸면 창은 줄어들지만 캔버스가 이전 크기로 남아 배치가 어긋난다.

## 고정 크기. `project.godot` 의 뷰포트 크기와 같아야 한다
const FIXED_SIZE := Vector2i(1280, 720)

## 창 상태를 확인하는 주기 (초)
const CHECK_INTERVAL := 0.5

var _window: Window = null
var _elapsed := 0.0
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
	DisplayServer.window_set_min_size(FIXED_SIZE)
	DisplayServer.window_set_max_size(FIXED_SIZE)

	print("창 정책: %s 고정, 현재 %s" % [FIXED_SIZE, _window.size])
	_enforce()


func _process(delta: float) -> void:
	if _window == null:
		return

	_elapsed += delta
	if _elapsed < CHECK_INTERVAL:
		return
	_elapsed = 0.0
	_enforce()


func _enforce() -> void:
	if _pending:
		return

	if _window.mode == Window.MODE_WINDOWED and _window.size == FIXED_SIZE:
		return

	print("창 정책 적용: 모드 %d, 창 %s -> %s" % [
		int(_window.mode), _window.size, FIXED_SIZE])

	_pending = true
	_apply.call_deferred()


func _apply() -> void:
	if _window.mode != Window.MODE_WINDOWED:
		_window.mode = Window.MODE_WINDOWED

	if _window.size != FIXED_SIZE:
		_window.size = FIXED_SIZE

	_pending = false
