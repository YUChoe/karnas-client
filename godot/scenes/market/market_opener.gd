class_name MarketOpener
extends RefCounted

## 경매인을 누른 뒤 경매장 창이 열리기까지. `MarketEntry` 가 잇고 창(`MarketScreen.opener`)이 들고 있다.
##
## 누르면 `market_open` 만 보낸다. 곁이 아니면 서버가 곁까지 걷게 하고(`approach`), 닿으면 같은 seq 로
## `market_state` 를 보낸다. 그것이 오면 창을 연다. 이미 곁이면 답이 바로 온다. 거리는 계산하지 않는다.
## 걷는 동안 다른 곳으로 가거나 다른 대상을 고르면 그 뒤에 온 답으로는 열지 않는다.

## 서버가 접근을 끝내거나 바꾸는 verb(client-to-server.md "자동 접근"). `approach(ended)` 가 오기 전에
## 도착한 답이 창을 열지 않게 보낼 때 바로 그만둔다
const STOPS: Array[String] = ["move", "move_to", "enter", "rest", "follow", "attack", "talk", "get", "open",
	"take_from", "put", "offer"]
## 창을 닫은 누르기가 이어져(닫기의 더블클릭 등) 다시 열지 않게 받지 않는 시간(ms)
const REOPEN_GUARD_MS := 400

## 지금 시각(ms). 테스트가 바꾼다
var now_ms: Callable = Callable(Time, "get_ticks_msec")

var _modal: MarketScreen = null
var _state: GameStateStore = null
var _translator: TranslatorService = null
var _sender: ActionSender = null
## 답을 기다리는 `market_open` 의 seq 와 경매인. 기다리지 않으면 0 과 빈 문자열
var _seq := 0
var _npc_id := ""
var _closed_ms := -REOPEN_GUARD_MS


func _init(modal: MarketScreen, state: GameStateStore, translator: TranslatorService, sender: ActionSender) -> void:
	_modal = modal
	_state = state
	_translator = translator
	_sender = sender
	_modal.open_changed.connect(_on_open_changed)
	_state.market.state_changed.connect(_on_market_state)
	_state.approach.ended.connect(_on_approach_ended)
	_sender.action_sent.connect(_on_action_sent)
	_sender.request_rejected.connect(_on_request_rejected)
	_sender.request_timed_out.connect(_on_request_timed_out)


func is_waiting() -> bool:
	return _seq != 0


## 경매인을 눌렀다. 같은 경매인을 기다리는 중이면 다시 보내지 않는다(더블클릭).
func request(npc_id: String) -> void:
	if not _modal.can_open() or (is_waiting() and npc_id == _npc_id) or _now() - _closed_ms < REOPEN_GUARD_MS:
		return
	_seq = _sender.send_action(MarketRules.VERB_OPEN, npc_id)
	_npc_id = npc_id


func cancel() -> void:
	_seq = 0
	_npc_id = ""


## 방에서 대상을 고르거나 눌렀다. 기다리던 경매인이 아니면 그만둔다. 빈 칸의 우클릭은 빈 id 다.
func on_entity_pressed(entity_id: String) -> void:
	if not entity_id.is_empty() and entity_id != _npc_id:
		cancel()


func _on_market_state() -> void:
	var state := _state.market.state
	if not is_waiting() or Protocol.as_int(state.get("seq")) != _seq:
		return
	var npc_id := _npc_id
	cancel()
	_modal.open(npc_id, _translator.pick(Protocol.as_dict(_state.entities.get(npc_id)).get("name")), state)


func _on_approach_ended(seq: int, reason: String, _message: Dictionary) -> void:
	if seq == _seq and reason != ApproachState.ARRIVED:
		cancel()


func _on_action_sent(_sent_seq: int, verb: String, _target: String, _params: Dictionary) -> void:
	if STOPS.has(verb):
		cancel()


## 안내는 창의 흐름(`MarketFlow.on_rejected`)이 남긴다
func _on_request_rejected(seq: int, _payload: Dictionary) -> void:
	if seq == _seq:
		cancel()


func _on_request_timed_out(seq: int, _label: String) -> void:
	if is_waiting() and seq == _seq:
		cancel()
		_modal.notice_requested.emit(MarketFlow.TIMEOUT_KEY, {})


func _on_open_changed(open: bool) -> void:
	if not open:
		_closed_ms = _now()


func _now() -> int:
	return Protocol.as_int(now_ms.call())
