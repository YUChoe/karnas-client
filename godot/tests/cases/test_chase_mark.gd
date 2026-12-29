extends TestCase

## 다가오는 몹의 느낌표와 목록 표시(서버 엔티티 `chasing`). 필드를 보내지 않는 서버에서는 지금과 같다.

const MAIN_SCENE := preload("res://scenes/main/main.tscn")
const RoomCase := preload("res://tests/cases/test_room_view.gd")
const ExploreCase := preload("res://tests/cases/test_explore_layout.gd")
const RAIDER := RoomCase.RAIDER
const ME := RoomCase.ME
const OTHER := "cc000000-0000-0000-0000-000000000006"

var _state: GameStateStore = null
var _translator: TranslatorService = null
var _sender: ActionSender = null
var _connection: ExploreCase.FakeConnection = null
var _dispatcher: Dispatcher = null
var _main: MainScreen = null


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
	_translator.set_locale("ko")
	_connection = ExploreCase.FakeConnection.new()
	_sender = ActionSender.new()
	_sender.connection = _connection
	_sender.set_dispatcher(_dispatcher)
	_main = MAIN_SCENE.instantiate()
	ExploreCase.new()._notify_ready(_main)
	_main.bind(_state, _translator, _sender)
	var room := RoomCase.new()
	_send(room._welcome(["room_cells"]))
	_send(room._player_state([4, 1]))
	_send(room._room_info())


func after_all() -> void:
	_free_all()


func _send(payload: Dictionary) -> void:
	_dispatcher.handle_frame(JSON.stringify(payload))


func _update(changes: Dictionary) -> void:
	_send({"type": "entity_update", "entity_id": RAIDER, "changes": changes})


func _view() -> RoomView:
	return _main.get_node("%RoomView") as RoomView


## 화면에 그릴 느낌표들. 표시가 없는 이름표는 뺀다
func _marks() -> Array[int]:
	var marks: Array[int] = []
	for item: Dictionary in _view()._label_items():
		var mark := Protocol.as_int(item.get("mark"))
		if mark != ChaseMark.NONE:
			marks.append(mark)
	return marks


func _row() -> String:
	var zone := _main.get_node("%CreatureZone") as EntityZone
	for node: Node in zone.find_children("*", "", true, false):
		var button := node as EntityButton
		if button != null and not button.is_queued_for_deletion() and button.entity_id == RAIDER:
			return button.text
	return ""


func test_필드가_없으면_지금과_같다() -> void:
	assert_eq(_marks(), [] as Array[int])
	assert_eq(_row(), "⚔ 약탈자")


func test_나를_쫓으면_느낌표와_다가오는_중() -> void:
	_update({"chasing": ME, "move_ticks": 1})
	assert_eq(_marks(), [ChaseMark.ME] as Array[int])
	assert_eq(_row(), "⚔ 약탈자 · 다가오는 중")


func test_남을_쫓으면_다른_느낌표와_쫓는_중() -> void:
	_update({"chasing": OTHER, "move_ticks": 1})
	assert_eq(_marks(), [ChaseMark.OTHER] as Array[int])
	assert_eq(_row(), "⚔ 약탈자 · 쫓는 중")


func test_영어_목록_표시() -> void:
	_translator.set_locale("en")
	_update({"chasing": ME})
	assert_eq(_row(), "⚔ Raider · coming for you")
	_update({"chasing": OTHER})
	assert_eq(_row(), "⚔ Raider · chasing")


func test_끝나면_사라진다() -> void:
	_update({"chasing": ME, "move_ticks": 1})
	_update({"chasing": null, "move_ticks": 3})
	assert_eq(_marks(), [] as Array[int])
	assert_eq(_row(), "⚔ 약탈자")


func test_들어온_몹과_방_정보의_몹도_표시한다() -> void:
	_send({"type": "entity_enter", "room_id": RoomCase.ROOM_ID, "entity": {"id": "wolf", "kind": "monster",
		"name": {"ko": "늑대"}, "cell": [3, 3], "chasing": ME}})
	assert_eq(_marks(), [ChaseMark.ME] as Array[int])
	var info := RoomCase.new()._room_info()
	info["entities"][0]["chasing"] = OTHER
	_send(info)
	assert_eq(_marks(), [ChaseMark.OTHER] as Array[int])


func test_몹이_사라지면_남지_않는다() -> void:
	_update({"chasing": ME})
	_send({"type": "entity_leave", "room_id": RoomCase.ROOM_ID, "entity_id": RAIDER, "direction": null})
	assert_eq(_marks(), [] as Array[int])


func test_출구로_걸어_나가는_몹에는_그리지_않는다() -> void:
	_update({"chasing": ME, "cell": [7, 4]})
	_send({"type": "entity_leave", "room_id": RoomCase.ROOM_ID, "entity_id": RAIDER, "direction": "east"})
	assert_true(_view().actor_ids().has(RAIDER), "화면에는 출구까지 남는다")
	assert_eq(_marks(), [] as Array[int])


func test_쓰러진_몹에는_그리지_않는다() -> void:
	_update({"chasing": ME, "is_alive": false})
	assert_eq(_marks(), [] as Array[int])


func test_방을_옮기면_남지_않는다() -> void:
	_update({"chasing": ME})
	var info := RoomCase.new()._room_info()
	info["room"]["id"] = "0a1b2c3d-0000-0000-0000-000000000099"
	info["entities"] = []
	_send(info)
	assert_eq(_marks(), [] as Array[int], "전환 효과가 옛 방을 덮기 전")
	_view().show_room()
	assert_eq(_marks(), [] as Array[int])


func test_전투가_열리면_나를_쫓던_표시만_지운다() -> void:
	_send({"type": "entity_enter", "room_id": RoomCase.ROOM_ID, "entity": {"id": "wolf", "kind": "monster",
		"name": {"ko": "늑대"}, "cell": [3, 3], "chasing": OTHER}})
	_update({"chasing": ME})
	# 끝난 전투 상태는 새로 시작한 추적을 지우지 않는다
	_send({"type": "combat_state", "combat_id": "c", "is_over": true})
	assert_eq(_marks().size(), 2)
	_send({"type": "combat_state", "combat_id": "c", "is_over": false})
	assert_eq(_marks(), [ChaseMark.OTHER] as Array[int])
	assert_eq(_row(), "⚔ 약탈자")


func test_모르는_값은_표시하지_않고_넘어간다() -> void:
	for value: Variant in [true, 7, 1.5, "", [], {}, [ME], {"id": ME}]:
		_update({"chasing": value})
		assert_eq(_marks(), [] as Array[int], str(value))
		assert_eq(_row(), "⚔ 약탈자", str(value))
	_update({"chasing": "모르는-id"})
	assert_eq(_marks(), [ChaseMark.OTHER] as Array[int])


func test_몬스터가_아니면_표시하지_않는다() -> void:
	assert_eq(ChaseMark.of({"kind": "player", "chasing": ME}, ME), ChaseMark.NONE)
	assert_eq(ChaseMark.of({"kind": "monster", "chasing": ME}, ""), ChaseMark.OTHER, "내 id 를 아직 모른다")


## 추적이 시작되면 다음 걸음부터 한 칸 0.3초, 끝나면 원래 빠르기다
func test_move_ticks_가_바뀌면_걸음_시간도_바뀐다() -> void:
	_update({"move_ticks": 3})
	_step([2, 5], [2, 4])
	_view().advance(0.35)
	assert_true(_view().is_walking(RAIDER), "세 틱 걸음")
	_view().advance(0.6)
	assert_false(_view().is_walking(RAIDER))
	_update({"chasing": ME, "move_ticks": 1})
	_step([2, 4], [2, 3])
	_view().advance(0.2)
	assert_true(_view().is_walking(RAIDER))
	_view().advance(0.15)
	assert_false(_view().is_walking(RAIDER), "한 틱 걸음")
	_update({"chasing": null, "move_ticks": 3})
	_step([2, 3], [2, 4])
	_view().advance(0.35)
	assert_true(_view().is_walking(RAIDER), "원래 빠르기")


func _step(from: Array, to: Array) -> void:
	_send({"type": "entity_move", "room_id": RoomCase.ROOM_ID, "tick": 1, "tick_ms": 300,
		"moves": [{"entity_id": RAIDER, "from": from, "to": to}]})


func test_느낌표_자리와_크기() -> void:
	var font := ThemeDB.fallback_font
	var label := Rect2(100, 100, 60, 16)
	var mine := ChaseMark.box_of(font, ChaseMark.ME, 11, label)
	assert_true(absf(mine.get_center().x - label.get_center().x) < 0.01, "이름표 가운데")
	assert_true(mine.end.y <= label.position.y, "이름표 위")
	assert_eq(ChaseMark.size_of(ChaseMark.ME, 11), 18)
	assert_eq(ChaseMark.size_of(ChaseMark.ME, 20), 32, "글자 크기 설정을 따른다")
	assert_true(ChaseMark.size_of(ChaseMark.OTHER, 11) < 18, "남을 쫓으면 조금 작다")
	var top := Rect2(100, 3, 60, 16)
	var beside := ChaseMark.box_of(font, ChaseMark.ME, 11, top)
	assert_true(beside.position.x >= top.end.x and beside.position.y >= 0.0, "화면 위로 나가면 오른쪽")


func test_이름표_바탕은_글자를_덮고_쌓여도_겹치지_않는다() -> void:
	var font := ThemeDB.fallback_font
	var origin := Vector2(100, 200)
	var plate := RoomLabels.plate_of(font, 11, 60.0, origin)
	assert_true(absf(plate.get_center().x - (origin.x + RoomLabels.WIDTH * 0.5)) < 0.01, "글자와 같은 가운데")
	assert_eq(plate.size.x, 60.0 + RoomLabels.PLATE_PAD * 2.0)
	assert_true(plate.position.y < origin.y and plate.end.y > origin.y, "기준선 위아래")
	assert_true(plate.size.y <= font.get_height(11), "한 줄 위 이름표의 바탕과 겹치지 않는다")
	assert_eq(RoomLabels.plate_of(font, 11, 900.0, origin).size.x, RoomLabels.WIDTH + RoomLabels.PLATE_PAD * 2.0)
