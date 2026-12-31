extends TestCase

## 물러선 몬스터 알림(server-to-client.md "물러선 몬스터"). 기능 선언, 두 언어 문구와 조사,
## 다른 시스템 알림과 같은 길(이벤트 기록), 걷기와 접근을 멈추지 않는지.

const ROOM_ID := "0a1b2c3d-0000-0000-0000-000000000001"
const DOG_ID := "5c1d0000-0000-0000-0000-000000000007"
const ME := "bb000000-0000-0000-0000-000000000005"
const DOG := {"en": "Feral Dog", "ko": "들개"}
const GOBLIN := {"en": "Forest Goblin", "ko": "숲 고블린"}
const LayoutCase := preload("res://tests/cases/test_room_layout.gd")

var _translator: TranslatorService = null
var _state: GameStateStore = null
var _dispatcher: Dispatcher = null


func before_each() -> void:
	for node: Node in [_state, _translator]:
		if node != null:
			node.free()
	_translator = TranslatorService.new()
	_translator.load_translations()
	_state = GameStateStore.new()
	_dispatcher = Dispatcher.new()
	_dispatcher.state = _state


func _send(payload: Dictionary) -> void:
	_dispatcher.handle_frame(JSON.stringify(payload))


func _holds_back(key: String, params: Dictionary) -> Dictionary:
	return {"type": "event", "category": "system", "message": {"key": key, "params": params}}


# 기능 선언

func test_서버가_알리면_monster_holds_back_을_선언한다() -> void:
	_state.apply_welcome({"features": ["room_cells", "journal", "monster_holds_back"]})
	assert_eq(_state.login_features(), ["room_cells", "monster_holds_back"] as Array[String])
	var fields := LoginFlow.login_fields("u", "p", _state)
	assert_true(Protocol.as_array(fields.get("features")).has("monster_holds_back"))


func test_알리지_않는_서버에는_전과_같이_보낸다() -> void:
	_state.apply_welcome({"features": ["room_cells", "journal", "dialogue_log", "dialogue_voice"]})
	assert_eq(_state.login_features(), ["room_cells", "dialogue_voice"] as Array[String])
	_state.apply_welcome({})
	assert_false(LoginFlow.login_fields("u", "p", _state).has("features"), "옛 서버에는 features 가 없다")


# 문구

func test_혼자인_몬스터_문구() -> void:
	var params := {"name": DOG, "monster_id": DOG_ID}
	assert_eq(_translator.t("monster.holds_back", params), "Feral Dog sizes you up and holds back.")
	_translator.set_locale("ko")
	assert_eq(_translator.t("monster.holds_back", params), "들개가 당신을 보고 물러섭니다.")
	assert_eq(_translator.t("monster.holds_back", {"name": GOBLIN}), "숲 고블린이 당신을 보고 물러섭니다.")


func test_무리_문구() -> void:
	var params := {"name": DOG, "count": 3, "monster_id": DOG_ID}
	assert_eq(_translator.t("monster.holds_back.pack", params), "The Feral Dog pack (3) sizes you up and holds back.")
	_translator.set_locale("ko")
	assert_eq(_translator.t("monster.holds_back.pack", params), "들개 3마리가 당신을 보고 물러섭니다.")
	# JSON 은 숫자를 float 으로 읽는다. 2.0 이 아니라 2 로 보인다
	var parsed: Dictionary = JSON.parse_string(JSON.stringify({"name": GOBLIN, "count": 2}))
	assert_eq(_translator.t("monster.holds_back.pack", parsed), "숲 고블린 2마리가 당신을 보고 물러섭니다.")


func test_조사_표기가_화면에_남지_않는다() -> void:
	_translator.set_locale("ko")
	for key: String in ["monster.holds_back", "monster.holds_back.pack"]:
		for name: Dictionary in [DOG, GOBLIN]:
			var text := _translator.t(key, {"name": name, "count": 2})
			assert_false(text.contains("이(가)") or text.contains("{") or text.contains("|"), text)


# 화면 길

func test_다른_시스템_알림처럼_이벤트_기록에_들어간다() -> void:
	var seen: Array[Dictionary] = []
	_state.event_received.connect(func(entry: Dictionary) -> void: seen.append(entry))
	_send(_holds_back("monster.holds_back", {"name": DOG, "monster_id": DOG_ID}))
	assert_eq(seen.size(), 1)
	assert_eq(seen[0].get("category"), "system")
	assert_eq(_translator.render(Protocol.as_dict(seen[0].get("message"))), "Feral Dog sizes you up and holds back.")
	assert_eq(_state.event_log.size(), 1)


## 방에 들어서자마자 온 알림의 글. light: 방의 밝기 값, mob·mate: 두 몹의 칸(하나의 무리), mine: 내가 든 빛
func _on_enter(light: String, mob: Array, mate: Array = [], mine: Variant = null, key: String = "monster.holds_back") -> String:
	_send({"type": "welcome", "protocol_version": 1, "channel": "game", "features": ["room_cells", "monster_holds_back", "light"]})
	_send({"type": "player_state", "player": {"id": ME, "display_name": "Dora", "light": mine}})
	var entities: Array = [{"id": DOG_ID, "kind": "monster", "name": DOG, "cell": mob, "pack_id": "p"}]
	if not mate.is_empty():
		entities.append({"id": "mate", "kind": "monster", "name": DOG, "cell": mate, "pack_id": "p"})
	_send({"type": "room_info", "room": {"id": ROOM_ID, "x": 0, "y": 0, "room_type": "gate", "exits": ["north"],
		"layout": LayoutCase.sample(), "light": light}, "self_cell": [4, 1], "time_of_day": "day", "entities": entities})
	_send(_holds_back(key, {"name": DOG, "count": 2, "monster_id": DOG_ID}))
	return _translator.render(Protocol.as_dict(Protocol.as_dict(_state.event_log[-1]).get("message")))


func test_보이지_않는_몹은_이름을_말하지_않는다() -> void:
	const SEEN := "Feral Dog sizes you up and holds back."
	const HIDDEN := "Something in the dark sizes you up and holds back."
	assert_eq(_on_enter("dark", [6, 6]), HIDDEN)
	assert_eq(_on_enter("lit", [6, 6]), SEEN)
	assert_eq(_on_enter("sky", [6, 6]), SEEN, "낮의 바깥")
	assert_eq(_on_enter("dark", [5, 2]), SEEN, "바로 곁")
	assert_eq(_on_enter("dark", [4, 3]), HIDDEN)
	assert_eq(_on_enter("dark", [4, 3], [], {"kind": "torch", "radius": 2}), SEEN, "횃불이 비춘다")


func test_무리는_한_마리라도_보이면_이름을_말한다() -> void:
	const PACK := "monster.holds_back.pack"
	assert_eq(_on_enter("dark", [6, 6], [7, 6], null, PACK), "A pack in the dark sizes you up and holds back.")
	assert_eq(_on_enter("dark", [6, 6], [5, 2], null, PACK), "The Feral Dog pack (2) sizes you up and holds back.")
	_translator.set_locale("ko")
	assert_eq(_on_enter("dark", [6, 6], [7, 6], null, PACK), "어둠 속에서 한 무리가 당신을 보고 물러섭니다.")


func test_걷는_중에_와도_걸음과_접근을_멈추지_않는다() -> void:
	_send({"type": "welcome", "protocol_version": 1, "channel": "game",
		"features": ["room_cells", "monster_holds_back"], "move_tick_ms": 300})
	_send({"type": "room_info", "room": {"id": ROOM_ID, "x": 0, "y": 0,
		"room_type": "gate", "exits": ["north"], "layout": LayoutCase.sample()},
		"self_cell": [4, 1], "time_of_day": "day",
		"entities": [{"id": DOG_ID, "kind": "monster", "disposition": "hostile", "name": DOG, "cell": [2, 5]}]})
	_send({"type": "player_state", "player": {"id": ME, "display_name": "Dora", "cell": [4, 1]}})
	_send({"type": "approach", "seq": 9, "verb": "attack", "target": DOG_ID, "state": "started", "goal": [2, 4]})
	var stopped: Array[int] = []
	_state.self_walk_stopped.connect(func() -> void: stopped.append(1))
	_send(_holds_back("monster.holds_back", {"name": DOG, "monster_id": DOG_ID}))
	_send(_holds_back("monster.holds_back.pack", {"name": DOG, "count": 2, "monster_id": DOG_ID}))
	assert_eq(stopped.size(), 0, "걸음 멈춤 신호를 내지 않는다")
	assert_true(_state.approach.is_active(), "자동 접근이 그대로다")
	assert_eq(_state.approach.seq, 9)
