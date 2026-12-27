extends TestCase

## 서버 접근(`approach`, combat-range design 7.3): 상태 전이, 응답 대기와 늦은 거절, 방 바뀜 정리,
## 아이소의 목표 칸과 자기 캐릭터 누르기 취소. 규칙을 끈 서버(`approach` 없음)는 지금과 같다.

const WalkCase := preload("res://tests/cases/test_room_walk.gd")
const ExploreCase := preload("res://tests/cases/test_explore_layout.gd")
const RAIDER := WalkCase.RAIDER
const ME := WalkCase.ME

var _walk: WalkCase = null
var _sender: ActionSender = null
var _connection: ExploreCase.FakeConnection = null


func before_each() -> void:
	for node: Node in [_sender, _connection]:
		if node != null:
			node.free()
	if _walk != null and _walk._state != null:
		_walk._state.free()
	_walk = WalkCase.new()
	_walk.before_each()
	_connection = ExploreCase.FakeConnection.new()
	_sender = ActionSender.new()
	_sender.connection = _connection
	_sender.set_dispatcher(_walk._dispatcher)


func _state() -> GameStateStore:
	return _walk._state


func _send(payload: Dictionary) -> void:
	_walk._send(payload)


func _started(seq: int, goal: Array = [2, 4]) -> void:
	_send({"type": "approach", "seq": seq, "verb": "attack", "target": RAIDER, "state": "started", "goal": goal})


func _ended(seq: int, reason: String, message: Variant = null) -> void:
	var payload := {"type": "approach", "seq": seq, "verb": "attack", "target": RAIDER, "state": "ended", "reason": reason}
	if message != null:
		payload["message"] = message
	_send(payload)


func _attack() -> int:
	return _sender.send_action("attack", RAIDER)


# 상태

func test_approach_는_계약_타입이다() -> void:
	assert_true(Protocol.SERVER_TYPES.has(Protocol.APPROACH))


func test_시작하면_대상과_목표_칸을_담는다() -> void:
	_walk._enter_room()
	_started(7)
	var approach := _state().approach
	assert_true(approach.is_active())
	assert_eq(approach.seq, 7)
	assert_eq(approach.verb, "attack")
	assert_eq(approach.target, RAIDER)
	assert_eq(approach.goal, Vector2i(2, 4))


func test_끝나면_지우고_알릴_문구를_넘긴다() -> void:
	_walk._enter_room()
	_started(7)
	var seen: Array = []
	_state().approach.ended.connect(func(seq: int, reason: String, message: Dictionary) -> void:
		seen.append([seq, reason, Protocol.as_string(message.get("key"))]))
	_ended(7, "target_lost", {"key": "approach.lost", "params": {"target": {"en": "Raider", "ko": "약탈자"}}})
	assert_false(_state().approach.is_active())
	assert_eq(_state().approach.target, "")
	assert_eq(seen, [[7, "target_lost", "approach.lost"]])


func test_앞_접근의_늦은_끝은_지금_접근을_지우지_않는다() -> void:
	_walk._enter_room()
	_started(7)
	_started(9, [3, 4])
	_ended(7, "replaced")
	assert_eq(_state().approach.seq, 9)
	assert_eq(_state().approach.goal, Vector2i(3, 4))


func test_방이_바뀌면_접근을_지운다() -> void:
	_walk._enter_room()
	_started(7)
	_send({"type": "room_info", "room": {"id": "other-room", "x": 1, "y": 0}, "self_cell": [4, 1], "entities": []})
	assert_false(_state().approach.is_active())


func test_같은_방의_재동기화는_접근을_지우지_않는다() -> void:
	_walk._enter_room()
	_started(7)
	_walk._enter_room()
	assert_true(_state().approach.is_active())


func test_세션이_끝나면_접근을_지운다() -> void:
	_walk._enter_room()
	_started(7)
	_state().reset_session()
	assert_false(_state().approach.is_active())


# 응답 대기

func test_시작이_원래_요청의_대기를_푼다() -> void:
	_walk._enter_room()
	var settled: Array = []
	_sender.request_settled.connect(func(seq: int, label: String, kind: String) -> void: settled.append([seq, label, kind]))
	var seq := _attack()
	_started(seq)
	assert_false(_sender.is_pending(seq))
	assert_eq(settled, [[seq, "attack", "approach"]])


func test_도착_뒤_거절을_보낸_화면에_넘긴다() -> void:
	_walk._enter_room()
	var rejected: Array[int] = []
	_sender.request_rejected.connect(func(seq: int, _p: Dictionary) -> void: rejected.append(seq))
	var seq := _attack()
	_started(seq)
	_ended(seq, "arrived")
	_send({"type": "action_rejected", "seq": seq, "verb": "attack", "target": RAIDER, "reason_code": "WRONG_STATE"})
	assert_eq(rejected, [seq])
	# 한 번만 넘긴다
	_send({"type": "action_rejected", "seq": seq, "verb": "attack", "reason_code": "WRONG_STATE"})
	assert_eq(rejected, [seq])


func test_도착하지_않고_끝난_접근의_seq_는_잊는다() -> void:
	_walk._enter_room()
	var rejected: Array[int] = []
	_sender.request_rejected.connect(func(seq: int, _p: Dictionary) -> void: rejected.append(seq))
	var seq := _attack()
	_started(seq)
	_ended(seq, "timeout")
	_send({"type": "action_rejected", "seq": seq, "verb": "attack", "reason_code": "WRONG_STATE"})
	assert_eq(rejected.size(), 0)


# 규칙을 끈 서버: approach 가 오지 않는다

func test_접근이_없으면_대기와_거절이_지금과_같다() -> void:
	_walk._enter_room()
	var rejected: Array[int] = []
	_sender.request_rejected.connect(func(seq: int, _p: Dictionary) -> void: rejected.append(seq))
	var seq := _attack()
	assert_true(_sender.is_pending(seq))
	_send({"type": "action_rejected", "seq": seq, "verb": "attack", "reason_code": "OUT_OF_RANGE"})
	assert_eq(rejected, [seq])
	assert_false(_sender.is_pending(seq))
	# 대기에 없는 seq 의 거절은 넘기지 않는다(지금 그대로)
	_send({"type": "action_rejected", "seq": seq + 50, "verb": "attack", "reason_code": "OUT_OF_RANGE"})
	assert_eq(rejected, [seq])
	assert_false(_state().approach.is_active())


func test_접근이_없으면_자기_캐릭터를_눌러도_보내지_않는다() -> void:
	_walk._enter_room()
	var view := _walk._view()
	var sent: Array[Vector2i] = []
	view.cell_requested.connect(func(cell: Vector2i) -> void: sent.append(cell))
	_walk._click(view, Vector2i(4, 1))
	assert_eq(sent.size(), 0)
	assert_eq(view.walker().destination, null)
	view.free()


# 아이소

func test_접근_중_자기_캐릭터를_누르면_제자리_move_to_로_멈춘다() -> void:
	_walk._enter_room()
	var view := _walk._view()
	var sent: Array[Vector2i] = []
	view.cell_requested.connect(func(cell: Vector2i) -> void: sent.append(cell))
	_started(7)
	_walk._click(view, Vector2i(4, 1))
	assert_eq(sent, [Vector2i(4, 1)])
	view.free()
