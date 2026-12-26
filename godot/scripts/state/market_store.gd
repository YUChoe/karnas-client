class_name MarketStore
extends RefCounted

## 게임 안 경매장 상태(서버 `ingame-auction`). `GameState.market` 이다.
##
## 서버 페이로드를 그대로 담는다. 값을 계산하거나 판정하지 않는다(그건 `MarketRules`).
## 경매장이 열려 있지 않아도 메시지가 오면 담지만, 화면은 `welcome.features` 에 `market` 이
## 있을 때만 나온다(`GameStateStore.market_enabled`).
##
## 인증 코드는 이곳에 오지 않는다. 서버가 응답에 싣지 않고 클라이언트도 저장하지 않는다.

signal state_changed()
signal results_changed()
signal listing_changed()
signal mine_changed()
## 시세(`market_price`)를 받았다. 값은 템플릿 id
signal price_changed(template_id: String)
## 쓰기 verb 가 성공했다. `payload.verb` 로 무엇이 일어났는지 안다
signal result_received(payload: Dictionary)
## 서버가 창을 닫으라고 알렸다. 값은 `moved`, `combat`, `dialogue`, `disabled`
signal closed_by_server(reason: String)

## `market_state` 본문. 비어 있으면 아직 열지 않았다
var state: Dictionary = {}
## `market_results` 본문
var results: Dictionary = {}
## `market_listing` 본문
var listing: Dictionary = {}
## `market_mine` 본문
var mine: Dictionary = {}
## 템플릿 id → `market_price` 본문(2차 시세)
var prices: Dictionary = {}
## 템플릿 id → 마지막으로 받은 개당 가격 사다리 상세(`market_listing` 의 `ladder`, `available`)
var ladders: Dictionary = {}


func reset() -> void:
	state = {}
	results = {}
	listing = {}
	mine = {}
	prices = {}
	ladders = {}
	state_changed.emit()
	results_changed.emit()
	listing_changed.emit()
	mine_changed.emit()


func apply_state(payload: Dictionary) -> void:
	state = payload.duplicate(true)
	state_changed.emit()


func apply_results(payload: Dictionary) -> void:
	results = payload.duplicate(true)
	results_changed.emit()


func apply_listing(payload: Dictionary) -> void:
	listing = payload.duplicate(true)
	if payload.has("ladder"):
		ladders[Protocol.as_string(payload.get("template_id"))] = listing
	listing_changed.emit()


func apply_price(payload: Dictionary) -> void:
	prices[Protocol.as_string(payload.get("template_id"))] = payload.duplicate(true)
	price_changed.emit(Protocol.as_string(payload.get("template_id")))


## 즐겨찾기 템플릿 id 목록(켠 순서)
func favorites() -> Array:
	return Protocol.as_array(state.get("favorites"))


func is_favorite(template_id: String) -> bool:
	return favorites().has(template_id)


func apply_mine(payload: Dictionary) -> void:
	mine = payload.duplicate(true)
	mine_changed.emit()


func apply_result(payload: Dictionary) -> void:
	result_received.emit(payload)


func apply_closed(payload: Dictionary) -> void:
	closed_by_server.emit(Protocol.as_string(payload.get("reason"), "disabled"))


## 서버가 알린 설정(`market_state.config`). 수수료와 등록비, 최소 가격, 기간이 여기서 온다
func config() -> Dictionary:
	return Protocol.as_dict(state.get("config"))


func mfa() -> Dictionary:
	return Protocol.as_dict(state.get("mfa"))


## 2차 기능 이름이 `capabilities` 에 있는가. 비어 있으면 그 UI 는 보이지 않는다
func has_capability(name: String) -> bool:
	return Protocol.as_array(state.get("capabilities")).has(name)


## 경매인 엔티티 uuid. 이후 verb 의 `target`
func npc_id() -> String:
	return Protocol.as_string(state.get("npc"))
