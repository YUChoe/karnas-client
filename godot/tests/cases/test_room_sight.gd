extends TestCase

## 어두운 방에서 무엇이 보이는가. 이름표, 목록, 누르기, 패드 후보가 같은 판단을 쓴다(`RoomSight`).
## 방에는 (3, 0) 의 촛대 하나가 있고 나는 (4, 1), 약탈자와 두루마리는 어두운 (2, 5) 에 있다.

const MAIN_SCENE := preload("res://scenes/main/main.tscn")
const RoomCase := preload("res://tests/cases/test_room_view.gd")
const ExploreCase := preload("res://tests/cases/test_explore_layout.gd")
const RAIDER := RoomCase.RAIDER
const SCROLL := RoomCase.SCROLL
const GHOST := RoomCase.GHOST
const ME := RoomCase.ME
const PHOTO_STAGE := preload("res://scenes/photo/photo_stage.gd")
const TORCH := {"kind": "torch", "radius": 2}

var _state: GameStateStore = null
var _translator: TranslatorService = null
var _sender: ActionSender = null
var _connection: ExploreCase.FakeConnection = null
var _dispatcher: Dispatcher = null
var _main: MainScreen = null
var _room := RoomCase.new()


func _free_all() -> void:
	for node: Node in [_main, _sender, _connection, _state, _translator]:
		if node != null:
			node.free()


func before_each() -> void:
	_free_all()
	KeyBindings.ensure()
	_state = GameStateStore.new()
	_dispatcher = Dispatcher.new()
	_dispatcher.state = _state
	_translator = TranslatorService.new()
	_translator.load_translations()
	_connection = ExploreCase.FakeConnection.new()
	_sender = ActionSender.new()
	_sender.connection = _connection
	_sender.set_dispatcher(_dispatcher)
	_main = MAIN_SCENE.instantiate()
	ExploreCase.new()._notify_ready(_main)
	_main.bind(_state, _translator, _sender)


func after_all() -> void:
	_free_all()


func _send(payload: Dictionary) -> void:
	_dispatcher.handle_frame(JSON.stringify(payload))


func _enter(light: Variant, night: bool = false, features: Array = ["room_cells", "light"]) -> void:
	_send(_room._welcome(features))
	_send(_room._player_state([4, 1]))
	var info := _room._room_info()
	info["room"]["light"] = light
	info["time_of_day"] = "night" if night else "day"
	_send(info)


func _update(id: String, changes: Dictionary) -> void:
	_send({"type": "entity_update", "entity_id": id, "changes": changes})


func _view() -> RoomView:
	return _main.get_node("%RoomView") as RoomView


func _rows() -> Array[String]:
	var ids: Array[String] = []
	for path: String in ["%CreatureZone", "%ObjectsZone"]:
		for node: Node in _main.get_node(path).find_children("*", "", true, false):
			var button := node as EntityButton
			if button != null and not button.is_queued_for_deletion():
				ids.append(button.entity_id)
	return ids


## 이름표, 목록, 누르기, 패드 후보가 모두 같은 답인가
func _assert_seen(id: String, seen: bool, message: String = "") -> void:
	var view := _view()
	assert_eq(view.sight.is_unseen(id), not seen, "판단 " + message)
	assert_eq(_rows().has(id), seen, "목록 " + message)
	var targets := RoomTargets.candidates(_state, RoomLayout.parse(_state.room.get("layout")), view.sight)
	assert_eq(not RoomTargets.find(targets, id).is_empty(), seen, "패드 " + message)
	var name := _translator.pick(Protocol.as_dict(_state.entities.get(id)).get("name"))
	var labelled := view._label_items().any(func(item: Dictionary) -> bool: return str(item.get("text")).begins_with(name))
	assert_eq(labelled, seen, "이름표 " + message)
	var foot: Vector2 = view.actor_position(id)
	assert_eq(view.entity_at(foot - Vector2(0, 20)) == id, seen, "누르기 " + message)


func test_기능을_알리지_않으면_밤에도_지하에서도_그대로다() -> void:
	_enter("dark", true, ["room_cells"])
	assert_eq(_view().sight.darkness, 0.0)
	_assert_seen(RAIDER, true)
	assert_false(_state.login_features().has(Protocol.FEATURE_LIGHT))


func test_알리면_로그인에서_선언한다() -> void:
	_enter("dark")
	assert_true(_state.login_features().has(Protocol.FEATURE_LIGHT))


func test_어두운_방에서는_빛이_닿지_않는_것을_모두_뺀다() -> void:
	_enter("dark")
	assert_eq(_view().sight.darkness, 1.0)
	_assert_seen(RAIDER, false)
	assert_false(_rows().has(SCROLL))
	assert_true(_rows().has(ME), "나는 늘 있다")
	assert_true(_rows().has(GHOST), "칸이 없으면 목록에 남는다")
	var targets := RoomTargets.candidates(_state, RoomLayout.parse(_state.room.get("layout")), _view().sight)
	assert_false(RoomTargets.find(targets, "exit:north").is_empty(), "출구는 늘 있다")


## 포토 모드의 무대만 어둠 속의 것을 고른다. 고른 뒤에도 게임의 이름표, 목록, 누르기는 그대로다
func test_포토_모드의_무대는_어둠_속의_것도_고른다() -> void:
	_enter("dark")
	var view := _view()
	var stage := PHOTO_STAGE.new()
	stage.set("_room", view)
	assert_eq(stage.entity_near(view.actor_position(RAIDER) - Vector2(0, 20)), RAIDER, "몬스터")
	_assert_seen(RAIDER, false, "고른 뒤")
	_update(RAIDER, {"cell": [7, 7]})
	var scroll: Vector2 = view.actor_position(SCROLL)
	assert_eq(stage.entity_near(scroll), SCROLL, "물건")
	assert_eq(view.entity_at(scroll), "", "게임에서는 물건도 누를 수 없다")
	# 어둠 속의 것이 앞에 겹쳐 있어도 보이는 것이 먼저다
	_update(RAIDER, {"cell": [4, 1]})
	view.sight._seen[RAIDER] = false
	assert_eq(stage.entity_near(view.actor_position(ME) - Vector2(0, 20)), ME, "보이는 것")
	stage.free()


func test_밝은_방과_낮의_바깥은_그대로다() -> void:
	_enter("lit", true)
	_assert_seen(RAIDER, true, "lit")
	_enter("sky", false)
	_assert_seen(RAIDER, true, "낮")
	_enter("sky", true)
	_assert_seen(RAIDER, false, "밤")


func test_곁에_있거나_횃불이_비추면_보인다() -> void:
	_enter("dark")
	_update(RAIDER, {"cell": [5, 2]})
	_assert_seen(RAIDER, true, "곁")
	_update(RAIDER, {"cell": [2, 5]})
	_assert_seen(RAIDER, false, "멀리")
	_send({"type": "entity_enter", "room_id": RoomCase.ROOM_ID, "entity": {"id": "bob", "kind": "player",
		"name": {"en": "Bob", "ko": "밥"}, "cell": [3, 5], "light": TORCH}})
	assert_false(_view().sight.is_unseen(RAIDER), "남의 횃불")
	_update("bob", {"light": null})
	assert_true(_view().sight.is_unseen(RAIDER), "끄면 다시 어둡다")
	_update(RAIDER, {"light": TORCH})
	assert_false(_view().sight.is_unseen(RAIDER), "몬스터가 든 빛")


## 맨손이면 둘레 여덟 칸, 횃불(2칸)이면 두 칸 떨어진 곳까지다
func test_보이는_칸의_넓이() -> void:
	var foot := func(actor: Dictionary) -> Vector2: return IsoGrid.cell_to_local(actor.get("cell"))
	for torch: bool in [false, true]:
		_enter("dark")
		var sight := RoomSight.new()
		sight.bind(_state)
		sight.darkness = 1.0
		var actors: Array[Dictionary] = [{"id": ME, "is_me": true, "cell": Vector2i(4, 4), "light": {"radius": 2.0} if torch else {}}]
		for x: int in 9:
			for y: int in 9:
				actors.append({"id": "%d,%d" % [x - 4, y - 4], "cell": Vector2i(x, y)})
		sight.update(actors, foot)
		for x: int in range(-4, 5):
			for y: int in range(-4, 5):
				var far := maxi(absi(x), absi(y))
				var id := "%d,%d" % [x, y]
				if far <= 1 or (torch and far == 2 and (x == 0 or y == 0)):
					assert_false(sight.is_unseen(id), "%s %s" % [torch, id])
				elif far > (2 if torch else 1):
					assert_true(sight.is_unseen(id), "%s %s" % [torch, id])


func test_내_횃불은_player_state_에서_온다() -> void:
	_enter("dark")
	_update(RAIDER, {"cell": [6, 1]})
	assert_true(_view().sight.is_unseen(RAIDER))
	var mine := _room._player_state([4, 1])
	mine["player"]["light"] = {"kind": "torch", "radius": 2, "left": 3000, "total": 3600}
	_send(mine)
	_assert_seen(RAIDER, true)
	mine["player"]["light"] = null
	_send(mine)
	_assert_seen(RAIDER, false)


func test_나를_쫓거나_나와_싸우거나_내가_다가가는_것은_늘_보인다() -> void:
	_enter("dark")
	_update(RAIDER, {"chasing": ME})
	_assert_seen(RAIDER, true, "쫓음")
	_update(RAIDER, {"chasing": "someone"})
	_assert_seen(RAIDER, false, "남을 쫓음")
	_state.combat = {"is_over": false, "enemies": [{"id": RAIDER}], "allies": []}
	_view().refresh_entities()
	_assert_seen(RAIDER, true, "싸움")
	_state.combat = {"is_over": true, "enemies": [{"id": RAIDER}], "allies": []}
	_view().refresh_entities()
	_assert_seen(RAIDER, false, "끝난 싸움")
	_send({"type": "approach", "state": "started", "seq": 3, "verb": "talk", "target": RAIDER, "goal": [2, 4]})
	_assert_seen(RAIDER, true, "다가감")
	_state.approach.clear()
	_assert_seen(RAIDER, false, "다가가기를 그만둠")


func test_고른_것이_어두워지면_고르기를_푼다() -> void:
	_enter("dark")
	_update(RAIDER, {"cell": [5, 2]})
	_main._on_entity_selected(RAIDER)
	assert_eq(_main._selected_id, RAIDER)
	_update(RAIDER, {"cell": [2, 5]})
	assert_eq(_main._selected_id, "")


func test_가장자리에서_깜빡이지_않는다() -> void:
	var sight := RoomSight.new()
	sight.bind(_state)
	_enter("dark")
	sight.darkness = 1.0
	var actor := {"id": RAIDER}
	var me := {"id": ME, "is_me": true, "light": {"radius": 3.0}}
	var actors: Array[Dictionary] = [me, actor]
	# 밝기가 나타나는 값과 사라지는 값 사이인 자리를 찾는다
	var between := 0.0
	var feet := {"x": 0.0}
	var foot := func(item: Dictionary) -> Vector2: return Vector2.ZERO if item.has("is_me") else Vector2(feet["x"], 0)
	for x: int in range(0, 400):
		feet["x"] = float(x)
		var level := RoomLight.at(sight.lights(actors, foot), Vector2(x, 0))
		if level > RoomSight.VANISH + 0.005 and level < RoomSight.APPEAR - 0.005:
			between = float(x)
	assert_true(between > 0.0)
	feet["x"] = between
	sight.update(actors, foot)
	assert_true(sight.is_unseen(RAIDER), "처음이면 아직 나타나지 않는다")
	feet["x"] = 0.0
	sight.update(actors, foot)
	feet["x"] = between
	sight.update(actors, foot)
	assert_false(sight.is_unseen(RAIDER), "보이던 것은 남는다")
	feet["x"] = 390.0
	sight.update(actors, foot)
	assert_true(sight.is_unseen(RAIDER))


func test_해가_지면_천천히_어두워지고_목록도_따라간다() -> void:
	_enter("sky")
	_send({"type": "event", "category": "system", "message": {"key": "time.dusk"}})
	var view := _view()
	assert_true(view.is_processing())
	view.advance(1.0)
	assert_eq(view.sight.darkness, 0.25)
	_assert_seen(RAIDER, true, "아직 밝다")
	view.advance(1.5)
	_assert_seen(RAIDER, false, "반 넘게 어둡다")
	view.advance(1.5)
	assert_eq(view.sight.darkness, 1.0)
	assert_false(view.is_processing(), "다 바뀌면 멈춘다")


func test_걸어가는_동안에도_목록을_다시_거른다() -> void:
	_enter("dark")
	_send({"type": "entity_move", "room_id": RoomCase.ROOM_ID, "tick": 1, "tick_ms": 300,
		"moves": [{"entity_id": RAIDER, "from": [2, 5], "to": [5, 2]}]})
	_view().advance(0.35)
	_assert_seen(RAIDER, true)
	_send({"type": "entity_move", "room_id": RoomCase.ROOM_ID, "tick": 2, "tick_ms": 300,
		"moves": [{"entity_id": ME, "from": [4, 1], "to": [7, 7]}]})
	_view().advance(0.35)
	_assert_seen(RAIDER, false, "내가 멀어졌다")


func test_새_방으로_바뀌는_동안_어두운_방의_것을_먼저_내지_않는다() -> void:
	_enter("lit")
	_state.room_changed.disconnect(_main._on_room_changed)  # 시험에서는 효과가 바로 끝나 그 사이를 볼 수 없다
	var info := _room._room_info()
	info["room"]["id"] = "0a1b2c3d-0000-0000-0000-000000000099"
	info["room"]["light"] = "dark"
	_send(info)
	assert_false(_rows().has(RAIDER), "전환 효과가 덮기 전")
	assert_eq(_view().sight.darkness, 0.0, "옛 방은 옛 밝기로 그린다")
	_view().show_room()
	_assert_seen(RAIDER, false, "새 방")
	info["room"]["id"] = "0a1b2c3d-0000-0000-0000-000000000098"
	info["room"]["light"] = "lit"
	_send(info)
	_view().show_room()
	_assert_seen(RAIDER, true, "밝은 방으로")


func test_아이소를_그릴_수_없으면_아무것도_빼지_않는다() -> void:
	_send(_room._welcome(["room_cells", "light"]))
	_send(_room._player_state([4, 1]))
	var info := _room._room_info()
	info["room"]["light"] = "dark"
	info["room"]["layout"] = null
	_send(info)
	assert_true(_rows().has(RAIDER))
