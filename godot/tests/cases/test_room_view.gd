extends TestCase

## 선택 기능 협상과 아이소 화면 상태(아이소 tasks 1.3 의 클라이언트 몫, 1.7).

const ROOM_ID := "0a1b2c3d-0000-0000-0000-000000000001"
const RAIDER := "49a55ff4-0000-0000-0000-000000000002"
const SCROLL := "cf65f7f3-0000-0000-0000-000000000003"
const GHOST := "aa000000-0000-0000-0000-000000000004"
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


func _welcome(features: Variant) -> Dictionary:
	var payload: Dictionary = {
		"type": "welcome", "protocol_version": 1, "channel": "game",
		"server_version": "test",
	}
	if features != null:
		payload["features"] = features
		payload["move_tick_ms"] = 300
	return payload


func _room_info() -> Dictionary:
	return {
		"type": "room_info",
		"room": {
			"id": ROOM_ID, "x": 0, "y": 7, "room_type": "gate",
			"exits": ["north", "east", "south"], "blocked_exits": ["west"],
			"has_passage": true,
			"layout": LayoutCase.sample(),
		},
		"self_cell": [4, 1],
		"time_of_day": "day",
		"entities": [
			{"id": RAIDER, "kind": "monster", "disposition": "hostile",
				"name": {"en": "Raider", "ko": "약탈자"}, "cell": [2, 5]},
			{"id": SCROLL, "kind": "object", "name": {"en": "Scroll", "ko": "두루마리"},
				"cell": [2, 5]},
			# 칸이 없는 엔티티는 목록에만 있다
			{"id": GHOST, "kind": "monster", "disposition": "neutral",
				"name": {"en": "Rat", "ko": "쥐"}, "cell": null},
		],
	}


func _player_state(cell: Variant) -> Dictionary:
	return {
		"type": "player_state",
		"player": {"id": ME, "display_name": "Dora", "cell": cell},
	}


# 협상

func test_옛_서버에는_features_를_보내지_않는다() -> void:
	_send(_welcome(null))
	assert_eq(_state.server_features, [])
	var fields := LoginFlow.login_fields("dora", "pw", _state)
	assert_false(fields.has("features"))
	assert_eq(fields.get("username"), "dora")


func test_새_서버에는_room_cells_를_선언한다() -> void:
	_send(_welcome(["room_cells", "future_thing"]))
	assert_true(_state.has_feature(Protocol.FEATURE_ROOM_CELLS))
	assert_eq(_state.move_tick_ms, 300)
	var fields := LoginFlow.login_fields("dora", "pw", _state)
	# 모르는 이름은 선언하지 않는다
	assert_eq(fields.get("features"), ["room_cells"])


func test_재연결한_서버가_옛_서버면_기능을_지운다() -> void:
	_send(_welcome(["room_cells"]))
	_send(_welcome(null))
	assert_false(_state.has_feature(Protocol.FEATURE_ROOM_CELLS))
	assert_eq(_state.move_tick_ms, 0)


func test_상태_저장소_없이도_로그인_본문을_만든다() -> void:
	assert_false(LoginFlow.login_fields("a", "b", null).has("features"))


# 자신의 칸

func test_자신의_칸은_room_info_와_player_state_가_채운다() -> void:
	_send(_room_info())
	assert_eq(_state.self_cell, Vector2i(4, 1))
	_send(_player_state([5, 2]))
	assert_eq(_state.self_cell, Vector2i(5, 2))
	_send(_player_state(null))
	assert_eq(_state.self_cell, null)


func test_cell_이_없는_player_state_는_칸을_건드리지_않는다() -> void:
	_send(_room_info())
	_send({"type": "player_state", "player": {"id": ME}})
	assert_eq(_state.self_cell, Vector2i(4, 1))


# 아이소 화면

func test_기능이_없으면_아이소를_쓰지_않는다() -> void:
	_send(_welcome(null))
	_send(_room_info())
	assert_false(RoomView.available(_state))
	var view := _view()
	assert_false(view.visible)
	assert_eq(view.actor_ids(), [])
	view.free()


func test_레이아웃이_없으면_아이소를_쓰지_않는다() -> void:
	_send(_welcome(["room_cells"]))
	var info := _room_info()
	Protocol.as_dict(info.get("room")).erase("layout")
	_send(info)
	assert_false(RoomView.available(_state))


func test_칸이_있는_엔티티와_자신을_그린다() -> void:
	var view := _ready_view()
	assert_true(view.visible)
	var ids := view.actor_ids()
	assert_true(ids.has(RAIDER), "약탈자")
	assert_true(ids.has(SCROLL), "두루마리")
	assert_false(ids.has(GHOST), "칸 없음")
	assert_true(ids.has(ME), "자신")
	# 같은 칸이면 물건을 먼저 그린다. 자신 (4,1) 은 (2,5) 보다 앞이다
	assert_true(ids.find(SCROLL) < ids.find(RAIDER))
	assert_true(ids.find(RAIDER) < ids.find(ME))
	view.free()


func test_엔티티마다_그림_열쇠를_고른다() -> void:
	_send(_welcome(["room_cells"]))
	var info := _room_info()
	var entities: Array = info.get("entities")
	Protocol.as_dict(entities[0])["sprite"] = "monster/template_ash_raider"
	_send(info)
	_send(_player_state([4, 1]))
	var view := _view()
	var sprites: Dictionary = {}
	for actor: Dictionary in view._actors:
		sprites[actor.get("id")] = actor.get("sprite")
		assert_eq(actor.get("texture"), null, "그림 파일이 아직 없다")
	# 그림이 없는 열쇠는 기본 열쇠로 떨어진다. 두루마리는 sprite 가 없는 옛 서버 모양
	assert_eq(sprites.get(RAIDER), "default/monster")
	assert_eq(sprites.get(SCROLL), "default/object")
	assert_eq(sprites.get(ME), "default/player")
	view.free()


func test_새_방은_전환이_끝나야_그린다() -> void:
	var view := _ready_view()
	var info := _room_info()
	Protocol.as_dict(info.get("room"))["id"] = "other-room"
	_send(info)
	view.refresh_entities()
	# 옛 방을 그리는 동안 새 방 엔티티를 얹지 않는다
	assert_eq(view.actor_ids(), [])
	view.show_room()
	assert_true(view.actor_ids().has(RAIDER))
	view.free()


func test_누른_점의_엔티티() -> void:
	var view := _ready_view()
	var foot := view.cell_position(Vector2i(2, 5))
	# 몸통 가운데쯤. 같은 칸 물건보다 앞에 그린 생물이 맞는다
	assert_eq(view.entity_at(foot + Vector2(0, -20)), RAIDER)
	assert_eq(view.entity_at(view.cell_position(Vector2i(7, 7))), "")
	view.free()


func test_엔티티를_누르면_선택_신호를_낸다() -> void:
	var view := _ready_view()
	var picked: Array[String] = []
	view.entity_selected.connect(func(id: String) -> void: picked.append(id))
	_click(view, view.cell_position(Vector2i(2, 5)) + Vector2(0, -20), Vector2(4, 3))
	assert_eq(picked, [RAIDER])
	view.free()


func test_출구_칸을_누르면_방향을_낸다() -> void:
	var view := _ready_view()
	var exits: Array[String] = []
	var passages: Array[int] = []
	view.exit_requested.connect(func(direction: String) -> void: exits.append(direction))
	view.passage_requested.connect(func() -> void: passages.append(1))
	for cell: Vector2i in [Vector2i(4, 8), Vector2i(6, 6), Vector2i(7, 7)]:
		_click(view, view.cell_position(cell), Vector2.ZERO)
	assert_eq(exits, ["north"])
	assert_eq(passages.size(), 1)
	view.free()


func test_묶음_분류() -> void:
	assert_eq(EntityGroups.zone_of({"kind": "object"}), EntityGroups.OBJECTS)
	assert_eq(EntityGroups.zone_of({"kind": "player"}), EntityGroups.PLAYERS)
	assert_eq(EntityGroups.zone_of({"kind": "monster", "disposition": "hostile"}),
		EntityGroups.ENEMIES)
	assert_eq(EntityGroups.zone_of({"kind": "monster", "disposition": "neutral"}),
		EntityGroups.ANIMALS)
	assert_eq(EntityGroups.zone_of({"kind": "monster", "disposition": "friendly"}),
		EntityGroups.PEOPLE)
	assert_eq(EntityGroups.self_entity({}), {})
	assert_true(Protocol.as_bool(EntityGroups.self_entity({"id": ME}).get("is_me")))
	var nameless: Dictionary = {"key": "player.nameless", "params": {"n": 2}}
	assert_eq(EntityGroups.self_entity({"id": ME, "display_name": nameless}).get("name"), nameless,
		"이름 전 내 이름은 번역 메시지 그대로")
	assert_eq(EntityGroups.self_entity({"id": ME, "display_name": "하얀서리"}).get("name"),
		{"en": "하얀서리", "ko": "하얀서리"})


# 카메라: 내 캐릭터가 늘 가운데(끌기 없음)

func _centre_gap(view: RoomView, cell: Vector2i) -> float:
	return (view.cell_position(cell) - Vector2(0, RoomPainter.ACTOR_HEIGHT * 0.5)).distance_to(
		view.size * 0.5)


func test_누른_채_움직여도_화면은_그대로이고_뗀_자리를_누른다() -> void:
	var view := _ready_view()
	var picked: Array[String] = []
	view.entity_selected.connect(func(id: String) -> void: picked.append(id))
	var before := view.view_offset()
	var raider := view.cell_position(Vector2i(2, 5)) + Vector2(0, -20)
	_click(view, raider + Vector2(0, 60), Vector2(0, -60))
	assert_eq(view.view_offset(), before, "끌어도 옮겨지지 않음")
	assert_eq(picked, [RAIDER], "뗀 자리의 엔티티")
	view.free()


func test_방에_들어오면_내_캐릭터가_바로_가운데다() -> void:
	var view := _ready_view()
	assert_true(_centre_gap(view, Vector2i(4, 1)) < 0.01, "%s" % view.cell_position(Vector2i(4, 1)))
	view.free()


func test_방_가장자리에서도_가운데이고_방_밖은_비운다() -> void:
	_send(_welcome(["room_cells"]))
	_send(_room_info())
	for corner: Vector2i in [Vector2i(0, 0), Vector2i(8, 0), Vector2i(0, 8), Vector2i(8, 8)]:
		_send(_player_state([corner.x, corner.y]))
		var view := _view(Vector2(2000, 1200))
		assert_true(_centre_gap(view, corner) < 0.01, "%s" % corner)
		view.free()


func test_걷지_않고_내_칸이_바뀌면_짧게_보간해_가운데로() -> void:
	var view := _ready_view(Vector2(320, 200))
	var start := view.view_offset()
	_send(_player_state([8, 0]))
	view.refresh_entities()
	assert_eq(view.view_offset(), start, "아직 옛 자리")
	var far := _centre_gap(view, Vector2i(8, 0))
	view.advance(RoomCamera.FOLLOW_SECONDS)
	var gap := _centre_gap(view, Vector2i(8, 0))
	assert_true(gap > 1.0 and gap < far, "보간 중 %s / %s" % [gap, far])
	view.advance(1.0)
	assert_true(_centre_gap(view, Vector2i(8, 0)) < 0.01, "가운데")
	view.free()


func test_다시_들어오면_보간_없이_가운데다() -> void:
	var view := _ready_view()
	_send(_player_state([8, 8]))
	view.refresh_entities()
	# 재접속·방 이동은 room_info 뒤 show_room 이다
	view.show_room()
	assert_true(_centre_gap(view, Vector2i(8, 8)) < 0.01)
	view.free()


func test_영역_크기가_바뀌어도_바로_가운데다() -> void:
	var view := _ready_view()
	view.size = Vector2(1600, 900)
	view._on_resized()
	assert_true(_centre_gap(view, Vector2i(4, 1)) < 0.01)
	view.free()


func test_지도_모서리_폭을_빼도_누른_칸과_엔티티가_맞다() -> void:
	# item 271. 가운데만 옮기고 누름은 전체 폭이다
	var view := _ready_view()
	var picked: Array[String] = []
	var cells: Array[Vector2i] = []
	view.entity_selected.connect(func(id: String) -> void: picked.append(id))
	view.cell_requested.connect(func(cell: Vector2i) -> void: cells.append(cell))
	var before := view.view_offset()
	view.right_inset = 232.0
	view._on_resized()
	assert_eq(view.view_offset(), before - Vector2(116, 0))
	_click(view, view.cell_position(Vector2i(2, 5)) + Vector2(0, -20), Vector2.ZERO)
	_click(view, view.cell_position(Vector2i(6, 2)), Vector2.ZERO)
	assert_eq(picked, [RAIDER])
	assert_eq(cells, [Vector2i(6, 2)])
	view.free()


func test_카메라가_옮긴_뒤에도_누른_칸과_엔티티가_맞다() -> void:
	var view := _ready_view()
	var picked: Array[String] = []
	var cells: Array[Vector2i] = []
	view.entity_selected.connect(func(id: String) -> void: picked.append(id))
	view.cell_requested.connect(func(cell: Vector2i) -> void: cells.append(cell))
	var before := view.view_offset()
	_send(_player_state([1, 6]))
	view.refresh_entities()
	view.advance(1.0)
	assert_ne(view.view_offset(), before, "카메라가 옮겨짐")
	_click(view, view.cell_position(Vector2i(2, 5)) + Vector2(0, -20), Vector2.ZERO)
	_click(view, view.cell_position(Vector2i(3, 3)), Vector2.ZERO)
	assert_eq(picked, [RAIDER])
	assert_eq(cells, [Vector2i(3, 3)] as Array[Vector2i])
	view.free()


func test_엔티티를_더블클릭하면_기본_동작_신호를_낸다() -> void:
	var view := _ready_view()
	var picked: Array[String] = []
	var activated: Array[String] = []
	view.entity_selected.connect(func(id: String) -> void: picked.append(id))
	view.entity_activated.connect(func(id: String) -> void: activated.append(id))
	var at := view.cell_position(Vector2i(2, 5)) + Vector2(0, -20)
	_click(view, at, Vector2.ZERO)
	_click(view, at, Vector2.ZERO, true)
	assert_eq(picked, [RAIDER], "첫 누름은 고르기")
	assert_eq(activated, [RAIDER], "둘째 누름은 기본 동작")
	view.free()


func test_우클릭은_엔티티를_고르기만_하고_걷지_않는다() -> void:
	var view := _ready_view()
	var picked: Array[String] = []
	view.entity_selected.connect(func(id: String) -> void: picked.append(id))
	for at: Vector2 in [view.cell_position(Vector2i(2, 5)) + Vector2(0, -20),
			view.cell_position(Vector2i(6, 2))]:
		var press := InputEventMouseButton.new()
		press.button_index = MOUSE_BUTTON_RIGHT
		press.pressed = true
		press.position = at
		view._gui_input(press)
	assert_eq(picked, [RAIDER, ""], "빈 칸은 빈 id 다")
	assert_eq(view.walker().destination, null)
	view.free()


func _click(view: RoomView, at: Vector2, travel: Vector2, double := false) -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.double_click = double
	press.position = at
	view._gui_input(press)
	var motion := InputEventMouseMotion.new()
	motion.position = at + travel
	view._gui_input(motion)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	release.position = at + travel
	view._gui_input(release)


func _view(view_size: Vector2 = Vector2(800, 400)) -> RoomView:
	var view := RoomView.new()
	view.size = view_size
	view.bind(_state, null)
	view.show_room()
	return view


func _ready_view(view_size: Vector2 = Vector2(800, 400)) -> RoomView:
	_send(_welcome(["room_cells"]))
	_send(_room_info())
	_send(_player_state([4, 1]))
	return _view(view_size)
