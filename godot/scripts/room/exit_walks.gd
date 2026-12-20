class_name ExitWalks
extends RefCounted

## 출구로 드나드는 걸음(서버 item 206 몬스터 걷기).
##
## 서버는 출구 칸에 선 엔티티를 보내지 않는다. 출구 앞 칸에서 `entity_leave`(`direction`)가
## 오면 사본에서 빠진 엔티티를 출구 칸까지 한 걸음 걸려 그린 뒤 지우고, `entity_enter` 에
## `from_exit` 가 있으면 그 출구 칸에서 도착 칸으로 한 걸음 걸어 들어오게 그린다. 도착 칸이
## 출구 칸에 이웃하지 않으면(순간 이동, 옛 서버) 그리지 않고 칸에 바로 둔다.

## id → {entity: Dictionary, cell: Vector2i(출구 칸)}
var _leaving: Dictionary = {}


## 상태의 출구 신호를 받는다. layout_of 는 지금 그리는 레이아웃(없으면 null), started 는
## 걸음을 시작했을 때 부른다(화면 갱신)
func connect_to(state: GameStateStore, walks: WalkAnimator, layout_of: Callable, started: Callable) -> void:
	state.entity_walked_in.connect(func(id: String, from_exit: String) -> void:
		if walk_in(walks, layout_of.call(), Protocol.as_dict(state.entities.get(id)), from_exit, state.move_tick_ms):
			started.call())
	state.entity_walked_out.connect(func(entity: Dictionary, direction: String) -> void:
		if walk_out(walks, layout_of.call(), entity, direction, state.move_tick_ms):
			started.call())


## 출구 칸에서 엔티티 칸으로 걸어 들어오는 걸음을 시작한다. 시작했으면 참
func walk_in(walks: WalkAnimator, layout: RoomLayout, entity: Dictionary, from_exit: String,
		tick_ms: int) -> bool:
	var id := Protocol.as_string(entity.get("id"))
	var cell: Variant = IsoGrid.parse_cell(entity.get("cell"))
	_leaving.erase(id)
	var exit_cell: Variant = layout.exits.get(from_exit) if layout != null else null
	if not (exit_cell is Vector2i and cell is Vector2i) or not _adjacent(exit_cell, cell):
		return false
	walks.start(id, IsoGrid.cell_to_local(exit_cell), cell, seconds_of(entity, tick_ms))
	return true


## 사본에서 빠진 엔티티를 그 방향 출구 칸까지 걸린다. 시작했으면 참
func walk_out(walks: WalkAnimator, layout: RoomLayout, entity: Dictionary, direction: String,
		tick_ms: int) -> bool:
	var id := Protocol.as_string(entity.get("id"))
	var cell: Variant = IsoGrid.parse_cell(entity.get("cell"))
	var exit_cell: Variant = layout.exits.get(direction) if layout != null else null
	if id.is_empty() or not (exit_cell is Vector2i and cell is Vector2i) or not _adjacent(exit_cell, cell):
		return false
	_leaving[id] = {"entity": entity, "cell": exit_cell}
	walks.start(id, walks.position_of(id, IsoGrid.cell_to_local(cell)), exit_cell, seconds_of(entity, tick_ms))
	return true


## 나가는 중인 엔티티를 그릴 목록에 더한다. build 는 RoomView._actor(entity, cell, zone, stack)
## 이다. 누를 수 없게 `leaving` 을 단다. 순서는 그리기가 깊이로 정렬한다
func add_actors(actors: Array[Dictionary], build: Callable) -> void:
	for id: Variant in _leaving:
		var leaving := Protocol.as_dict(_leaving[id])
		var entity := Protocol.as_dict(leaving.get("entity"))
		var actor: Dictionary = build.call(entity, leaving.get("cell"), EntityGroups.zone_of(entity), 0)
		actor["leaving"] = true
		actors.append(actor)


func is_leaving(id: String) -> bool:
	return _leaving.has(id)


func is_active() -> bool:
	return not _leaving.is_empty()


## 다 걸은 엔티티를 지운다. 지운 것이 있으면 참
func prune(walks: WalkAnimator) -> bool:
	var done: Array = []
	for id: Variant in _leaving:
		if not walks.is_walking(Protocol.as_string(id)):
			done.append(id)
	for id: Variant in done:
		_leaving.erase(id)
	return not done.is_empty()


func clear() -> void:
	_leaving.clear()


## 걸음 시간(초). 엔티티의 `move_ticks` × 틱 길이
static func seconds_of(entity: Dictionary, tick_ms: int) -> float:
	return maxi(1, Protocol.as_int(entity.get("move_ticks"), 1)) * (tick_ms if tick_ms > 0 else 300) / 1000.0


static func _adjacent(a: Vector2i, b: Vector2i) -> bool:
	return absi(a.x - b.x) + absi(a.y - b.y) == 1
