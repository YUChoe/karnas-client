extends TestCase

## 보는 쪽이 남고 바뀌는 때(`RoomFacing`): 같은 방 재수신, 방에 들어온 나, 말을 걸 때 돌아보기와 되돌아가기.

const LayoutCase := preload("res://tests/cases/test_room_layout.gd")
const PHOTO_STAGE := preload("res://scenes/photo/photo_stage.gd")
const ROOM := "0a1b2c3d-0000-0000-0000-00000000ab01"
const NEXT := "0a1b2c3d-0000-0000-0000-00000000ab02"
const ME := "bb000000-0000-0000-0000-000000000005"
const GUARD := "33333333-0000-0000-0000-000000000003"
const SLEEPER := "33333333-0000-0000-0000-000000000004"
const OTHER := "bb000000-0000-0000-0000-000000000006"
const SOUTH := Look3DStudio.SOUTH_WEST
const EAST := Look3DStudio.SOUTH_EAST
const WEST := Look3DStudio.NORTH_WEST
const NORTH := Look3DStudio.NORTH_EAST

var _state: GameStateStore = null
var _dispatcher: Dispatcher = null
var _view: RoomView = null


func before_each() -> void:
	for node: Node in [_view, _state]:
		if node != null:
			node.free()
	_state = GameStateStore.new()
	_dispatcher = Dispatcher.new()
	_dispatcher.state = _state
	_view = RoomView.new()
	_view.size = Vector2(800, 400)
	_view.bind(_state, null)
	_state.entities_changed.connect(_view.refresh_entities)
	_state.player_changed.connect(_view.refresh_entities)
	_send({"type": "welcome", "protocol_version": 1, "channel": "game", "features": ["room_cells"], "move_tick_ms": 300})


func _send(payload: Dictionary) -> void:
	_dispatcher.handle_frame(JSON.stringify(payload))


## 파수 기사 (4,6) 은 서버가 서쪽을 보냈고, 병사 (6,2) 는 누워 있다
func _room(id: String = ROOM, at := Vector2i(0, 0), me := Vector2i(4, 1)) -> void:
	_send({"type": "room_info", "room": {"id": id, "x": at.x, "y": at.y, "room_type": "town",
		"exits": ["north", "east", "south"], "layout": LayoutCase.sample()}, "self_cell": [me.x, me.y],
		"time_of_day": "day", "entities": [
			{"id": GUARD, "kind": "monster", "disposition": "friendly", "can_talk": true, "sprite": "npc/villager_lark",
				"name": {"en": "Guard", "ko": "기사"}, "cell": [4, 6], "facing": "west"},
			{"id": SLEEPER, "kind": "monster", "disposition": "friendly", "can_talk": true, "pose": "lie",
				"sprite": "monster/template_fort_soldier", "name": {"en": "Soldier", "ko": "병사"}, "cell": [6, 2]},
			{"id": OTHER, "kind": "player", "name": {"en": "Finn", "ko": "Finn"}, "cell": [2, 2]}]})
	_send({"type": "player_state", "player": {"id": ME, "display_name": "Dora", "cell": [me.x, me.y]}})
	_view.show_room()


func _move(id: String, from: Vector2i, to: Vector2i) -> void:
	_send({"type": "entity_move", "room_id": ROOM, "tick": 1, "tick_ms": 300,
		"moves": [{"entity_id": id, "from": [from.x, from.y], "to": [to.x, to.y]}]})


func _approach(state: String, reason: String = "", seq: int = 7, target: String = GUARD, verb: String = "talk") -> void:
	_send({"type": "approach", "seq": seq, "verb": verb, "target": target, "state": state, "reason": reason, "goal": [4, 5]})


func _talk(id: String) -> void:
	_send({"type": "dialogue", "is_active": true, "speaker": {"id": id, "name": {"en": "Guard"}}, "text": {"en": "Hi"}, "choices": []})


func _hang_up() -> void:
	_send({"type": "dialogue", "is_active": false})


func _row(id: String) -> int:
	for actor: Dictionary in _view._actors:
		if Protocol.as_string(actor.get("id")) == id:
			return Protocol.as_int(RoomActors.pose_of(actor, _view._walks).get("row"))
	return -1


func test_같은_방을_다시_받아도_보던_쪽이_남는다() -> void:
	_room()
	assert_eq([_row(GUARD), _row(OTHER), _row(ME)], [WEST, SOUTH, SOUTH])
	_move(GUARD, Vector2i(4, 6), Vector2i(4, 7))
	_move(OTHER, Vector2i(2, 2), Vector2i(3, 2))
	_move(ME, Vector2i(4, 1), Vector2i(4, 2))
	_room()
	assert_eq([_row(GUARD), _row(OTHER), _row(ME)], [NORTH, EAST, NORTH])
	assert_false(_view.is_walking(ME), "걸음은 끝 칸에 맞춘다")
	_room(NEXT, Vector2i(5, 5))
	assert_eq([_row(GUARD), _row(OTHER), _row(ME)], [WEST, SOUTH, SOUTH], "방이 바뀌면 처음부터")


func test_들어온_출구를_등진다() -> void:
	_room()
	assert_eq(_row(ME), SOUTH, "처음 들어온 방은 기본")
	_room(NEXT, Vector2i(0, 1))
	assert_eq(_row(ME), NORTH, "북쪽으로 갔다")
	assert_eq(_row(OTHER), SOUTH, "다른 플레이어는 어느 출구인지 모른다")
	_room(ROOM, Vector2i(-1, 1))
	assert_eq(_row(ME), WEST, "서쪽으로 갔다")
	_room(NEXT, Vector2i(0, 1))
	assert_eq(_row(ME), SOUTH, "서쪽 출구가 없는 방이다")
	_room(ROOM, Vector2i(3, 1))
	assert_eq(_row(ME), SOUTH, "이웃이 아니다")


func test_나갔다_온_플레이어는_기본_방향이다() -> void:
	_room()
	_move(OTHER, Vector2i(2, 2), Vector2i(3, 2))
	_send({"type": "entity_leave", "entity_id": OTHER})
	_send({"type": "entity_enter", "entity": {"id": OTHER, "kind": "player", "name": {"en": "Finn"}, "cell": [4, 4]}})
	assert_eq(_row(OTHER), SOUTH)


func test_다가가는_동안_돌아본다() -> void:
	_room()
	_approach("started")
	assert_eq(_row(GUARD), SOUTH, "남쪽에서 다가온다")
	_move(ME, Vector2i(4, 1), Vector2i(8, 5))
	assert_eq(_row(GUARD), EAST, "내 자리를 따라 돈다")
	_approach("ended", "cancelled")
	assert_eq(_row(GUARD), WEST, "그만두면 원래 쪽")


func test_대화가_끝나고_3초_뒤_돌아간다() -> void:
	_room()
	_approach("started")
	_approach("ended", "arrived")
	assert_eq(_row(GUARD), SOUTH, "대화를 기다린다")
	_talk(GUARD)
	_view.advance(10.0)
	assert_eq(_row(GUARD), SOUTH, "대화하는 동안")
	_hang_up()
	_room()
	assert_eq(_row(GUARD), SOUTH, "닫힌 뒤 같은 방을 다시 받아도")
	_view.advance(RoomFacing.HOLD - 0.1)
	assert_eq(_row(GUARD), SOUTH)
	assert_true(_view.is_processing(), "시간을 센다")
	_view.advance(0.2)
	assert_eq(_row(GUARD), WEST)


func test_곁에서_바로_대화가_열려도_돌아본다() -> void:
	_room(ROOM, Vector2i(0, 0), Vector2i(5, 6))
	_talk(GUARD)
	assert_eq(_row(GUARD), EAST)


func test_대화_없이_도착만_하면_3초_뒤_돌아간다() -> void:
	_room()
	_approach("started")
	_approach("ended", "arrived")
	_view.advance(RoomFacing.HOLD + 0.1)
	assert_eq(_row(GUARD), WEST)


func test_다른_동작으로_다가가면_돌아보지_않는다() -> void:
	_room()
	_approach("started", "", 7, GUARD, "attack")
	assert_eq(_row(GUARD), WEST)
	_approach("started", "", 8)
	_approach("ended", "replaced", 8)
	_approach("started", "", 9, GUARD, "attack")
	assert_eq(_row(GUARD), WEST, "말 걸기를 다른 동작으로 바꿨다")


func test_누운_사람은_돌리지_않는다() -> void:
	_room()
	var before := _row(SLEEPER)
	_approach("started", "", 7, SLEEPER)
	_talk(SLEEPER)
	assert_eq(_view._walks.facing_of(SLEEPER), Vector2.ZERO)
	assert_eq(_row(SLEEPER), before)


func test_걷기_시작하면_걸음이_먼저다() -> void:
	_room()
	_approach("started")
	_move(GUARD, Vector2i(4, 6), Vector2i(4, 7))
	assert_eq(_row(GUARD), NORTH)
	_view.advance(0.4)
	_move(ME, Vector2i(4, 1), Vector2i(4, 2))
	assert_eq(_row(GUARD), NORTH, "걷던 사람은 대화가 열릴 때까지 돌리지 않는다")
	_talk(GUARD)
	assert_eq(_row(GUARD), SOUTH)
	_hang_up()
	_move(GUARD, Vector2i(4, 7), Vector2i(3, 7))
	_view.advance(RoomFacing.HOLD + 0.1)
	assert_eq(_row(GUARD), WEST, "돌아본 것을 버리고 걸은 쪽")


func test_걷던_중에_대화가_열리면_멈춘_뒤_돌아본다() -> void:
	_room()
	_move(GUARD, Vector2i(4, 6), Vector2i(4, 7))
	_talk(GUARD)
	assert_eq(_row(GUARD), NORTH)
	_view.advance(0.4)
	assert_eq(_row(GUARD), SOUTH)


func test_대각선이면_보던_쪽이나_얼굴이_보이는_쪽() -> void:
	assert_eq(RoomFacing.toward(Vector2i(1, 1), Vector2i.ZERO), Vector2i(1, 0))
	assert_eq(RoomFacing.toward(Vector2i(-1, -1), Vector2i.ZERO), Vector2i(0, -1))
	assert_eq(RoomFacing.toward(Vector2i(1, -1), Vector2i(1, 0)), Vector2i(1, 0), "보던 쪽을 지킨다")
	assert_eq(RoomFacing.toward(Vector2i(3, -1), Vector2i(0, -1)), Vector2i(1, 0))


func test_포토_모드에서_고른_쪽은_그대로다() -> void:
	_room()
	_view._facing.frozen = true
	var stage := PHOTO_STAGE.new()
	stage.set("_room", _view)
	stage.set("_store", _state)
	stage.call("_face", GUARD, NORTH)
	_view.advance(1.0)
	_talk(GUARD)
	_hang_up()
	_view.advance(RoomFacing.HOLD + 1.0)
	assert_eq(_row(GUARD), NORTH)
	stage.free()
