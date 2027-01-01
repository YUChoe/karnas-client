class_name WalkAnimator
extends RefCounted

## `entity_move` 걸음의 화면 보간(아이소 tasks 2.12).
##
## 서버가 칸을 정하고 클라이언트는 `tick_ms` 동안 이전 칸에서 새 칸으로 옮겨
## 그리기만 한다. 예측 이동은 없다. 걷는 도중 다음 걸음이 오면 지금 그리는 자리에서
## 이어 간다. 좌표는 `IsoGrid` 로컬 좌표다.

## 걸음 한 번에 몸이 뜨는 높이(px). 걷는 모습을 보인다
const BOB_HEIGHT := 4.0

## id → {from: Vector2, to: Vector2, cell: Vector2i, elapsed: float, duration: float}
var _walks: Dictionary = {}
## id → 마지막 걸음의 화면 방향(to - from). 걸음이 끝나도 남는다(3D 외형이 그 방향을 본다)
var _facing: Dictionary = {}
## id → 잠깐 돌아본 화면 방향(`RoomFacing`). 걸으면 지워지고, 거두면 `_facing` 으로 돌아간다
var _turned: Dictionary = {}


## 걸음을 시작한다. 이미 걷는 중이면 지금 자리에서 출발한다.
func start(id: String, from: Vector2, cell: Vector2i, seconds: float) -> void:
	var to := IsoGrid.cell_to_local(cell)
	if not to.is_equal_approx(from):
		_facing[id] = to - from
		_turned.erase(id)
	_walks[id] = {
		"from": position_of(id, from),
		"to": to,
		"cell": cell,
		"elapsed": 0.0,
		"duration": maxf(seconds, 0.001),
	}


func advance(delta: float) -> void:
	for id: Variant in _walks.keys():
		var walk: Dictionary = _walks[id]
		walk["elapsed"] = Protocol.as_float(walk.get("elapsed")) + delta
		if Protocol.as_float(walk.get("elapsed")) >= Protocol.as_float(walk.get("duration")):
			_walks.erase(id)


func is_active() -> bool:
	return not _walks.is_empty()


func is_walking(id: String) -> bool:
	return _walks.has(id)


## 지금 그릴 발 위치. 걷지 않으면 `rest` 를 그대로 돌려준다.
func position_of(id: String, rest: Vector2) -> Vector2:
	if not _walks.has(id):
		return rest
	var walk: Dictionary = _walks[id]
	var from: Vector2 = walk.get("from")
	var to: Vector2 = walk.get("to")
	return from.lerp(to, _progress(walk))


## 걷는 동안 몸이 뜨는 높이. 걸음 가운데에서 가장 높다.
func bob_of(id: String) -> float:
	if not _walks.has(id):
		return 0.0
	return sin(_progress(Protocol.as_dict(_walks[id])) * PI) * BOB_HEIGHT


## 보는 쪽(화면): 돌아본 쪽, 없으면 마지막 걸음 방향. 걸은 적이 없으면 Vector2.ZERO(기본 방향)
func facing_of(id: String) -> Vector2:
	return _turned.get(id, _facing.get(id, Vector2.ZERO))


## 걷지 않고 볼 쪽을 정한다. ZERO 면 기본 방향
func face(id: String, facing: Vector2) -> void:
	_put(_facing, id, facing)


## 잠깐 돌아본다. ZERO 면 원래 보던 쪽으로 돌아간다
func turn(id: String, facing: Vector2) -> void:
	_put(_turned, id, facing)


static func _put(into: Dictionary, id: String, facing: Vector2) -> void:
	if facing == Vector2.ZERO:
		into.erase(id)
	else:
		into[id] = facing


## 서버 칸과 어긋난 걸음을 버린다(`entity_update`·`room_info` 로 맞춘 경우 스냅).
## cells: id → 지금 칸. 없는 id 도 버린다.
func keep_matching(cells: Dictionary) -> void:
	for id: Variant in _walks.keys():
		var walk: Dictionary = _walks[id]
		if not cells.has(id) or cells[id] != walk.get("cell"):
			_walks.erase(id)
	# 방에서 나간 사람이 다시 들어오면 기본 방향부터다
	for id: Variant in _facing.keys():
		if not cells.has(id):
			_facing.erase(id)


## 걸음을 끝 칸으로 맞춘다. 보는 쪽은 남는다
func stop() -> void:
	_walks.clear()


func clear() -> void:
	_walks.clear()
	_facing.clear()
	_turned.clear()


static func _progress(walk: Dictionary) -> float:
	var duration := Protocol.as_float(walk.get("duration"), 1.0)
	return clampf(Protocol.as_float(walk.get("elapsed")) / duration, 0.0, 1.0)
