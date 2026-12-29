extends TestCase

## 걷는 이름 있는 NPC(라크): `entity_move` 를 받으면 몬스터처럼 칸 사이를 보간해 걷고, 칸당 0.3초로 이어 걸어도
## 끊기지 않으며, 걷는 중에도 마우스로 누르거나 패드로 골라 말을 걸 수 있다. 서버 없이 가짜 메시지로 본다.

const MAIN_SCENE := preload("res://scenes/main/main.tscn")
const ExploreCase := preload("res://tests/cases/test_explore_layout.gd")
const LayoutCase := preload("res://tests/cases/test_room_layout.gd")
const ROOM := "0a1b2c3d-0000-0000-0000-00000000ab01"
const ME := "bb000000-0000-0000-0000-000000000005"
const LARK := "33333333-0000-0000-0000-000000000003"
const SPRITE := "npc/villager_lark"
## 서버의 칸당 걸음(플레이어와 같은 0.3초)
const TICK_MS := 300
## 라크가 걷는 길: (2,5) → (3,5) → (4,5) → (4,6)
const PATH: Array[Vector2i] = [Vector2i(2, 5), Vector2i(3, 5), Vector2i(4, 5), Vector2i(4, 6)]

var _state: GameStateStore = null
var _dispatcher: Dispatcher = null
var _translator: TranslatorService = null
var _sender: ActionSender = null
var _connection: ExploreCase.FakeConnection = null
var _main: MainScreen = null
var _router: ScreenRouter = null
var _pad: MainPad = null
var _now := 0


func before_each() -> void:
	for node: Node in [_pad, _router, _main, _sender, _connection, _state, _translator]:
		if node != null:
			node.free()
	_pad = null
	_router = null
	_main = null
	_sender = null
	_connection = null
	_translator = null
	_now = 100000
	_state = GameStateStore.new()
	_dispatcher = Dispatcher.new()
	_dispatcher.state = _state


func _receive(payload: Dictionary) -> void:
	_dispatcher.handle_frame(JSON.stringify(payload))


func _enter_room() -> void:
	_receive({"type": "welcome", "protocol_version": 1, "channel": "game",
		"features": ["room_cells"], "move_tick_ms": TICK_MS})
	_receive({"type": "room_info", "room": {"id": ROOM, "x": -16, "y": 0, "room_type": "town",
		"exits": ["north", "east", "south"], "layout": LayoutCase.sample()},
		"self_cell": [4, 1], "time_of_day": "day",
		"entities": [{"id": LARK, "kind": "monster", "disposition": "friendly", "faction_id": "ash_knights",
			"monster_type": "neutral", "behavior": "roaming", "can_talk": true, "sprite": SPRITE,
			"name": {"en": "Lark", "ko": "라크"}, "cell": [2, 5], "move_ticks": 1}]})
	_receive({"type": "player_state", "player": {"id": ME, "display_name": "Dora", "cell": [4, 1]}})


## 라크의 n 번째 걸음(PATH[n] → PATH[n + 1])
func _step(n: int) -> void:
	_receive({"type": "entity_move", "room_id": ROOM, "tick": n + 1, "tick_ms": TICK_MS,
		"moves": [{"entity_id": LARK, "from": [PATH[n].x, PATH[n].y], "to": [PATH[n + 1].x, PATH[n + 1].y]}]})


func _view() -> RoomView:
	var view := RoomView.new()
	view.size = Vector2(800, 400)
	view.bind(_state, null)
	view.show_room()
	view.walker().now_ms = func() -> int: return _now
	return view


func _actor(view: RoomView, id: String) -> Dictionary:
	for actor: Dictionary in view._actors:
		if Protocol.as_string(actor.get("id")) == id:
			return actor
	return {}


## 화면에서 그 주체의 몸 가운데(발에서 그림 키의 절반 위)
func _body_point(view: RoomView, id: String) -> Vector2:
	var actor := _actor(view, id)
	var foot := view._foot(actor)
	return view._view_transform() * (foot - Vector2(0, RoomActors.height_of(actor) * 0.5))


# 그림

func test_라크는_구운_그림이_있다() -> void:
	assert_true(EntitySprites.PATHS.has(SPRITE), "경로 표")
	_enter_room()
	var view := _view()
	assert_true(Protocol.as_bool(_actor(view, LARK).get("sheet")), "기본 도형이 아닌 NPC 그림")
	view.free()


# 걷기

func test_칸당_0_3초로_이어_걸어도_끊기지_않는다() -> void:
	_enter_room()
	var view := _view()
	var last := view._foot(_actor(view, LARK))
	for n: int in range(PATH.size() - 1):
		_step(n)
		assert_true(view.is_walking(LARK), "걸음 %d 시작" % n)
		assert_true(view._foot(_actor(view, LARK)).distance_to(last) < 0.5, "걸음 %d 는 그 자리에서 출발" % n)
		var to := IsoGrid.cell_to_local(PATH[n + 1])
		view.advance(TICK_MS / 2000.0)
		var mid := view._foot(_actor(view, LARK))
		assert_true(mid.distance_to(last.lerp(to, 0.5)) < 0.5, "걸음 %d 가운데" % n)
		# 칸 가운데 길에서 크게 벗어나지 않는다(덜 간 만큼만 뒤처진다)
		assert_true(mid.distance_to(IsoGrid.cell_to_local(PATH[n]).lerp(to, 0.5)) < 4.0, "걸음 %d 의 자리" % n)
		# 다음 걸음이 조금 일찍 와도(지연 흔들림) 지금 자리에서 이어 간다
		view.advance(TICK_MS / 2000.0 - 0.02)
		last = view._foot(_actor(view, LARK))
	view.advance(0.1)
	assert_false(view.is_walking(LARK), "마지막 칸에서 멈춘다")
	assert_eq(view._foot(_actor(view, LARK)), IsoGrid.cell_to_local(PATH[PATH.size() - 1]))
	view.free()


func test_걷는_방향의_줄을_본다() -> void:
	_enter_room()
	var view := _view()
	_step(0)
	var east := Protocol.as_int(RoomActors.pose_of(_actor(view, LARK), view._walks).get("row"))
	view.advance(TICK_MS / 1000.0)
	_step(1)
	view.advance(TICK_MS / 1000.0)
	_step(2)
	var north := Protocol.as_int(RoomActors.pose_of(_actor(view, LARK), view._walks).get("row"))
	assert_ne(east, north, "방향을 꺾으면 다른 줄")
	view.advance(TICK_MS / 1000.0)
	assert_eq(Protocol.as_int(RoomActors.pose_of(_actor(view, LARK), view._walks).get("row")), north, "멈춰도 그 방향")
	view.free()


func test_걷는_중에_그려진_자리를_누르면_라크다() -> void:
	_enter_room()
	var view := _view()
	_step(0)
	view.advance(TICK_MS / 2000.0)
	assert_eq(view.entity_at(_body_point(view, LARK)), LARK, "걸음 가운데")
	var selected: Array[String] = []
	view.entity_selected.connect(func(id: String) -> void: selected.append(id))
	var point := _body_point(view, LARK)
	for pressed: bool in [true, false]:
		var button := InputEventMouseButton.new()
		button.button_index = MOUSE_BUTTON_LEFT
		button.pressed = pressed
		button.position = point
		view._gui_input(button)
	assert_eq(selected, [LARK] as Array[String])
	view.free()


# 패드

func _bind_main() -> void:
	KeyBindings.ensure()
	PadInput.using_pad = false
	_translator = TranslatorService.new()
	_translator.load_translations()
	_translator.set_locale("en")
	_connection = ExploreCase.FakeConnection.new()
	_sender = ActionSender.new()
	_sender.connection = _connection
	_sender.set_dispatcher(_dispatcher)
	_main = MAIN_SCENE.instantiate()
	_notify_ready(_main)
	_main.bind(_state, _translator, _sender)
	_router = ScreenRouter.new()
	_router.add(_main)
	_router.show_only(_main)
	_pad = MainPad.new()
	_pad.bind(_main, _state, _translator, _router, Callable(), Callable())
	var clock := func() -> int: return _now
	_pad.now_ms = clock
	_pad.walker.now_ms = clock
	(_main.get_node("%RoomView") as RoomView).walker().now_ms = clock


func _notify_ready(node: Node) -> void:
	for child: Node in node.get_children():
		_notify_ready(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)


func _last_action() -> Dictionary:
	var found: Dictionary = {}
	for sent: Dictionary in _connection.sent:
		if Protocol.as_string(sent.get("type")) == "action":
			found = sent
	return found


func test_걷는_중에도_패드로_고른_라크에게_A_는_말_걸기다() -> void:
	_bind_main()
	_enter_room()
	_pad.tick([] as Array[Vector2i])
	assert_eq(_pad.target(), LARK, "저절로 고른다")
	_step(0)
	_now += TICK_MS
	_pad.tick([] as Array[Vector2i])
	_step(1)
	_pad.tick([] as Array[Vector2i])
	assert_eq(_pad.target(), LARK, "걸어도 고른 대상이 남는다")
	assert_eq(_main._selected_id, LARK, "고리가 따라간다")
	_now += MainPad.HOLD_MS
	_pad.confirm()
	var sent := _last_action()
	assert_eq(sent.get("verb"), "talk")
	assert_eq(sent.get("target"), LARK)
