class_name MarketFlow
extends RefCounted

## 경매장 쓰기 흐름: 2단계 인증, 확인, 중복 송신 막기, 거절 처리.
##
## 화면은 그림만 그리고 이 클래스가 "지금 무엇을 보낼 수 있고 무엇을 물어야 하는가" 를 정한다.
## 서버 없이 가짜 메시지로 시험할 수 있게 송신은 `Callable` 로 받는다.
##
## 쓰기 하나를 누르면: 자격이 막혔으면 이유를 안내하고 끝낸다. 2단계 인증이 풀려 있지 않으면 하려던 일
## (`intent`)을 들고 코드 입력을 띄운다. 코드가 받아들여져 `market_state.mfa.unlocked` 가 오면 하려던 일을
## 이어서 확인받는다. 확인하면 보낸다. 응답이 올 때까지 같은 쓰기를 다시 보내지 않는다.
##
## 인증 코드는 `submit_code` 를 지나 송신 `Callable` 로만 간다. 이 클래스는 코드를 필드나 신호에
## 담지 않는다.
##
## `intent` 는 `{verb, params, text_key, text_params, confirm}` 이다. `confirm` 이 거짓이면 확인 없이 보낸다.

## 확인 창을 띄워야 한다
signal confirm_needed(intent: Dictionary)
## 코드 입력(`code`)이나 계정 화면 안내(`enroll`)를 띄워야 한다. `url` 은 `enroll` 일 때 웹 계정 화면 주소다
signal auth_needed(mode: String, url: String)
## 인증 입력을 닫아도 된다
signal auth_finished()
## 사용자에게 보일 안내 `{key, params}`. 빈 key 면 지운다
signal notice(message: Dictionary)
## 쓰기 중복을 막는 중인지 바뀌었다
signal busy_changed(busy: bool)
## 목록과 상세, 내 경매를 다시 받을 때가 됐다
signal refresh_requested()
## 창을 닫아야 한다(경매장이 닫혔다)
signal close_requested()

const SEND_FAILED_KEY := "ui.market.send_failed"
const TIMEOUT_KEY := "ui.market.timeout"
const UNLOCKED_KEY := "ui.market.unlocked"
const BAD_CODE_KEY := "ui.market.code.bad"
const CLAIMS_PARTIAL_KEY := "ui.market.claims.partial"
const CLAIMS_WAIT_KEY := "ui.market.claims.partial_wait"
const DONE_KEY := "ui.market.done."
const ELIGIBLE_KEY := "ui.market.eligible."

var npc_id := ""

var _store: MarketStore = null
var _translator: TranslatorService = null
## `Callable(verb: String, params: Dictionary) -> int`. 보낸 요청의 seq, 못 보내면 0
var _send: Callable = Callable()
## 응답을 기다리는 요청. seq → intent(코드는 담지 않는다)
var _inflight: Dictionary = {}
## 2단계 인증 뒤에 이어 할 일
var _resume: Dictionary = {}
## 지금 확인받는 중인 일
var _confirming: Dictionary = {}
## 코드를 보내고 풀림 응답을 기다린다
var _awaiting_unlock := false
## 이어서 보낼 수령함 행(`begin_claims`)
var _claim_queue: Array[Dictionary] = []
## 지금 받는 수령함 묶음의 전체 수량과 지금까지 받은 수량(안내용)
var _batch_total := 0
var _batch_received := 0


func bind(store: MarketStore, translator: TranslatorService, send: Callable) -> void:
	_store = store
	_translator = translator
	_send = send


func is_busy() -> bool:
	return not _inflight.is_empty()


func has_resume() -> bool:
	return not _resume.is_empty()


func confirming() -> Dictionary:
	return _confirming


func reset() -> void:
	var was_busy := is_busy()
	_inflight.clear()
	_resume = {}
	_confirming = {}
	_awaiting_unlock = false
	_claim_queue = []
	_batch_total = 0
	_batch_received = 0
	npc_id = ""
	if was_busy:
		busy_changed.emit(false)


## 수령함 묶음을 받는다. 첫 행을 보내고 나머지는 응답이 올 때마다 차례로 보낸다(요청 제한을 넘지 않게
## 한 번에 하나씩). 중간에 거절되면 남은 행은 보내지 않고 수령함에 그대로 둔다
func begin_claims(intents: Array[Dictionary]) -> void:
	if is_busy() or intents.is_empty():
		return
	_claim_queue = intents.slice(1)
	_batch_total = 0
	_batch_received = 0
	for intent: Dictionary in intents:
		_batch_total += Protocol.as_int(intent.get("claim_quantity"), 1)
	begin(intents[0])
	if not is_busy() and _resume.is_empty():
		_claim_queue = []
		_batch_total = 0


## 보내려고 줄 세운 수령함 행이 남았는가
func has_queued_claims() -> bool:
	return not _claim_queue.is_empty()


## 읽기 verb. 응답을 기다리는 동안에도 다시 보낼 수 있다.
func read(verb: String, params: Dictionary = {}) -> void:
	if _send.is_valid():
		_send.call(verb, params)


## 쓰기를 시작한다. 막혀 있으면 안내하고 끝, 인증이 필요하면 코드 입력, 아니면 확인으로 간다.
func begin(intent: Dictionary) -> void:
	if is_busy():
		return
	notice.emit({})
	var blocked := MarketRules.eligible_block(_store.state)
	if not blocked.is_empty():
		notice.emit({"key": ELIGIBLE_KEY + blocked, "params": {}})
		return
	match MarketRules.mfa_mode(_store.state):
		MarketRules.MFA_UNENROLLED:
			_resume = intent
			auth_needed.emit("enroll", Protocol.as_string(_store.mfa().get("account_url")))
		MarketRules.MFA_LOCKED:
			_resume = intent
			auth_needed.emit("code", "")
		_:
			_ask(intent)


## 하려던 일 없이 코드만 넣는다(머리줄 [인증])
func begin_auth() -> void:
	if is_busy():
		return
	match MarketRules.mfa_mode(_store.state):
		MarketRules.MFA_UNENROLLED:
			auth_needed.emit("enroll", Protocol.as_string(_store.mfa().get("account_url")))
		MarketRules.MFA_LOCKED:
			auth_needed.emit("code", "")


## 인증 입력을 취소했다. 하려던 일도 버린다
func cancel_auth() -> void:
	_resume = {}
	_claim_queue = []
	_batch_total = 0
	auth_finished.emit()


## 코드를 보낸다. 형식이 틀리면 보내지 않는다. 코드는 어디에도 남기지 않는다.
func submit_code(raw: String) -> void:
	if is_busy():
		return
	var code := MarketRules.clean_code(raw)
	if code.is_empty():
		notice.emit({"key": BAD_CODE_KEY, "params": {}})
		return
	_dispatch({"verb": MarketRules.VERB_UNLOCK, "params": {}, "confirm": false}, {"code": code})


## 확인 창에서 "확인". 보낸다.
func accept() -> void:
	var intent := _confirming
	_confirming = {}
	if not intent.is_empty():
		_dispatch(intent, Protocol.as_dict(intent.get("params")))


func cancel_confirm() -> void:
	_confirming = {}


## 상태(`market_state`)가 왔다. 인증이 풀렸으면 하려던 일을 이어서 확인받는다.
func on_state_changed() -> void:
	if MarketRules.mfa_mode(_store.state) != MarketRules.MFA_UNLOCKED:
		return
	if _awaiting_unlock:
		_awaiting_unlock = false
		auth_finished.emit()
		notice.emit({"key": UNLOCKED_KEY, "params": {}})
	if _resume.is_empty():
		return
	var intent := _resume
	_resume = {}
	auth_finished.emit()
	_ask(intent)


## 쓰기가 성공했다.
func on_result(payload: Dictionary) -> void:
	var verb := Protocol.as_string(payload.get("verb"))
	if MarketRules.is_write(verb):
		notice.emit({"key": DONE_KEY + verb, "params": {}})
		if verb == MarketRules.VERB_CLAIM:
			_batch_received += Protocol.as_int(Protocol.as_dict(payload.get("claimed")).get("quantity"), 1)
		# 수령함 묶음을 받는 중이면 마지막 행이 끝났을 때 한 번만 다시 받는다
		if _claim_queue.is_empty():
			_batch_total = 0
			refresh_requested.emit()


## 요청이 끝났다(성공이든 거절이든). 같은 쓰기를 다시 보낼 수 있다.
func on_settled(seq: int) -> void:
	if _inflight.has(seq):
		_inflight.erase(seq)
		busy_changed.emit(is_busy())
		if not _claim_queue.is_empty():
			var next: Dictionary = _claim_queue.pop_front()
			_dispatch(next, Protocol.as_dict(next.get("params")))


func on_timed_out(seq: int) -> void:
	if _inflight.has(seq):
		_inflight.erase(seq)
		busy_changed.emit(is_busy())
		var timeout := {"key": TIMEOUT_KEY, "params": {}}
		notice.emit(timeout)
		_stop_claims(timeout)


## 거절. `on_settled` 보다 먼저 불려야 보낸 일을 알 수 있다.
func on_rejected(seq: int, payload: Dictionary) -> void:
	var verb := Protocol.as_string(payload.get("verb"))
	if not MarketRules.is_market_verb(verb):
		return
	if verb == MarketRules.VERB_UNLOCK:
		_awaiting_unlock = false
	var intent := Protocol.as_dict(_inflight.get(seq))
	var code := Protocol.as_string(payload.get("reason_code"))
	var message := MarketRules.reject_message(payload, _translator)
	var params := Protocol.as_dict(Protocol.as_dict(payload.get("message")).get("params"))
	# 열기 자체가 거절되면 열 수 없는 경매장이다. 안내를 남기고 닫는다
	if verb == MarketRules.VERB_OPEN:
		notice.emit(message)
		close_requested.emit()
		return
	notice.emit(message)
	if verb == MarketRules.VERB_CLAIM:
		_stop_claims(message, code == Protocol.RATE_LIMITED)
	match code:
		Protocol.MFA_REQUIRED:
			if not intent.is_empty():
				_resume = intent
			auth_needed.emit("code", "")
		Protocol.MFA_NOT_ENROLLED:
			auth_needed.emit("enroll", Protocol.as_string(params.get("account_url"),
				Protocol.as_string(_store.mfa().get("account_url"))))
		Protocol.SERVICE_UNAVAILABLE:
			close_requested.emit()
		Protocol.PRICE_CHANGED:
			_reconfirm_price(intent, params)
			refresh_requested.emit()
		Protocol.NOT_OPEN, Protocol.ENDED, Protocol.WRONG_MODE, Protocol.ITEM_MOVED, Protocol.INSUFFICIENT_SUPPLY, \
		Protocol.INSUFFICIENT_QUANTITY:
			refresh_requested.emit()


## 수령함 묶음을 받다가 멈췄다(거절이나 시간 초과). 까닭과 관계없이 목록을 다시 받아 받은 행이 사라지게 하고,
## 일부를 받았거나 요청 제한이면 받은 수와 남은 수를 안내한다. 남은 줄은 보내지 않는다
func _stop_claims(reason: Dictionary, rate_limited: bool = false) -> void:
	if _batch_total <= 0:
		_claim_queue = []
		return
	var received := _batch_received
	var left := maxi(_batch_total - received, 0)
	_batch_total = 0
	_batch_received = 0
	_claim_queue = []
	refresh_requested.emit()
	var args := {"received": received, "left": left}
	if rate_limited:
		notice.emit({"key": CLAIMS_WAIT_KEY, "params": args})
	elif received > 0:
		args["reason"] = _translator.t(Protocol.as_string(reason.get("key")), Protocol.as_dict(reason.get("params")))
		notice.emit({"key": CLAIMS_PARTIAL_KEY, "params": args})


## 확인받았던 가격이 바뀌었다. 새 가격으로 다시 확인받는다.
func _reconfirm_price(intent: Dictionary, params: Dictionary) -> void:
	if intent.is_empty() or not (params.has("price") or params.has("total")):
		return
	var fresh := intent.duplicate(true)
	# 개당 가격 묶음은 새 합계(`total`)를, 그 밖은 새 가격(`price`)을 싣는다
	var price := Protocol.as_int(params.get("total") if params.has("total") else params.get("price"))
	var send_params := Protocol.as_dict(fresh.get("params"))
	if send_params.has("expected_price"):
		send_params["expected_price"] = price
	if send_params.has("expected_total"):
		send_params["expected_total"] = price
	var text_params := Protocol.as_dict(fresh.get("text_params"))
	text_params["price"] = price
	fresh["text_params"] = text_params
	_ask(fresh)


func _ask(intent: Dictionary) -> void:
	if Protocol.as_bool(intent.get("confirm"), true):
		_confirming = intent
		confirm_needed.emit(intent)
	else:
		_dispatch(intent, Protocol.as_dict(intent.get("params")))


## 실제로 보낸다. `send_params` 는 코드처럼 기억하면 안 되는 값을 담을 수 있어 `intent` 와 따로 받는다.
func _dispatch(intent: Dictionary, send_params: Dictionary) -> void:
	if is_busy() or not _send.is_valid():
		return
	var verb := Protocol.as_string(intent.get("verb"))
	var seq := int(_send.call(verb, send_params))
	if seq == 0:
		notice.emit({"key": SEND_FAILED_KEY, "params": {}})
		return
	_inflight[seq] = intent
	_awaiting_unlock = verb == MarketRules.VERB_UNLOCK
	busy_changed.emit(true)
	notice.emit({})
