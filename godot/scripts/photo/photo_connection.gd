extends Connection

## 서버 대신 장면 파일의 메시지를 차례로 넣는 연결. 소켓을 만들지 않는다.
##
## 받은 메시지(`in`)는 게임이 서버에서 받을 때와 같은 디스패처로 간다. 보낸 메시지(`out`)는 화면이
## 스스로 보냈으면 그것과 짝짓고, 사람이 눌러야 나가는 것이면 대신 보낸다. 응답의 `seq` 는 짝지은 것으로 바꾼다.

signal replayed()

## 화면이 스스로 보내기를 기다리는 프레임 수
const ECHO_FRAMES := 20
## 짝이 없는 응답의 `seq` 를 이번 실행의 것과 겹치지 않게 미는 값
const STRAY_SEQ := 1000000

## 장면 파일의 `frames`
var frames: Array = []
## (묶음 이름, 판) → 조각 메시지들
var content: Callable
var sender: ActionSender = null
## 게임 화면에 들어왔는가
var entered: Callable
## 사람이 연 창의 요청이면 그 창을 열고 참을 돌려준다. (동작, 대상)
var open_window: Callable
## 전투가 시작되기 직전에 기다릴 일. 전투 화면은 마지막으로 그린 방을 배경으로 쓴다
var before_combat: Callable

var _next := 0
var _waited := 0
var _playing := false
var _fighting := false
var _replies: Array[Dictionary] = []
var _sent: Array[Dictionary] = []
## 기록한 seq → 이번 실행의 seq
var _seqs: Dictionary = {}


func _start_socket() -> void:
	_seq = 0
	_next = 0
	_waited = 0
	_playing = true
	_set_state(State.CONNECTING)
	_set_state(State.WAITING_WELCOME)


func _send_client_info() -> void:
	next_seq()


## 아무 데도 보내지 않는다. 콘텐츠 요청에만 저장한 조각으로 답한다.
func send(payload: Dictionary) -> bool:
	if _state != State.READY:
		return false
	if payload.get("type") == Protocol.CONTENT_FETCH:
		for value: Variant in Protocol.as_array(content.call(payload.get("bundle"), payload.get("version"))):
			var chunk := Protocol.as_dict(value).duplicate()
			chunk["seq"] = payload.get("seq")
			_replies.append(chunk)
	else:
		_sent.append(payload)
	return true


func _process(_delta: float) -> void:
	if not _playing:
		return
	while not _replies.is_empty():
		_deliver(_replies.pop_front())
	while _next < frames.size():
		var frame := Protocol.as_dict(frames[_next])
		var message := Protocol.as_dict(frame.get("m"))
		if frame.get("d") == "out" and not _match_sent(message):
			return
		if frame.get("d") == "in":
			if message.get("type") == Protocol.COMBAT_STATE and not _fighting:
				_fighting = true
				_playing = false
				await before_combat.call()
				_playing = true
			_deliver(_with_live_seq(message))
		_next += 1
		if not _replies.is_empty():
			return
	if bool(entered.call()):
		_playing = false
		replayed.emit()


## 보낸 것과 짝지었으면 참. 아직이면 기다리고, 오래 없으면 대신 보낸다.
func _match_sent(message: Dictionary) -> bool:
	for payload: Dictionary in _sent:
		if payload.get("type") == message.get("type") and payload.get("verb") == message.get("verb") \
				and payload.get("target") == message.get("target"):
			_seqs[Protocol.as_int(message.get("seq"))] = payload.get("seq")
			_sent.erase(payload)
			_waited = 0
			return true
	if bool(entered.call()):
		_waited += 1
	if _waited > ECHO_FRAMES:
		_waited = 0
		if message.get("type") == Protocol.ACTION and bool(open_window.call(message.get("verb"), message.get("target", ""))):
			return false
		if message.get("type") == Protocol.ACTION:
			sender.send_action(Protocol.as_string(message.get("verb")), Protocol.as_string(message.get("target")),
				Protocol.as_dict(message.get("params")))
		else:
			var fields := message.duplicate()
			fields.erase("type")
			fields.erase("seq")
			var type := Protocol.as_string(message.get("type"))
			sender.send_request(type, fields, type)
	return false


func _with_live_seq(message: Dictionary) -> Dictionary:
	if message.get("seq") == null:
		return message
	var out := message.duplicate()
	var recorded := Protocol.as_int(message.get("seq"))
	out["seq"] = _seqs.get(recorded, recorded + STRAY_SEQ)
	return out


func _deliver(message: Dictionary) -> void:
	dispatcher.handle_frame(JSON.stringify(message))
