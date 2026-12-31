extends TestCase

const PHOTO_CONNECTION := preload("res://scripts/photo/photo_connection.gd")

var _seen: Array[Dictionary] = []


func test_소켓_없이_기록을_넣고_응답을_짝짓는다() -> void:
	_seen = []
	var store := GameStateStore.new()
	var dispatcher := Dispatcher.new()
	dispatcher.state = store
	var connection := PHOTO_CONNECTION.new()
	var sender := ActionSender.new()
	sender.connection = connection
	sender.set_dispatcher(dispatcher)
	connection.sender = sender
	connection.entered = func() -> bool: return true
	connection.open_window = func(_verb: String, _target: String) -> bool: return false
	connection.set_dispatcher(dispatcher)
	dispatcher.response_received.connect(func(seq: int, type: String, _payload: Dictionary) -> void:
		_seen.append({"seq": seq, "type": type}))
	var done: Array[bool] = []
	connection.replayed.connect(func() -> void: done.append(true))
	connection.frames = [
		{"d": "in", "m": {"type": "welcome", "protocol_version": Protocol.SUPPORTED_VERSIONS[0], "channel": "game"}},
		{"d": "in", "m": {"type": "login_result", "seq": 2, "success": true, "player": {"id": "me"}}},
		{"d": "out", "m": {"type": "action", "seq": 3, "verb": "request_quests"}},
		{"d": "in", "m": {"type": "quest_log", "seq": 3, "quests": []}},
	]

	connection.open("ws://127.0.0.1:1/none")
	for i: int in range(PHOTO_CONNECTION.ECHO_FRAMES + 5):
		connection._process(0.016)

	assert_eq(connection.get("_socket"), null, "소켓을 만들지 않는다")
	assert_eq(connection.get_state(), Connection.State.READY)
	assert_eq(done.size(), 1)
	# client_info 가 1 이므로 대신 보낸 요청은 2 다. 짝이 없는 로그인 응답은 그와 겹치지 않는다
	assert_eq(_seen, [{"seq": 2 + PHOTO_CONNECTION.STRAY_SEQ, "type": "login_result"}, {"seq": 2, "type": "quest_log"}])
	assert_eq(sender.pending_count(), 0)
	for node: Node in [connection, sender, store]:
		node.free()


func test_콘텐츠_요청에_저장한_조각으로_답한다() -> void:
	var store := GameStateStore.new()
	var dispatcher := Dispatcher.new()
	dispatcher.state = store
	var connection := PHOTO_CONNECTION.new()
	connection.set_dispatcher(dispatcher)
	connection.entered = func() -> bool: return false
	connection.content = func(bundle: String, version: String) -> Array:
		return [{"type": "content_chunk", "bundle": bundle, "version": version}]
	var chunks: Array[Dictionary] = []
	dispatcher.content_chunk_received.connect(func(payload: Dictionary) -> void: chunks.append(payload))
	connection.frames = [{"d": "in", "m": {"type": "welcome",
		"protocol_version": Protocol.SUPPORTED_VERSIONS[0], "channel": "game"}}]
	connection.open("")
	connection._process(0.016)
	assert_true(connection.send({"type": Protocol.CONTENT_FETCH, "seq": 7, "bundle": "quest", "version": "v"}))
	connection._process(0.016)
	assert_eq(chunks.size(), 1)
	assert_eq(Protocol.as_int(chunks[0].get("seq")), 7)
	connection.free()
	store.free()


func test_사람이_연_창의_요청은_창이_보내고_전투_전에는_방을_먼저_그린다() -> void:
	var store := GameStateStore.new()
	var dispatcher := Dispatcher.new()
	dispatcher.state = store
	var connection := PHOTO_CONNECTION.new()
	var sender := ActionSender.new()
	sender.connection = connection
	connection.sender = sender
	connection.set_dispatcher(dispatcher)
	var opened: Array[String] = []
	connection.entered = func() -> bool: return true
	connection.open_window = func(verb: String, _target: String) -> bool:
		opened.append(verb)
		return sender.send_action(verb) != 0
	var combat_before: Array[bool] = []
	connection.before_combat = func() -> void: combat_before.append(store.combat.is_empty())
	connection.frames = [
		{"d": "in", "m": {"type": "welcome", "protocol_version": Protocol.SUPPORTED_VERSIONS[0], "channel": "game"}},
		{"d": "out", "m": {"type": "action", "seq": 3, "verb": "request_inventory"}},
		{"d": "in", "m": {"type": "inventory", "seq": 3, "items": []}},
		{"d": "in", "m": {"type": "combat_state", "combat_id": "c", "enemies": [], "allies": []}},
	]

	connection.open("ws://127.0.0.1:1/none")
	for i: int in range(PHOTO_CONNECTION.ECHO_FRAMES + 5):
		connection._process(0.016)

	assert_eq(opened, ["request_inventory"])
	assert_eq(combat_before, [true])
	assert_eq(store.combat.get("combat_id"), "c")
	for node: Node in [connection, sender, store]:
		node.free()
