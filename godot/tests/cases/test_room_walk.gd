extends TestCase

## 방 안 걷기(아이소 tasks 2.12): entity_move 반영과 보간, move_to 요청, 거절.

const ROOM_ID := "0a1b2c3d-0000-0000-0000-000000000001"
const RAIDER := "49a55ff4-0000-0000-0000-000000000002"
const ME := "bb000000-0000-0000-0000-000000000005"
const LayoutCase := preload("res://tests/cases/test_room_layout.gd")

var _state: GameStateStore = null
var _dispatcher: Dispatcher = null
var _now := 0


func before_each() -> void:
	if _state != null:
		_state.free()
	_state = GameStateStore.new()
	_dispatcher = Dispatcher.new()
	_dispatcher.state = _state
	_now = 10000


func _send(payload: Dictionary) -> void:
	_dispatcher.handle_frame(JSON.stringify(payload))


func _enter_room() -> void:
	_send({"type": "welcome", "protocol_version": 1, "channel": "game",
		"features": ["room_cells"], "move_tick_ms": 300})
	_send({"type": "room_info", "room": {"id": ROOM_ID, "x": 0, "y": 0,
		"room_type": "gate", "exits": ["north", "east", "south"],
		"layout": LayoutCase.sample()},
		"self_cell": [4, 1], "time_of_day": "day",
		"entities": [{"id": RAIDER, "kind": "monster", "disposition": "hostile",
			"name": {"en": "Raider", "ko": "약탈자"}, "cell": [2, 5]}]})
	_send({"type": "player_state", "player": {"id": ME, "display_name": "Dora", "cell": [4, 1]}})


func _move(entity_id: String, from: Array, to: Array, room_id: String = ROOM_ID) -> void:
	_send({"type": "entity_move", "room_id": room_id, "tick": 7, "tick_ms": 200,
		"moves": [{"entity_id": entity_id, "from": from, "to": to}]})


func _view() -> RoomView:
	var view := RoomView.new()
	view.size = Vector2(800, 400)
	view.bind(_state, null)
	view.show_room()
	view.walker().now_ms = func() -> int: return _now
	return view


func _click(view: RoomView, cell: Vector2i) -> void:
	for pressed: bool in [true, false]:
		var button := InputEventMouseButton.new()
		button.button_index = MOUSE_BUTTON_LEFT
		button.pressed = pressed
		button.position = view.cell_position(cell)
		view._gui_input(button)


# 상태 반영

func test_entity_move_는_계약_타입이다() -> void:
	assert_true(Protocol.SERVER_TYPES.has(Protocol.ENTITY_MOVE))


func test_걸음이_칸에_반영된다() -> void:
	_enter_room()
	var seen: Array = []
	_state.entities_moved.connect(func(moves: Array, tick_ms: int) -> void:
		seen.append([moves.size(), tick_ms]))
	_move(RAIDER, [2, 5], [3, 5])
	_move(ME, [4, 1], [4, 2])
	assert_eq(Protocol.as_dict(_state.entities[RAIDER]).get("cell"), [3, 5])
	assert_eq(_state.self_cell, Vector2i(4, 2))
	assert_eq(seen, [[1, 200], [1, 200]])


func test_다른_방과_모르는_주체의_걸음은_버린다() -> void:
	_enter_room()
	var seen: Array[int] = []
	_state.entities_moved.connect(func(_m: Array, _t: int) -> void: seen.append(1))
	_move(RAIDER, [2, 5], [3, 5], "other-room")
	_move("nobody", [1, 1], [1, 2])
	assert_eq(IsoGrid.parse_cell(Protocol.as_dict(_state.entities[RAIDER]).get("cell")), Vector2i(2, 5))
	assert_eq(seen.size(), 0)


func test_자신의_entity_update_칸은_재동기화하지_않는다() -> void:
	_enter_room()
	var resync: Array[String] = []
	_state.resync_required.connect(func(reason: String) -> void: resync.append(reason))
	_send({"type": "entity_update", "entity_id": ME, "changes": {"cell": [5, 5]}})
	assert_eq(_state.self_cell, Vector2i(5, 5))
	assert_eq(resync.size(), 0)


# 보간

func test_틱_동안_이전_칸에서_새_칸으로_옮겨_그린다() -> void:
	var walks := WalkAnimator.new()
	var from := IsoGrid.cell_to_local(Vector2i(2, 5))
	var to := IsoGrid.cell_to_local(Vector2i(3, 5))
	walks.start("a", from, Vector2i(3, 5), 0.2)
	walks.advance(0.1)
	assert_true(walks.position_of("a", to).distance_to(from.lerp(to, 0.5)) < 0.01)
	assert_true(absf(walks.bob_of("a") - WalkAnimator.BOB_HEIGHT) < 0.01, "가운데에서 가장 높다")
	walks.advance(0.11)
	assert_false(walks.is_walking("a"))
	assert_eq(walks.position_of("a", to), to)


func test_걷는_도중_다음_걸음은_지금_자리에서_이어_간다() -> void:
	var walks := WalkAnimator.new()
	var a := IsoGrid.cell_to_local(Vector2i(2, 5))
	var b := IsoGrid.cell_to_local(Vector2i(3, 5))
	walks.start("a", a, Vector2i(3, 5), 0.2)
	walks.advance(0.05)
	var mid := walks.position_of("a", b)
	walks.start("a", b, Vector2i(4, 5), 0.2)
	assert_true(walks.position_of("a", b).distance_to(mid) < 0.01)


func test_서버_칸과_어긋나면_스냅한다() -> void:
	var walks := WalkAnimator.new()
	walks.start("a", Vector2.ZERO, Vector2i(3, 5), 0.2)
	walks.start("b", Vector2.ZERO, Vector2i(1, 1), 0.2)
	walks.keep_matching({"a": Vector2i(3, 5), "b": Vector2i(6, 6)})
	assert_true(walks.is_walking("a"))
	assert_false(walks.is_walking("b"))


func test_아이소가_걸음을_받아_걷고_멈춘다() -> void:
	_enter_room()
	var view := _view()
	_move(RAIDER, [2, 5], [3, 5])
	assert_true(view.is_walking(RAIDER))
	view.advance(0.25)
	assert_false(view.is_walking(RAIDER))
	view.free()


# 요청

func test_빈_칸을_누르면_move_to_목표를_보낸다() -> void:
	_enter_room()
	var view := _view()
	var sent: Array[Vector2i] = []
	view.cell_requested.connect(func(cell: Vector2i) -> void: sent.append(cell))
	_click(view, Vector2i(6, 2))
	assert_eq(sent, [Vector2i(6, 2)])
	assert_eq(view.walker().destination, Vector2i(6, 2))
	view.free()


func test_연속으로_누르면_간격을_두고_마지막_칸만_보낸다() -> void:
	_enter_room()
	var view := _view()
	var sent: Array[Vector2i] = []
	view.cell_requested.connect(func(cell: Vector2i) -> void: sent.append(cell))
	_click(view, Vector2i(6, 2))
	_now += 30
	_click(view, Vector2i(6, 3))
	_now += 30
	_click(view, Vector2i(7, 3))
	assert_eq(sent, [Vector2i(6, 2)], "간격 안")
	view.advance(0.01)
	assert_eq(sent.size(), 1, "아직 간격 안")
	_now += RoomWalker.MIN_GAP_MS
	view.advance(0.01)
	assert_eq(sent, [Vector2i(6, 2), Vector2i(7, 3)])
	view.free()


func test_막힌_칸은_보내지_않고_안내한다() -> void:
	_enter_room()
	var view := _view()
	var sent: Array[Vector2i] = []
	var notices: Array[String] = []
	view.cell_requested.connect(func(cell: Vector2i) -> void: sent.append(cell))
	view.notice_requested.connect(func(key: String, _p: Dictionary) -> void: notices.append(key))
	# 계약 예시에서 (0, 4) 는 막힌 칸이다
	_click(view, Vector2i(0, 4))
	assert_eq(sent.size(), 0)
	assert_eq(notices, [RoomView.NOTICE_UNREACHABLE])
	view.free()


func test_서버가_갈_수_없다고_하면_목표를_지우고_안내한다() -> void:
	_enter_room()
	var view := _view()
	var notices: Array[String] = []
	view.notice_requested.connect(func(key: String, _p: Dictionary) -> void: notices.append(key))
	_click(view, Vector2i(6, 2))
	view._on_request_rejected(3, {"verb": "move_to", "reason_code": "NOT_APPLICABLE"})
	assert_eq(view.walker().destination, null)
	assert_eq(notices, [RoomView.NOTICE_UNREACHABLE])
	# 다른 동사의 거절은 건드리지 않는다
	_now += 1000
	_click(view, Vector2i(6, 3))
	view._on_request_rejected(4, {"verb": "talk", "reason_code": "NOT_APPLICABLE"})
	assert_eq(view.walker().destination, Vector2i(6, 3))
	view.free()


func test_목표에_닿으면_목표를_지운다() -> void:
	_enter_room()
	var view := _view()
	_click(view, Vector2i(4, 2))
	_move(ME, [4, 1], [4, 2])
	assert_eq(view.walker().destination, null)
	view.free()


# 미리보기 경로

func test_경로는_막힌_칸과_다른_주체를_돌아간다() -> void:
	var layout := RoomLayout.parse(LayoutCase.sample())
	var occupied := {Vector2i(1, 4): true}
	var path := RoomWalker.find_path(layout, Vector2i(1, 3), Vector2i(1, 5), occupied)
	assert_false(path.has(Vector2i(1, 4)), "점유 칸")
	assert_false(path.has(Vector2i(0, 4)), "막힌 칸")
	assert_eq(path[path.size() - 1], Vector2i(1, 5))
	for i: int in range(1, path.size()):
		assert_eq((path[i] - path[i - 1]).abs().x + (path[i] - path[i - 1]).abs().y, 1)


func test_출구_칸은_목표일_때만_지난다() -> void:
	var layout := RoomLayout.parse(LayoutCase.sample())
	var to_exit := RoomWalker.find_path(layout, Vector2i(4, 6), Vector2i(4, 8), {})
	assert_eq(to_exit, [Vector2i(4, 7), Vector2i(4, 8)] as Array[Vector2i])
	var along := RoomWalker.find_path(layout, Vector2i(3, 8), Vector2i(5, 8), {})
	assert_false(along.has(Vector2i(4, 8)), "출구 칸을 지나지 않는다")


func test_닿을_수_없으면_빈_경로다() -> void:
	var layout := RoomLayout.parse(LayoutCase.sample())
	var walls := {Vector2i(7, 8): true, Vector2i(8, 7): true}
	assert_eq(RoomWalker.find_path(layout, Vector2i(4, 4), Vector2i(8, 8), walls).size(), 0)
	assert_eq(RoomWalker.find_path(layout, Vector2i(4, 4), Vector2i(0, 4), {}).size(), 0)


func test_방향키와_WASD_는_이웃_칸이다() -> void:
	var cases := {KEY_UP: Vector2i(0, 1), KEY_W: Vector2i(0, 1), KEY_S: Vector2i(0, -1),
		KEY_RIGHT: Vector2i(1, 0), KEY_A: Vector2i(-1, 0), KEY_Q: Vector2i.ZERO}
	for code: Variant in cases:
		var key := InputEventKey.new()
		key.keycode = code
		key.pressed = true
		assert_eq(RoomWalker.step_for(key), cases[code], "%s" % code)
	var released := InputEventKey.new()
	released.keycode = KEY_W
	assert_eq(RoomWalker.step_for(released), Vector2i.ZERO, "뗀 키")


# 따라가기와 멈춤(item 62 후속)

func _centre_gap(view: RoomView, cell_foot: Vector2) -> float:
	var screen := IsoCamera.transform(view.view_offset()) * RoomCamera.body_of(cell_foot)
	return screen.distance_to(view.size * 0.5)


func test_걷는_동안_내_캐릭터를_가운데에_둔다() -> void:
	_enter_room()
	var view := _view()
	_move(ME, [4, 1], [4, 2])
	view.advance(0.1)
	var a := IsoGrid.cell_to_local(Vector2i(4, 1))
	var b := IsoGrid.cell_to_local(Vector2i(4, 2))
	assert_true(_centre_gap(view, a.lerp(b, 0.5)) < 0.5, "걸음 가운데")
	view.advance(0.2)
	assert_true(_centre_gap(view, b) < 0.5, "걸음 끝")
	view.free()


func test_끌면_멈췄다가_다음_걸음에_다시_따라간다() -> void:
	_enter_room()
	var view := _view()
	_move(ME, [4, 1], [4, 2])
	view.advance(0.3)
	for pressed: bool in [true, false]:
		var button := InputEventMouseButton.new()
		button.button_index = MOUSE_BUTTON_LEFT
		button.pressed = pressed
		button.position = Vector2(400, 200)
		if pressed:
			view._gui_input(button)
			var motion := InputEventMouseMotion.new()
			motion.position = Vector2(250, 120)
			view._gui_input(motion)
		else:
			button.position = Vector2(250, 120)
			view._gui_input(button)
	var b := IsoGrid.cell_to_local(Vector2i(4, 2))
	assert_true(_centre_gap(view, b) > 50.0, "끌어 둔 자리")
	_move(ME, [4, 2], [4, 3])
	view.advance(0.3)
	assert_true(_centre_gap(view, IsoGrid.cell_to_local(Vector2i(4, 3))) < 0.5, "다시 가운데")
	view.free()


func test_막혀_멈추면_목표를_지우고_알린다() -> void:
	_enter_room()
	var view := _view()
	var stopped: Array[int] = []
	_state.self_walk_stopped.connect(func() -> void: stopped.append(1))
	_click(view, Vector2i(6, 2))
	_send({"type": "entity_update", "entity_id": ME, "changes": {"cell": [5, 1]}})
	assert_eq(stopped.size(), 1)
	assert_eq(view.walker().destination, null)
	view.free()


func test_멈추면_기다리던_이동_기록을_버린다() -> void:
	var log := ActionLog.new()
	log.on_sent(3, ActionLog.VERB_MOVE, "", {"direction": "east"}, _state)
	log.forget_moves()
	assert_eq(log.on_room_changed({"x": 1, "y": 0, "room_type": "road"}), {})


func test_기력이_모자라_멈추면_목표를_지우고_알린다() -> void:
	_enter_room()
	var view := _view()
	var stopped: Array[int] = []
	_state.self_walk_stopped.connect(func() -> void: stopped.append(1))
	_click(view, Vector2i(4, 8))
	_send({"type": "event", "category": "system",
		"message": {"key": "system.stamina_exhausted", "params": {}}})
	assert_eq(stopped.size(), 1)
	assert_eq(view.walker().destination, null)
	# 다른 이벤트는 걸음을 멈춘 것으로 보지 않는다
	_send({"type": "event", "category": "movement",
		"message": {"key": "movement.no_exit", "params": {"direction": "west"}}})
	assert_eq(stopped.size(), 1)
	view.free()
