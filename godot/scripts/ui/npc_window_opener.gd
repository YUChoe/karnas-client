class_name NpcWindowOpener
extends RefCounted

## NPC 를 누른 뒤 그 NPC 의 창(경매장, 거래)이 열리기까지. 창이 들고 있다.
##
## 누르면 여는 verb 만 보낸다. 곁이 아니면 서버가 곁까지 걷게 하고(`approach`), 닿으면 같은 seq 로 창의 상태를
## 보낸다. 그것이 오면 창을 연다. 이미 곁이면 답이 바로 온다. 거리는 계산하지 않는다.
## 걷는 동안 다른 곳으로 가거나 다른 대상을 고르면 그 뒤에 온 답으로는 열지 않는다.
##
## 창에는 `open_changed(open)`, `notice_requested(key, params)` 신호와 `can_open()`, `open(npc_id, 이름, 상태)`,
## `close()`, `set_gate(open)` 이 있어야 한다.

## 서버가 접근을 끝내거나 바꾸는 verb(client-to-server.md "자동 접근"). `approach(ended)` 가 오기 전에
## 도착한 답이 창을 열지 않게 보낼 때 바로 그만둔다
const STOPS: Array[String] = ["move", "move_to", "enter", "rest", "follow", "attack", "talk", "get", "open",
	"take_from", "put", "offer", MarketRules.VERB_OPEN, TradeRules.VERB_OPEN]
## 창을 닫은 누르기가 이어져(닫기의 더블클릭 등) 다시 열지 않게 받지 않는 시간(ms)
const REOPEN_GUARD_MS := 400
const TIMEOUT_KEY := "ui.market.timeout"

## 지금 시각(ms). 테스트가 바꾼다
var now_ms: Callable = Callable(Time, "get_ticks_msec")

var _verb := ""
var _modal: Control = null
var _state: GameStateStore = null
var _translator: TranslatorService = null
var _sender: ActionSender = null
## 답을 기다리는 요청의 seq 와 NPC. 기다리지 않으면 0 과 빈 문자열
var _seq := 0
var _npc_id := ""
var _closed_ms := -REOPEN_GUARD_MS


## answered: 창의 상태가 왔다는 신호
func _init(verb: String, modal: Control, answered: Signal, state: GameStateStore, translator: TranslatorService,
		sender: ActionSender) -> void:
	_verb = verb
	_modal = modal
	_state = state
	_translator = translator
	_sender = sender
	_modal.connect("open_changed", _on_open_changed)
	answered.connect(_on_answered)
	_state.approach.ended.connect(_on_approach_ended)
	_sender.action_sent.connect(_on_action_sent)
	_sender.request_rejected.connect(_on_request_rejected)
	_sender.request_timed_out.connect(_on_request_timed_out)


## 마지막으로 받은 창의 상태. 창마다 다르다
func _answer() -> Dictionary:
	return {}


## 탐험 화면, 다른 창(`others`), 전투, 대화와 잇는다. 탐험 화면이 보일 때만 열 수 있고 전투나 대화가 시작되면 닫는다.
## `others` 는 `open_changed(open)` 신호와 `close()` 가 있는 모달이고 겹쳐 열지 않는다.
func wire(main: MainScreen, others: Array[Control]) -> void:
	for path: String in ["%RoomView", "%CreatureZone", "%ObjectsZone"]:
		main.get_node(path).connect("entity_selected", on_entity_pressed)
		main.get_node(path).connect("entity_activated", on_entity_pressed)
	_modal.connect("open_changed", func(open: bool) -> void:
		main.on_overlay_changed(open)
		if open:
			for node: Control in others:
				node.call("close"))
	for node: Control in others:
		node.connect("open_changed", func(open: bool) -> void:
			if open:
				cancel()
				_modal.call("close"))
	main.visibility_changed.connect(func() -> void:
		_modal.call("set_gate", main.is_visible_in_tree())
		if not main.is_visible_in_tree():
			cancel())
	_state.combat_changed.connect(func() -> void:
		if not _state.combat.is_empty() and not Protocol.as_bool(_state.combat.get("is_over")):
			_modal.call("close"))
	_state.dialogue_changed.connect(func() -> void:
		if not _state.dialogue.is_empty():
			_modal.call("close"))


func is_waiting() -> bool:
	return _seq != 0


## NPC 를 눌렀다. 같은 NPC 를 기다리는 중이면 다시 보내지 않는다(더블클릭).
func request(npc_id: String) -> void:
	if not Protocol.as_bool(_modal.call("can_open")) or (is_waiting() and npc_id == _npc_id) \
			or _now() - _closed_ms < REOPEN_GUARD_MS:
		return
	_seq = _sender.send_action(_verb, npc_id)
	_npc_id = npc_id


func cancel() -> void:
	_seq = 0
	_npc_id = ""


## 방에서 대상을 고르거나 눌렀다. 기다리던 NPC 가 아니면 그만둔다. 빈 칸의 우클릭은 빈 id 다.
func on_entity_pressed(entity_id: String) -> void:
	if not entity_id.is_empty() and entity_id != _npc_id:
		cancel()


func _on_answered() -> void:
	var answer := _answer()
	if not is_waiting() or Protocol.as_int(answer.get("seq")) != _seq:
		return
	var npc_id := _npc_id
	cancel()
	_modal.call("open", npc_id, _translator.pick(Protocol.as_dict(_state.entities.get(npc_id)).get("name")), answer)


func _on_approach_ended(seq: int, reason: String, _message: Dictionary) -> void:
	if seq == _seq and reason != ApproachState.ARRIVED:
		cancel()


func _on_action_sent(_sent_seq: int, verb: String, _target: String, _params: Dictionary) -> void:
	if STOPS.has(verb):
		cancel()


## 거절의 안내는 창이나 조립 지점이 남긴다
func _on_request_rejected(seq: int, _payload: Dictionary) -> void:
	if seq == _seq:
		cancel()


func _on_request_timed_out(seq: int, _label: String) -> void:
	if is_waiting() and seq == _seq:
		cancel()
		_modal.emit_signal("notice_requested", TIMEOUT_KEY, {})


func _on_open_changed(open: bool) -> void:
	if not open:
		_closed_ms = _now()


func _now() -> int:
	return Protocol.as_int(now_ms.call())
