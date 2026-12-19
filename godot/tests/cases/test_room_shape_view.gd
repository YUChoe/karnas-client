extends TestCase

## 막힌 칸 덩어리로 좁힌 방(item 175)에서 카메라·누르기·경로 미리보기.

const ROOM_ID := "0a1b2c3d-0000-0000-0000-000000000175"
const NPC := "49a55ff4-0000-0000-0000-000000000175"
const ME := "bb000000-0000-0000-0000-000000000175"
const ShapeCase := preload("res://tests/cases/test_room_shape.gd")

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


## 넬의 잡화점 시험 모양(`test_room_shape.gd` SHOP)
func _layout_doc() -> Dictionary:
	var blocked: Array = []
	for i: int in range(ShapeCase.SHOP.size()):
		for cx: int in range(9):
			if ShapeCase.SHOP[i][cx] == "#":
				blocked.append([cx, 8 - i])
	return {
		"version": 1, "size": [9, 9], "floor": "building",
		"walls": {"style": "stone", "front": "low"},
		"exits": {"west": [0, 4], "east": [8, 4], "south": [4, 0]},
		"blocked": blocked, "passage": null, "entry": [4, 3], "props": [],
	}


func _enter(self_cell: Array) -> RoomView:
	_send({"type": "welcome", "protocol_version": 1, "channel": "game",
		"features": ["room_cells"], "move_tick_ms": 300})
	_send({"type": "room_info", "room": {"id": ROOM_ID, "x": -8, "y": -3,
		"room_type": "building", "exits": ["west", "east", "south"], "layout": _layout_doc()},
		"self_cell": self_cell, "time_of_day": "day",
		"entities": [{"id": NPC, "kind": "monster", "disposition": "friendly",
			"name": {"en": "Nell", "ko": "넬"}, "cell": [4, 5]}]})
	_send({"type": "player_state", "player": {"id": ME, "display_name": "Dora", "cell": self_cell}})
	var view := RoomView.new()
	view.size = Vector2(800, 400)
	view.bind(_state, null)
	view.show_room()
	return view


func _click(view: RoomView, cell: Vector2i) -> void:
	for pressed: bool in [true, false]:
		var button := InputEventMouseButton.new()
		button.button_index = MOUSE_BUTTON_LEFT
		button.pressed = pressed
		button.position = view.cell_position(cell)
		view._gui_input(button)


func test_좁힌_방에서도_내_캐릭터가_가운데다() -> void:
	for cell: Array in [[4, 3], [1, 1], [7, 5]]:
		var view := _enter(cell)
		var at := view.cell_position(Vector2i(cell[0], cell[1]))
		var gap := (at - Vector2(0, RoomPainter.ACTOR_HEIGHT * 0.5)).distance_to(view.size * 0.5)
		assert_true(gap < 0.01, "%s %s" % [cell, gap])
		view.free()


func test_덩어리_칸을_누르면_걷지_않고_안내한다() -> void:
	var view := _enter([4, 3])
	var sent: Array[Vector2i] = []
	var notices: Array[String] = []
	view.cell_requested.connect(func(cell: Vector2i) -> void: sent.append(cell))
	view.notice_requested.connect(func(key: String, _p: Dictionary) -> void: notices.append(key))
	_click(view, Vector2i(4, 7))
	_click(view, Vector2i(0, 0))
	assert_eq(sent.size(), 0)
	assert_eq(notices, [RoomView.NOTICE_UNREACHABLE, RoomView.NOTICE_UNREACHABLE])
	_click(view, Vector2i(2, 2))
	assert_eq(sent, [Vector2i(2, 2)] as Array[Vector2i], "방 칸은 그대로 걷는다")
	view.free()


func test_바닥이_없는_문_칸을_눌러도_그_방향으로_나간다() -> void:
	var view := _enter([4, 3])
	var exits: Array[String] = []
	view.exit_requested.connect(func(direction: String) -> void: exits.append(direction))
	_click(view, Vector2i(0, 4))
	_click(view, Vector2i(4, 0))
	assert_eq(exits, ["west", "south"])
	view.free()


func test_경로_미리보기는_덩어리를_돌아간다() -> void:
	var view := _enter([1, 1])
	var layout := RoomLayout.parse(_layout_doc())
	var path := RoomWalker.find_path(layout, Vector2i(1, 1), Vector2i(7, 5), {})
	assert_false(path.is_empty())
	for cell: Vector2i in path:
		assert_false(layout.solid.has(cell), "%s" % cell)
		assert_true(layout.is_room_cell(cell))
	# 덩어리 칸은 목표가 될 수 없다
	assert_eq(RoomWalker.find_path(layout, Vector2i(1, 1), Vector2i(4, 7), {}).size(), 0)
	view.free()


func test_덩어리_경계_벽을_깊이_정렬에_넣는다() -> void:
	var view := _enter([4, 3])
	var walls := RoomArt.sorted_walls(RoomLayout.parse(_layout_doc()))
	assert_false(walls.is_empty())
	for item: Dictionary in walls:
		assert_true(item.has("wall"))
		assert_ne(Protocol.as_int(item.get("order")), 0)
	assert_eq(view.actor_ids().size(), 2, "NPC 와 나")
	view.free()
