extends TestCase

## 이름표 위에 잠시 뜨는 말과 표현(`RoomSpeech`). 누구의 글인지는 엔티티 id 로만 정한다.

const MAIN_SCENE := preload("res://scenes/main/main.tscn")
const RoomCase := preload("res://tests/cases/test_room_view.gd")
const ExploreCase := preload("res://tests/cases/test_explore_layout.gd")
const ME := RoomCase.ME
const FRIEND := "cc000000-0000-0000-0000-000000000006"
const AREA := Rect2(0, 0, 400, 300)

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
	_translator.set_locale("ko")
	_connection = ExploreCase.FakeConnection.new()
	_sender = ActionSender.new()
	_sender.connection = _connection
	_sender.set_dispatcher(_dispatcher)
	_main = MAIN_SCENE.instantiate()
	ExploreCase.new()._notify_ready(_main)
	_main.bind(_state, _translator, _sender)
	_enter("bright")


func after_all() -> void:
	_free_all()


func _send(payload: Dictionary) -> void:
	_dispatcher.handle_frame(JSON.stringify(payload))


## 친구는 어두운 방에서 내 둘레 빛이 닿지 않는 (2, 5) 에 선다
func _enter(light: String, room_id: String = RoomCase.ROOM_ID) -> void:
	_send(_room._welcome(["room_cells", "light"]))
	_send(_room._player_state([4, 1]))
	var info := _room._room_info()
	info["room"]["id"] = room_id
	info["room"]["light"] = light
	info["entities"] = [{"id": FRIEND, "kind": "player", "name": {"en": "Birch", "ko": "자작"}, "cell": [2, 5]}]
	_send(info)
	_view().show_room()


func _chat(from: String, text: String, channel: String = "room") -> void:
	_send({"type": "chat", "channel": channel, "from": {"id": from, "display_name": "자작"}, "message": text})


func _emote(key: String, params: Dictionary = {}) -> void:
	_send({"type": "event", "category": "social", "message": {"key": key, "params": params}})


func _view() -> RoomView:
	return _main.get_node("%RoomView") as RoomView


func _speech() -> RoomSpeech:
	return _view().speech


func _lines(id: String) -> Array[String]:
	return _speech().lines_of(id)


func _first(id: String) -> Dictionary:
	return Protocol.as_dict(Protocol.as_array(_speech()._said.get(id))[0])


## 이름표를 그린 사람 가운데 글이 뜬 사람. 화면과 같은 길(`_label_items` → `place` → `_blocks`)이다
func _shown() -> Array[String]:
	var plates: Dictionary = {}
	for item: Dictionary in _view()._label_items():
		plates[item.get("id")] = Rect2(200, 200, 40, 14)
	_speech().size = Vector2(1232, 430)
	_speech().place(plates, 0.0)
	var out: Array[String] = []
	for block: Dictionary in _speech()._blocks():
		out.append(str(Protocol.as_dict(block.get("line")).get("text")))
	return out


func test_내_말과_다른_사람의_말이_그_사람_위에_뜬다() -> void:
	_chat(ME, "안녕하세요")
	_chat(FRIEND, "Hello there")
	assert_eq(_lines(ME), ["안녕하세요"] as Array[String])
	assert_eq(_lines(FRIEND), ["Hello there"] as Array[String])
	assert_eq(_shown().size(), 2)
	assert_eq(_state.chat_log.size(), 2, "기록은 그대로 남는다")


## 서버가 파티 말을 보낸 화면은 파티원의 화면이다. 지금 서버에는 파티가 없어 프레임으로만 본다
func test_파티_말은_방_말과_다른_색으로_뜬다() -> void:
	_chat(FRIEND, "모두 이쪽으로", "party")
	_chat(ME, "갈게요", "party")
	_chat(ME, "방 말")
	assert_eq(_lines(FRIEND), ["모두 이쪽으로"] as Array[String])
	assert_eq(_lines(ME), ["갈게요", "방 말"] as Array[String])
	assert_eq(Protocol.as_int(_first(FRIEND).get("kind")), RoomSpeech.PARTY)
	assert_eq(Protocol.as_int(_first(ME).get("kind")), RoomSpeech.PARTY)
	assert_ne(RoomSpeech.COLOURS[RoomSpeech.PARTY], RoomSpeech.COLOURS[RoomSpeech.SPEECH])


func test_다른_방이나_어둠_속_파티원의_말은_뜨지_않는다() -> void:
	_chat("dd000000-0000-0000-0000-000000000007", "다른 방에서", "party")
	assert_true(_speech()._said.is_empty())
	_enter("dark")
	_chat(FRIEND, "어둠 속에서", "party")
	assert_eq(_shown(), [] as Array[String])


func test_귓속말과_모르는_채널은_띄우지_않는다() -> void:
	for channel: String in ["whisper", "future", ""]:
		_chat(FRIEND, "비밀", channel)
	assert_eq(_lines(FRIEND), [] as Array[String])
	assert_eq(_state.chat_log.size(), 3)


func test_방에_없는_사람과_id_가_없는_말은_띄우지_않는다() -> void:
	_chat("dd000000-0000-0000-0000-000000000007", "여기 없음")
	_chat("", "누구")
	_send({"type": "chat", "channel": "room", "message": "누구"})
	assert_true(_speech()._said.is_empty())


func test_표현은_이름_없이_뜨고_몸짓만_기울인다() -> void:
	_emote("emote.wave.self")
	_emote("emote.follow_me.other", {"username": "자작", "actor_id": FRIEND})
	assert_eq(_lines(ME), ["손을 흔듭니다."] as Array[String])
	assert_eq(_lines(FRIEND), ["저를 따라오십시오!"] as Array[String])
	assert_eq(Protocol.as_int(_first(ME).get("kind")), RoomSpeech.GESTURE)
	assert_eq(Protocol.as_int(_first(FRIEND).get("kind")), RoomSpeech.SPEECH, "빠른 대화는 말이다")


func test_actor_id_가_없는_서버의_표현은_기록만_남긴다() -> void:
	_emote("emote.wave.other", {"username": "자작"})
	assert_true(_speech()._said.is_empty(), "이름으로 사람을 찾지 않는다")
	assert_eq(_state.event_log.size(), 1)


func test_표현이_아닌_알림은_띄우지_않는다() -> void:
	_emote("follow.broadcast", {"username": "자작", "actor_id": FRIEND})
	_emote("combat.hit", {"actor_id": FRIEND})
	_emote("emote.no_such.other", {"actor_id": FRIEND})
	_emote("emote.wave", {"actor_id": FRIEND})
	assert_true(_speech()._said.is_empty())


func test_모든_표현에_두_언어의_이름_없는_문장이_있다() -> void:
	for locale: String in ["ko", "en"]:
		_translator.set_locale(locale)
		for emote_id: String in Emotes.IDS:
			var text := Emotes.overhead_text(emote_id, _translator)
			assert_false(text.is_empty() or text.contains("{"), "%s %s: %s" % [locale, emote_id, text])


func test_시간이_지나면_흐려지고_사라진다() -> void:
	_chat(ME, "안녕")
	var life := RoomSpeech.seconds_for("안녕")
	assert_eq(RoomSpeech.alpha_at(0.0, life), 1.0)
	assert_eq(RoomSpeech.alpha_at(life - RoomSpeech.FADE_SECONDS * 0.5, life), 0.5)
	_speech().advance(life - 0.1)
	assert_eq(_lines(ME).size(), 1)
	assert_true(_speech().is_processing())
	_speech().advance(0.2)
	assert_eq(_lines(ME).size(), 0)
	assert_false(_speech().is_processing(), "띄울 것이 없으면 멈춘다")


func test_보이는_시간은_길이를_따르고_한도가_있다() -> void:
	assert_eq(RoomSpeech.seconds_for("응"), RoomSpeech.MIN_SECONDS)
	assert_true(RoomSpeech.seconds_for("가".repeat(40)) > RoomSpeech.seconds_for("가".repeat(20)))
	assert_eq(RoomSpeech.seconds_for("가".repeat(500)), RoomSpeech.MAX_SECONDS)


func test_이어서_말하면_쌓이고_오래된_것부터_빠진다() -> void:
	for i: int in range(RoomSpeech.MAX_STACK + 2):
		_chat(ME, "말 %d" % i)
	assert_eq(_lines(ME), ["말 2", "말 3", "말 4"] as Array[String])
	_speech().advance(1.0)
	_chat(ME, "새 말")
	_speech().advance(RoomSpeech.MIN_SECONDS - 0.5)
	assert_eq(_lines(ME), ["새 말"] as Array[String], "먼저 한 말이 먼저 사라진다")


func test_어두워서_이름표가_없는_사람의_말은_그리지_않는다() -> void:
	_enter("dark")
	assert_true(_view().sight.is_unseen(FRIEND))
	_chat(FRIEND, "여기야")
	_chat(ME, "어디야")
	assert_eq(_shown(), ["어디야"] as Array[String])
	assert_eq(_state.chat_log.size(), 2, "기록 창은 그대로다")
	# 횃불을 들어 이름표가 보이면 글도 보인다
	_send({"type": "entity_update", "entity_id": FRIEND, "changes": {"light": {"kind": "torch", "radius": 2}}})
	assert_eq(_shown().size(), 2)


func test_방을_옮기면_바로_지운다() -> void:
	_chat(ME, "안녕")
	_chat(FRIEND, "안녕")
	# 같은 방을 다시 받은 것은 이동이 아니다
	_send(_state_room_info(RoomCase.ROOM_ID))
	assert_eq(_lines(ME).size(), 1)
	_send(_state_room_info("0a1b2c3d-0000-0000-0000-000000000099"))
	assert_true(_speech()._said.is_empty(), "전환 효과가 덮기 전에 지운다")


func _state_room_info(room_id: String) -> Dictionary:
	var info := _room._room_info()
	info["room"]["id"] = room_id
	info["entities"] = [{"id": FRIEND, "kind": "player", "name": {"ko": "자작"}, "cell": [2, 5]}]
	return info


func test_그_사람이_나가면_바로_지운다() -> void:
	_chat(FRIEND, "잘 있어")
	_send({"type": "entity_leave", "room_id": RoomCase.ROOM_ID, "entity_id": FRIEND, "direction": "east"})
	assert_eq(_lines(FRIEND), [] as Array[String], "출구로 걸어 나가는 동안에도 남지 않는다")


func test_전투_중에는_띄우지_않고_지운다() -> void:
	_chat(ME, "앞")
	_send({"type": "combat_state", "combat_id": "c", "is_over": false})
	_chat(ME, "도와줘")
	assert_true(_speech()._said.is_empty())
	_send({"type": "combat_state", "combat_id": "c", "is_over": true})
	_chat(ME, "이겼다")
	assert_eq(_lines(ME), ["이겼다"] as Array[String])


func test_태그가_든_글은_그대로_그린다() -> void:
	var text := "[b]굵게[/b] [color=red]빨강[/color] {username} %s <i>x</i>"
	_chat(FRIEND, text)
	assert_eq(_lines(FRIEND), [text] as Array[String])
	var shaped := _speech()._shape(text, false)
	assert_eq(shaped.get_range().y, text.length(), "한 글자도 빠지지 않는다")


func test_긴_글은_줄을_바꾸고_줄_수를_넘으면_줄인다() -> void:
	for text: String in ["나무 아래에서 만나 함께 걸어갑시다 ".repeat(12), "W".repeat(400)]:
		var shaped := _speech()._shape(text, false)
		var one := _speech()._shape("가", false)
		assert_true(shaped.get_line_count() > RoomSpeech.MAX_LINES)
		assert_true(shaped.get_size().y <= one.get_size().y * RoomSpeech.MAX_LINES + 1.0, "세 줄까지만")
		assert_true(shaped.get_size().x <= TextSize.px(RoomSpeech.WIDTH) + 1.0)


func test_글은_이름표_위에_새것이_아래로_쌓인다() -> void:
	var plate := Rect2(180, 200, 40, 14)
	var boxes := RoomSpeech.stack([Vector2(60, 15), Vector2(100, 15)] as Array[Vector2], plate, AREA, [plate] as Array[Rect2])
	assert_eq(boxes.size(), 2)
	assert_true(boxes[0].end.y <= boxes[1].position.y and boxes[1].end.y <= plate.position.y)
	assert_eq(boxes[0].get_center().x, plate.get_center().x)


func test_화면_가장자리에서_안으로_민다() -> void:
	var wide: Array[Vector2] = [Vector2(200, 15)]
	for x: float in [-20.0, 390.0]:
		var box := RoomSpeech.stack(wide, Rect2(x, 200, 40, 14), AREA, [] as Array[Rect2])[0]
		assert_true(AREA.encloses(box), str(box))


func test_위가_모자라면_오래된_글을_빼고_그래도_모자라면_이름표_아래다() -> void:
	var sizes: Array[Vector2] = [Vector2(50, 15), Vector2(50, 15), Vector2(50, 15)]
	var boxes := RoomSpeech.stack(sizes, Rect2(180, 40, 40, 14), AREA, [] as Array[Rect2])
	assert_eq(boxes.size(), 2)
	assert_true(boxes[0].position.y >= 0.0 and boxes[1].end.y <= 40.0)
	var top := Rect2(180, 4, 40, 14)
	boxes = RoomSpeech.stack(sizes, top, AREA, [] as Array[Rect2])
	assert_eq(boxes.size(), 1)
	assert_true(boxes[0].position.y >= top.end.y)


func test_겹치면_제_이름_위에_걸친_채_옆으로_비킨다() -> void:
	var plate := Rect2(180, 200, 40, 14)
	for x: float in [222.0, 138.0]:
		var other := Rect2(x, 184, 40, 14)
		var box := RoomSpeech.stack([Vector2(100, 15)] as Array[Vector2], plate, AREA, [plate, other] as Array[Rect2])[0]
		assert_false(box.intersects(other), str(box))
		assert_eq(box.end.y, plate.position.y - RoomSpeech.GAP, "위로 올라가지 않는다")
		assert_true(box.position.x <= 200.0 and box.end.x >= 200.0, str(box))


func test_옆자리가_없으면_위로_비킨다() -> void:
	var plate := Rect2(180, 200, 40, 14)
	var other := Rect2(170, 178, 60, 14)
	var box := RoomSpeech.stack([Vector2(60, 15)] as Array[Vector2], plate, AREA, [plate, other] as Array[Rect2])[0]
	assert_false(box.intersects(other))
	assert_true(box.end.y <= other.position.y)


## 창들은 `RoomView` 뒤에 그려지므로 글이 그 위로 나오지 않는다
func test_글은_방_화면_안에_있어_창을_덮지_않는다() -> void:
	assert_true(_view().is_ancestor_of(_speech()))
	assert_eq(_speech().z_index, 0)
	assert_false(_speech().top_level)
	assert_true(_view().get_index() < _main.get_node("%DialogueModal").get_index())
	assert_eq(_speech().mouse_filter, Control.MOUSE_FILTER_IGNORE)
