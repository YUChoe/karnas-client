extends TestCase

## 출구로 드나드는 걸음(서버 item 206): `entity_enter.from_exit` 는 출구 칸에서 걸어 들어오고,
## `entity_leave.direction` 은 출구 칸까지 걸어 나간 뒤 사라진다. 몬스터 걸음 `move_ticks` 보간.

const ROOM_ID := "0a1b2c3d-0000-0000-0000-000000000001"
const RAT := "49a55ff4-0000-0000-0000-000000000009"
const ME := "bb000000-0000-0000-0000-000000000005"
const LayoutCase := preload("res://tests/cases/test_room_layout.gd")

var _state: GameStateStore = null
var _dispatcher: Dispatcher = null


func before_each() -> void:
	if _state != null:
		_state.free()
	_state = GameStateStore.new()
	_dispatcher = Dispatcher.new()
	_dispatcher.state = _state


func _send(payload: Dictionary) -> void:
	_dispatcher.handle_frame(JSON.stringify(payload))


## 표본 레이아웃의 출구는 north [4, 8], east [8, 4], south [4, 0] 이다
func _enter_room(entities: Array = []) -> void:
	_send({"type": "welcome", "protocol_version": 1, "channel": "game",
		"features": ["room_cells"], "move_tick_ms": 300})
	_send({"type": "room_info", "room": {"id": ROOM_ID, "x": 0, "y": 0,
		"room_type": "gate", "exits": ["north", "east", "south"],
		"layout": LayoutCase.sample()},
		"self_cell": [4, 1], "time_of_day": "day", "entities": entities})
	_send({"type": "player_state", "player": {"id": ME, "display_name": "Dora", "cell": [4, 1]}})


func _rat(cell: Array, ticks: int = 3) -> Dictionary:
	return {"id": RAT, "kind": "monster", "disposition": "neutral",
		"name": {"en": "Small Rat", "ko": "작은 쥐"}, "cell": cell, "move_ticks": ticks}


func _view() -> RoomView:
	var view := RoomView.new()
	view.size = Vector2(800, 400)
	view.bind(_state, null)
	view.show_room()
	# 탐험 화면(main.gd)처럼 사본이 바뀌면 다시 읽는다
	_state.entities_changed.connect(view.refresh_entities)
	return view


func _near(a: Variant, b: Vector2) -> bool:
	if not (a is Vector2):
		return false
	var point: Vector2 = a
	return point.distance_to(b) < 0.5


func test_from_exit_입장은_출구_칸에서_걸어_들어온다() -> void:
	_enter_room()
	var view := _view()
	var seen: Array = []
	_state.entity_walked_in.connect(func(id: String, from_exit: String) -> void: seen.append([id, from_exit]))
	_send({"type": "entity_enter", "room_id": ROOM_ID, "from_exit": "east", "entity": _rat([7, 4])})
	assert_eq(seen, [[RAT, "east"]])
	assert_true(view.is_walking(RAT))
	assert_true(_near(view.actor_position(RAT), view.cell_position(Vector2i(8, 4))), "출구 칸에서 출발")
	view.advance(0.45)
	assert_true(view.is_walking(RAT), "move_ticks 3 × 300ms 동안 걷는다")
	view.advance(0.5)
	assert_false(view.is_walking(RAT))
	assert_true(_near(view.actor_position(RAT), view.cell_position(Vector2i(7, 4))))
	view.free()


func test_from_exit_가_없거나_출구에_이웃하지_않으면_바로_나타난다() -> void:
	_enter_room()
	var view := _view()
	_send({"type": "entity_enter", "room_id": ROOM_ID, "entity": _rat([7, 4])})
	assert_false(view.is_walking(RAT))
	_send({"type": "entity_leave", "room_id": ROOM_ID, "entity_id": RAT, "direction": null})
	_send({"type": "entity_enter", "room_id": ROOM_ID, "from_exit": "east", "entity": _rat([2, 2])})
	assert_false(view.is_walking(RAT))
	view.free()


func test_direction_퇴장은_출구_칸까지_걸어_나간_뒤_사라진다() -> void:
	_enter_room([_rat([7, 4], 2)])
	var view := _view()
	_send({"type": "entity_leave", "room_id": ROOM_ID, "entity_id": RAT, "direction": "east"})
	assert_false(_state.entities.has(RAT), "사본에서는 바로 빠진다")
	assert_true(view.actor_ids().has(RAT), "화면에는 출구까지 남는다")
	assert_true(view.is_walking(RAT))
	assert_eq(view.entity_at(view.actor_position(RAT)), "", "나가는 중에는 누를 수 없다")
	view.advance(0.3)
	assert_true(view.actor_ids().has(RAT))
	view.advance(0.35)
	assert_false(view.actor_ids().has(RAT))
	view.free()


func test_이동이_아닌_퇴장과_먼_칸_퇴장은_바로_사라진다() -> void:
	_enter_room([_rat([7, 4])])
	var view := _view()
	_send({"type": "entity_leave", "room_id": ROOM_ID, "entity_id": RAT, "direction": null})
	assert_false(view.actor_ids().has(RAT))
	_send({"type": "entity_enter", "room_id": ROOM_ID, "entity": _rat([2, 2])})
	_send({"type": "entity_leave", "room_id": ROOM_ID, "entity_id": RAT, "direction": "east"})
	assert_false(view.actor_ids().has(RAT), "출구 앞 칸이 아니면 걷지 않는다(순간 이동)")
	view.free()


func test_몬스터_걸음은_move_ticks_만큼_보간한다() -> void:
	_enter_room([_rat([3, 3], 3)])
	var view := _view()
	_send({"type": "entity_move", "room_id": ROOM_ID, "tick": 9, "tick_ms": 300,
		"moves": [{"entity_id": RAT, "from": [3, 3], "to": [4, 3]}]})
	view.advance(0.6)
	assert_true(view.is_walking(RAT), "칸당 0.9초")
	view.advance(0.35)
	assert_false(view.is_walking(RAT))
	view.free()


func test_방을_다시_그리면_나가던_엔티티를_지운다() -> void:
	_enter_room([_rat([7, 4])])
	var view := _view()
	_send({"type": "entity_leave", "room_id": ROOM_ID, "entity_id": RAT, "direction": "east"})
	view.show_room()
	assert_false(view.actor_ids().has(RAT))
	view.free()
