class_name RoomWalker
extends RefCounted

## 빈 칸 누르기 → `move_to` 요청과 목적지, 경로 미리보기(아이소 tasks 2.12).
##
## 위치는 서버가 정한다. 클라이언트는 목표만 보내고 미리보기 선을 그린다. 새
## `move_to` 는 서버에서 이전 목표를 대체하므로 연속으로 누르면 마지막 칸이 이긴다.
## 서버 상한(초당 10건, 넘으면 `COOLDOWN`) 아래로 `MIN_GAP_MS` 마다 한 건만 보내고,
## 그 사이에 누른 칸은 기다렸다가 마지막 것 하나만 보낸다.

## 목표 칸을 보낸다. 받는 쪽이 `move_to` 를 보낸다
signal requested(cell: Vector2i)

const VERB_MOVE_TO := "move_to"
const MIN_GAP_MS := 150
## 경로 탐색 순서. 서버 BFS 와 같은 북·동·남·서다(design 5.6)
const STEPS: Array[Vector2i] = [Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, 0)]

## 지금 시각(ms). 테스트가 바꾼다
var now_ms: Callable = Callable(Time, "get_ticks_msec")
## 가고 있는 목표 칸. 없으면 null
var destination: Variant = null

var _pending: Variant = null
var _last_sent_ms := -1000000


## 칸을 눌렀다. 간격 안이면 미뤘다가 `tick` 에서 보낸다.
func request(cell: Vector2i) -> void:
	destination = cell
	if _now() - _last_sent_ms >= MIN_GAP_MS:
		_send(cell)
	else:
		_pending = cell


## 미룬 요청이 있고 간격이 지났으면 보낸다. 매 프레임 부른다.
func tick() -> void:
	if _pending is Vector2i and _now() - _last_sent_ms >= MIN_GAP_MS:
		var cell: Vector2i = _pending
		_send(cell)


## 눌린 키의 칸 방향(북 +cy). 방향 키가 아니거나 뗀 키면 ZERO.
static func step_for(event: InputEvent) -> Vector2i:
	if not (event is InputEventKey):
		return Vector2i.ZERO
	var key: InputEventKey = event
	if not key.pressed or key.echo:
		return Vector2i.ZERO
	match key.keycode:
		KEY_UP, KEY_W:
			return Vector2i(0, 1)
		KEY_DOWN, KEY_S:
			return Vector2i(0, -1)
		KEY_RIGHT, KEY_D:
			return Vector2i(1, 0)
		KEY_LEFT, KEY_A:
			return Vector2i(-1, 0)
	return Vector2i.ZERO


func has_pending() -> bool:
	return _pending != null


## 서버가 갈 수 없다고 했다. 목표와 선을 지운다.
func reject() -> void:
	destination = null
	_pending = null


## 내 칸이 목표에 닿았으면 목표를 지운다.
func arrive(self_cell: Variant) -> void:
	if destination != null and destination == self_cell:
		destination = null


func clear() -> void:
	destination = null
	_pending = null


## 미리보기 경로. 출발 칸은 빼고 목표 칸까지다. 길이 없으면 빈 배열.
##
## 막힌 칸과 `occupied`(다른 이동 주체가 선 칸)는 지나지 않는다. 출구 칸은 목표일
## 때만 들어간다. 서버가 막힘에 따라 다시 짜므로 미리보기일 뿐이다.
static func find_path(
	layout: RoomLayout, start: Vector2i, goal: Vector2i, occupied: Dictionary
) -> Array[Vector2i]:
	var empty: Array[Vector2i] = []
	if start == goal or not IsoGrid.in_bounds(goal) or layout.is_blocked(goal):
		return empty
	var came: Dictionary = {start: start}
	var queue: Array[Vector2i] = [start]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		if cell == goal:
			break
		for step: Vector2i in STEPS:
			var next := cell + step
			if came.has(next) or not _passable(layout, next, goal, occupied):
				continue
			came[next] = cell
			queue.append(next)
	if not came.has(goal):
		return empty
	var path: Array[Vector2i] = []
	var at := goal
	while at != start:
		path.push_front(at)
		at = came[at]
	return path


static func _passable(
	layout: RoomLayout, cell: Vector2i, goal: Vector2i, occupied: Dictionary
) -> bool:
	if not IsoGrid.in_bounds(cell) or layout.is_blocked(cell) or occupied.has(cell):
		return false
	return cell == goal or layout.exit_at(cell).is_empty()


func _send(cell: Vector2i) -> void:
	_pending = null
	_last_sent_ms = _now()
	requested.emit(cell)


func _now() -> int:
	return Protocol.as_int(now_ms.call())
