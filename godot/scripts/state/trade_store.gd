class_name TradeStore
extends RefCounted

## 상인과의 거래 상태(서버 `trade`). `GameState.trade` 이다. 서버 페이로드를 그대로 담는다.

signal state_changed()
## 거래가 되었다. 새 `trade_state` 가 뒤따른다
signal result_received(payload: Dictionary)
## 서버가 창을 닫았다. reason: closed, moved, combat, dialogue, npc_gone, refused
signal closed_by_server(reason: String)

## 마지막 `trade_state` 본문. 비어 있으면 연 적이 없거나 닫혔다
var state: Dictionary = {}


func reset() -> void:
	state = {}
	state_changed.emit()


func apply_state(payload: Dictionary) -> void:
	state = payload.duplicate(true)
	state_changed.emit()


func apply_result(payload: Dictionary) -> void:
	result_received.emit(payload)


func apply_closed(payload: Dictionary) -> void:
	closed_by_server.emit(Protocol.as_string(payload.get("reason")))


func offers() -> Dictionary:
	return Protocol.as_dict(state.get("offers"))


func revision() -> int:
	return Protocol.as_int(state.get("revision"))
