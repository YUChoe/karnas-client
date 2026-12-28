class_name PadWalker
extends RefCounted

## 패드로 누르고 있는 동안 한 칸씩 걷기(게임패드 design 3절).
##
## 왼쪽 스틱은 화면 기준이다. 비스듬한 네 방향은 칸 축 하나(오른쪽 위=북, 오른쪽 아래=동,
## 왼쪽 아래=남, 왼쪽 위=서), 똑바른 네 방향은 두 축을 번갈아 걷는다(위=북·서). 칸이 2:1 이라
## 비스듬한 방향의 화면 각은 약 27도다. 여덟 방향은 이 각에 가장 가까운 쪽으로 나눈다.
## 방향 패드는 칸 기준 한 축이다.
##
## 이웃 칸 하나를 보내고 서버가 내 칸을 옮겼다고 알리면(`self_cell` 이 바뀌면) 다음 칸을
## 보낸다. 서버가 300ms 에 한 칸 걸으므로 다음 목표가 다음 걸음 전에 닿는다. 먼 칸을 목표로
## 두지 않으므로 놓으면 마지막 한 칸에서 선다. 출구 칸으로도 그대로 걸어 나간다(owner 결정,
## 지금 키보드와 같다). 새 방에서도 밀고 있으면 이어 걷되, 번갈아 걷기가 들어온 출구 칸을
## 고르지 않게 한다(`entered_room`).

## 보낸 뒤 이만큼 내 칸이 그대로면(응답이 늦거나 지나가던 이가 막음) 같은 걸음을 다시 보낸다.
## 지도에서 막힌 칸은 한 번만 표시하고 되풀이하지 않는다
const STALL_MS := 900

## 화면 각(도) → 칸 걸음. 앞의 것을 먼저 걷고 번갈아 간다
const SECTORS: Array[Dictionary] = [
	{"deg": -26.565, "steps": [Vector2i(0, 1)]},
	{"deg": 26.565, "steps": [Vector2i(1, 0)]},
	{"deg": 153.435, "steps": [Vector2i(0, -1)]},
	{"deg": -153.435, "steps": [Vector2i(-1, 0)]},
	{"deg": 0.0, "steps": [Vector2i(0, 1), Vector2i(1, 0)]},
	{"deg": 90.0, "steps": [Vector2i(1, 0), Vector2i(0, -1)]},
	{"deg": 180.0, "steps": [Vector2i(0, -1), Vector2i(-1, 0)]},
	{"deg": -90.0, "steps": [Vector2i(-1, 0), Vector2i(0, 1)]},
]

## 지금 시각(ms). 테스트가 바꾼다
var now_ms: Callable = Callable(Time, "get_ticks_msec")
## 마지막으로 보낸 걸음 방향. 저절로 고르기가 바라보는 쪽으로 쓴다
var facing := Vector2i(0, -1)

var _key := ""
var _flip := false
var _waiting := false
var _stuck := false
var _from: Variant = null
var _sent_ms := 0
## 이번에 밀고 있는 동안 번갈아 걷기가 고르지 않을 출구 칸(들어온 출구)
var _avoid: Dictionary = {}


## 스틱 벡터의 칸 걸음 후보. 데드존 안이면 빈 배열.
static func screen_steps(stick: Vector2) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if stick == Vector2.ZERO:
		return out
	var angle := rad_to_deg(stick.angle())
	var best: Dictionary = {}
	var best_gap := 999.0
	for sector: Dictionary in SECTORS:
		var gap := absf(wrapf(angle - float(sector.get("deg")), -180.0, 180.0))
		if gap < best_gap:
			best_gap = gap
			best = sector
	var list: Array = best.get("steps", [])
	for step: Vector2i in list:
		out.append(step)
	return out


## 걸음 방향을 바꾸지 않는 열쇠. 방향이 바뀌면 바로 새 걸음을 보낸다.
static func key_of(steps: Array[Vector2i]) -> String:
	return str(steps)


## 한 프레임. `steps` 는 지금 누르는 방향의 걸음 후보(없으면 놓음), `ready` 는 걸음을 보내도
## 되는가(새 방을 그렸고 전환 효과가 끝남), `passable(cell)` 은 지도에서 그 칸으로 갈 수 있는가,
## `occupied(cell)` 은 다른 생물이 지금 그 칸에 서 있는가(지나가면 비므로 `STALL_MS` 마다 다시 본다).
## 돌려주는 것: {"send": 칸} 이면 그 칸으로 `move_to`, {"refuse": 칸} 이면 막힌 칸 표시, 그 밖에는 {}.
func update(
	self_cell: Variant, steps: Array[Vector2i], ready: bool, passable: Callable, occupied: Callable = Callable()
) -> Dictionary:
	var key := key_of(steps)
	if steps.is_empty():
		_key = ""
		_waiting = false
		_stuck = false
		_avoid.clear()
		return {}
	if key != _key:
		_key = key
		_waiting = false
		_stuck = false
	if not ready or not (self_cell is Vector2i):
		return {}
	var cell: Vector2i = self_cell
	if _stuck and self_cell != _from:
		_stuck = false
	if _waiting:
		if self_cell != _from:
			_waiting = false
		elif _now() - _sent_ms >= STALL_MS:
			_waiting = false  # 응답이 늦거나 지나가던 이가 막았다. 같은 방향으로 다시 보낸다
		else:
			return {}
	if _stuck:
		return {}
	var order: Array[Vector2i] = steps.duplicate()
	if order.size() == 2 and _flip:
		order.reverse()
	var crowded := false
	for step: Vector2i in order:
		var target := cell + step
		if not passable.call(target):
			continue
		if order.size() == 2 and _avoid.has(target):
			continue
		if occupied.is_valid() and occupied.call(target):
			crowded = true
			continue
		if order.size() == 2:
			_flip = step == steps[0]
		_waiting = true
		_from = cell
		_sent_ms = _now()
		facing = step
		return {"send": target}
	_from = cell
	if crowded:
		# 누가 서 있다. 보내지 않고 기다렸다가 다시 본다(서버가 돌아가는 길로 헤매지 않게)
		_waiting = true
		_sent_ms = _now()
		return {}
	_stuck = true
	return {"refuse": cell + order[0]}


## 새 방에 들어왔다. 밀고 있으면 이어 걷는다. 내 칸 곁의 출구 칸(들어온 출구)은 이번에
## 밀고 있는 동안 번갈아 걷기가 고르지 않는다.
func entered_room(self_cell: Variant, layout: RoomLayout) -> void:
	_waiting = false
	_stuck = false
	_avoid.clear()
	if not (self_cell is Vector2i) or layout == null:
		return
	var cell: Vector2i = self_cell
	for direction: String in layout.exits:
		var exit_cell: Vector2i = layout.exits[direction]
		if maxi(absi(exit_cell.x - cell.x), absi(exit_cell.y - cell.y)) <= 1:
			_avoid[exit_cell] = true


## 지금 누르고 있는가(걸음을 기다리는 중 포함).
func is_held() -> bool:
	return not _key.is_empty()


func _now() -> int:
	return Protocol.as_int(now_ms.call())
