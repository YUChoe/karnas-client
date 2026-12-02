class_name RoomWipeTimeline
extends RefCounted

## 방 전환 와이프의 진행 상태. 그리기와 떼어 시간과 순서만 다룬다.
##
## 두 진행도(0~1)로 칸의 덮임을 정한다. `cover` 는 덮는 물결, `reveal` 은 걷는
## 물결이다. 칸 높이는 max(덮는 물결 높이, 1 - 걷는 물결 높이)다. 셰이더가 같은
## 식을 쓴다.
##
## 쉬는 상태는 cover=0, reveal=1 이다. 다 덮이면 둘을 0 으로 돌리고 걷기 시작한다.
## 걷는 도중 다시 덮으면 `reveal` 을 그 자리에 멈추고 `cover` 를 올린다. 아직
## 걷히지 않은 칸은 덮인 채 남고 걷힌 칸부터 다시 덮인다. 끊긴 자리가 튀지 않는다.
##
## 새 방은 다 덮인 순간에 그린다(`arrive` 의 콜백). 서버가 늦으면 덮인 채 기다린다.

enum Phase { IDLE, COVERING, HOLDING, REVEALING, UNCOVERING }

## 덮는 물결 길이(초)
const COVER_TIME := 0.25
## 걷는 물결 길이(초)
const REVEAL_TIME := 0.25

var phase := Phase.IDLE
var cover := 0.0
var reveal := 1.0
var cover_time := COVER_TIME
var reveal_time := REVEAL_TIME

## 다 덮이면 부를 것. 새 방을 그린다
var _apply := Callable()
## 새 방이 왔다. 다 덮이면 걷는다
var _arrived := false


func is_active() -> bool:
	return phase != Phase.IDLE


## 이동을 보냈다. 옛 방을 덮는다. 이미 덮는 중이거나 덮여 있으면 그대로 둔다.
func start_cover() -> void:
	if phase == Phase.IDLE or phase == Phase.REVEALING or phase == Phase.UNCOVERING:
		phase = Phase.COVERING


## 새 방이 왔다. 다 덮인 순간에 `apply` 를 부르고 걷는다.
##
## 덮이지 않았으면 덮기부터 한다. 이동 버튼을 거치지 않은 방 바뀜(따라가기,
## 부활)도 같은 길을 탄다. 콜백이 둘 쌓이면 나중 것만 남긴다. 둘 다 지금 방을
## 그리므로 마지막 방이면 된다.
func arrive(apply: Callable = Callable()) -> void:
	_apply = apply
	_arrived = true
	if phase == Phase.HOLDING:
		_begin_reveal()
	else:
		start_cover()


## 이동이 거절되었거나 응답이 없다. 방은 그대로이므로 덮던 것을 거둔다.
##
## 남은 칸 없이 덮던 중이면 거꾸로 걷는다. 이전 효과가 남긴 칸이 있으면 마저
## 덮고 걷는다. 새 방이 이미 와 있으면 아무것도 하지 않는다.
func cancel() -> void:
	if _arrived:
		return
	match phase:
		Phase.COVERING:
			if reveal >= 1.0:
				phase = Phase.UNCOVERING
			else:
				arrive()
		Phase.HOLDING:
			arrive()


## 효과 없이 끝낸다. 효과를 껐거나 화면이 보이지 않을 때 쓴다.
func finish() -> void:
	var apply := _apply
	_reset()
	if apply.is_valid():
		apply.call()


func advance(delta: float) -> void:
	match phase:
		Phase.COVERING:
			cover += delta / cover_time
			if cover >= 1.0:
				# 다 덮고 남은 시간은 걷기에 넘긴다. 프레임 길이에 따라 전체 길이가 늘지 않는다
				var leftover := (cover - 1.0) * cover_time
				cover = 1.0
				if _arrived:
					_begin_reveal()
					advance(leftover)
				else:
					phase = Phase.HOLDING
		Phase.REVEALING:
			reveal = minf(1.0, reveal + delta / reveal_time)
			if reveal >= 1.0:
				_reset()
		Phase.UNCOVERING:
			cover = maxf(0.0, cover - delta / cover_time)
			if cover <= 0.0:
				_reset()


func _begin_reveal() -> void:
	var apply := _apply
	_apply = Callable()
	_arrived = false
	cover = 0.0
	reveal = 0.0
	phase = Phase.REVEALING
	if apply.is_valid():
		apply.call()


func _reset() -> void:
	_apply = Callable()
	_arrived = false
	cover = 0.0
	reveal = 1.0
	phase = Phase.IDLE
