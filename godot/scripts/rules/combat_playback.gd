class_name CombatPlayback
extends RefCounted

## 전투 화면이 받은 `combat_state` 와 전투 이벤트를 순서대로 잠깐 늦춰 그리는 줄(item 194).
##
## 서버는 내 행동의 결과 이벤트와 "다음은 몹 차례" 인 `combat_state` 를 한 번에 보내고, 몹의 행동은
## 3초 틱에 이벤트와 다음 차례 `combat_state` 를 한꺼번에 보낸다. 그대로 그리면 "몹의 차례" 가 한 프레임
## 보이고 곧바로 결과가 덮는다. 차례가 바뀐 `combat_state` 를 그린 뒤에는 중앙 표시가 보일 시간만큼
## 다음 항목을 붙잡는다. 항목은 들어온 순서대로 그리므로 이벤트와 상태의 앞뒤는 바뀌지 않는다.
##
## 줄이 비어 있고 붙잡는 시간이 없으면 들어온 항목은 곧바로 그린다. 시간은 호출하는 쪽이 `advance` 로
## 흘린다(시험이 시계를 정한다).

## 이 수를 넘게 밀리면(재접속 직후 등) 기다리지 않고 모두 그린다
const MAX_BACKLOG := 12

## 항목 하나를 그리고 붙잡을 초를 돌려주는 함수. `(item: Dictionary) -> float`
var _play: Callable
var _items: Array[Dictionary] = []
var _hold := 0.0


func _init(play: Callable) -> void:
	_play = play


## 항목을 줄 끝에 넣는다. 바로 그릴 수 있으면 그린다.
func push(item: Dictionary) -> void:
	_items.append(item)
	if _items.size() > MAX_BACKLOG:
		flush()
		return
	_drain()


## 시간을 흘린다.
func advance(delta: float) -> void:
	if _hold > 0.0:
		_hold -= delta
	_drain()


## 기다리지 않고 남은 항목을 모두 그린다.
func flush() -> void:
	_hold = 0.0
	while not _items.is_empty():
		var item: Dictionary = _items.pop_front()
		_play.call(item)
	_hold = 0.0


## 그릴 항목도 붙잡는 시간도 없다.
func is_idle() -> bool:
	return _items.is_empty() and _hold <= 0.0


## 남은 항목 수. 시험이 쓴다.
func pending() -> int:
	return _items.size()


## `snapshot` 이 새 차례의 시작인지. 전투가 바뀌었거나 행동 일련번호(`turn_number`)나 차례가
## 직전과 다르면 참이다. 같은 몹이 연속으로 행동해도 일련번호가 오르므로 차례마다 참이다.
## 끝난 상태와 차례 없는 상태는 거짓이다.
static func turn_started(previous: Dictionary, snapshot: Dictionary) -> bool:
	if snapshot.is_empty() or Protocol.as_bool(snapshot.get("is_over")):
		return false
	if Protocol.as_string(snapshot.get("current_turn")).is_empty():
		return false
	if Protocol.as_string(previous.get("combat_id")) != Protocol.as_string(snapshot.get("combat_id")):
		return true
	if Protocol.as_string(previous.get("current_turn")) != Protocol.as_string(snapshot.get("current_turn")):
		return true
	return snapshot.has("turn_number") and Protocol.as_int(previous.get("turn_number")) != Protocol.as_int(snapshot.get("turn_number"))


func _drain() -> void:
	while _hold <= 0.0 and not _items.is_empty():
		var item: Dictionary = _items.pop_front()
		_hold = maxf(Protocol.as_float(_play.call(item)), 0.0)
