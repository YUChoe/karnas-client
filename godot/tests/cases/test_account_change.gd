extends TestCase

## 로그아웃하고 다른 계정으로 들어오면 앞 계정의 것이 화면에 남지 않는다. 같은 계정이 끊겼다가
## 다시 붙으면 기록이 그대로 남는다.

const COMBAT_SCENE := preload("res://scenes/combat/combat.tscn")
const ExploreCase := preload("res://tests/cases/test_explore_layout.gd")
const RoomCase := preload("res://tests/cases/test_room_view.gd")
const TranscriptCase := preload("res://tests/cases/test_dialogue_transcript.gd")
const FIRST := "cf65f7f3-0000-0000-0000-0000000000a1"
const SECOND := "cf65f7f3-0000-0000-0000-0000000000a2"

var _explore: ExploreCase = null
var _state: GameStateStore = null
var _main: MainScreen = null
var _combat: CombatScreen = null
var _inventory: InventoryScreen = null


func before_each() -> void:
	if _combat != null:
		_combat.free()
	if _explore == null:
		_explore = ExploreCase.new()
	_explore.before_each()
	_state = _explore._state
	_main = _explore._main
	_combat = COMBAT_SCENE.instantiate()
	_explore._notify_ready(_combat)
	_combat.bind(_state, _explore._translator)
	_inventory = InventoryEntry.create(_main)
	_explore._notify_ready(_inventory)
	InventoryEntry.wire(_inventory, _main, _state, _explore._translator,
		func(_verb: String, _target: String, _params: Dictionary) -> void: pass,
		func(_key: String, _params: Dictionary = {}) -> void: pass)


func _login(id: String) -> void:
	_explore._send({"type": "login_result", "success": true, "player": {"id": id, "username": "someone"}})


## 채팅·알림·대화·전투 기록을 하나씩 남기고 컨테이너를 열어 둔다
func _play() -> void:
	_explore._send({"type": "chat", "channel": "room", "from": {"display_name": "Aldric"}, "message": "hello"})
	_explore._send({"type": "event", "category": "system", "message": {"key": "ui.rejection.WRONG_STATE"}})
	_explore._send(_explore._dialogue(TranscriptCase.two_choices()))
	_explore._send(_explore._dialogue([], false))
	_combat.add_log_message({"key": "ui.rejection.WRONG_STATE", "params": {}})
	_inventory.open()
	_explore._send({"type": "container_contents", "container_id": "c-1", "items": []})
	_chat_input().text = "half written"


func _log() -> EventLog:
	return _main.get_node("%EventLog") as EventLog


func _combat_log() -> EventLog:
	return _combat.get_node("%CombatLog") as EventLog


func _chat_input() -> LineEdit:
	return _main.get_node("%ChatBar").get_node("%MessageEdit") as LineEdit


func test_다른_계정으로_로그인하면_앞_계정의_것을_비운다() -> void:
	_login(FIRST)
	_play()
	assert_true(_log().entry_count() >= 3)
	assert_true(_inventory.is_open())
	_state.apply_logout_result({})
	_login(SECOND)
	assert_eq(_log().entry_count(), 0, "탐험 기록")
	assert_eq((_log().get_node("%LogView") as RichTextLabel).get_parsed_text(), "")
	assert_eq(_combat_log().entry_count(), 0, "전투 기록")
	assert_eq(_state.chat_log.size() + _state.event_log.size(), 0, "상태 저장소")
	assert_eq(_chat_input().text, "", "쓰다 만 채팅")
	assert_false(_inventory.is_open(), "열어 둔 컨테이너")


## 대화하는 중에 로그아웃하면 그 대화가 끝난 것으로 기록에 옮겨진다. 그것도 남지 않는다
func test_대화하다_로그아웃해도_남지_않는다() -> void:
	_login(FIRST)
	_explore._send(_explore._dialogue(TranscriptCase.two_choices()))
	_state.apply_logout_result({})
	assert_true(_log().entry_count() > 0)
	_login(SECOND)
	assert_eq(_log().entry_count(), 0)


func test_같은_계정이_다시_붙으면_기록이_남는다() -> void:
	_login(FIRST)
	_play()
	var count := _log().entry_count()
	# 끊기면 조립 지점이 세션을 비운다(boot)
	_state.reset_session()
	_login(FIRST)
	assert_eq(_log().entry_count(), count, "탐험 기록")
	assert_eq(_combat_log().entry_count(), 1, "전투 기록")
	assert_eq(_state.chat_log.size(), 1)
	assert_eq(_state.event_log.size(), 1)
	assert_eq(_chat_input().text, "half written")


## 로그인에 실패해도 마지막 계정은 그대로다
func test_로그인_거절은_계정을_바꾸지_않는다() -> void:
	_login(FIRST)
	_play()
	var count := _log().entry_count()
	_state.reset_session()
	_explore._send({"type": "login_result", "success": false, "reason_code": "INVALID_CREDENTIALS"})
	_login(FIRST)
	assert_eq(_log().entry_count(), count)


## 앞 계정이 보낸 이동의 도착 줄과 방 설명은 새 계정 것이 아니다. 새 계정은 방 설명을 새로 받는다
func test_다른_계정은_같은_방에서도_방_설명을_새로_남긴다() -> void:
	var room := RoomCase.new()
	_explore._send(room._welcome(["room_cells"]))
	_login(FIRST)
	_explore._send(room._room_info())
	var first := _log().entry_count()
	_explore._sender.send_action("move", "", {"direction": "north"})
	_state.apply_logout_result({})
	_login(SECOND)
	_explore._send(room._room_info())
	assert_eq(_log().entry_count(), first, "방 설명만, 도착 줄은 없다")
