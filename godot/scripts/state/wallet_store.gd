class_name WalletStore
extends RefCounted

## 치장 지갑 상태(서버 wallet spec R8.1). `GameState.wallet` 이다.
##
## 서버 페이로드를 그대로 담는다. 교체 비용 계산(`swap_cost`)만 확인 화면을 위해 서버와
## 같은 규칙으로 미리 계산한다. 서버가 다르게 계산하면 `COST_CHANGED` 로 알려 준다.

signal balance_changed()
signal skins_changed()
signal catalog_changed()

## 슬롯 순서(카탈로그 슬롯). 화면이 이 순서로 묶는다
const SLOTS: Array[String] = ["name_color", "title", "arrive", "tint"]
## 마지막 유료 교체 뒤 재교체 면제(초). 서버 설정 기본값과 같다. 다르면 서버가 COST_CHANGED 로 고쳐 준다
const SWAP_WAIVER_SECONDS := 300

## `wallet_state` 본문: available, pending, reserved, negative, pending_release_at, refundable
var balance: Dictionary = {}
## `skin_state.owned` 배열과 `skin_state.equipped` 사전
var owned: Array = []
var equipped: Dictionary = {}
## `store_catalog` 본문. skins 는 id → 항목으로 다시 묶어 `skins_by_id` 에 둔다
var catalog: Dictionary = {}
var skins_by_id: Dictionary = {}
## 슬롯별 마지막 유료 교체 시각(Time.get_unix_time_from_system). 이 세션에서 본 것만
var _paid_swaps: Dictionary = {}


func reset() -> void:
	balance = {}
	owned = []
	equipped = {}
	_paid_swaps.clear()
	balance_changed.emit()
	skins_changed.emit()


func apply_wallet_state(payload: Dictionary) -> void:
	balance = payload.duplicate()
	balance.erase("type")
	balance.erase("seq")
	balance_changed.emit()


func apply_skin_state(payload: Dictionary) -> void:
	owned = Protocol.as_array(payload.get("owned"))
	equipped = Protocol.as_dict(payload.get("equipped"))
	skins_changed.emit()


func apply_catalog(payload: Dictionary) -> void:
	catalog = payload.duplicate()
	skins_by_id.clear()
	for skin: Variant in Protocol.as_array(payload.get("skins")):
		var entry := Protocol.as_dict(skin)
		skins_by_id[Protocol.as_string(entry.get("id"))] = entry
	Appearance.catalog = skins_by_id
	catalog_changed.emit()


func available() -> int:
	return Protocol.as_int(balance.get("available"), 0)


## 유료 재화 단위의 실제 통화 환산(소수 단위, 내림). EUR 이면 센트
func minor_value(units: int) -> int:
	return floori(units * Protocol.as_int(catalog.get("micro_per_unit"), 0) / 1000.0)


## "€3.00" 모양. 통화 기호를 모르면 "3.00 EUR"
func money_text(units: int) -> String:
	var amount := "%.2f" % (minor_value(units) / 100.0)
	var currency := Protocol.as_string(catalog.get("currency"))
	if currency == "EUR":
		return "€" + amount
	return "%s %s" % [amount, currency]


func owned_entry(skin_id: String) -> Dictionary:
	for item: Variant in owned:
		var entry := Protocol.as_dict(item)
		if Protocol.as_string(entry.get("id")) == skin_id:
			return entry
	return {}


func is_owned(skin_id: String) -> bool:
	return not owned_entry(skin_id).is_empty()


func equipped_id(slot: String) -> String:
	return Protocol.as_string(equipped.get(slot))


## 장착 비용(서버 wallet R5.4 와 같은 규칙). 해제·빈 슬롯·같은 스킨·처음 장착은 0,
## 마지막 유료 교체 뒤 5분 안은 0, 그 밖은 대상 스킨의 swap_cost
func swap_cost(slot: String, skin_id: String, now: float = -1.0) -> int:
	var current := equipped_id(slot)
	if skin_id.is_empty() or current.is_empty() or current == skin_id:
		return 0
	if not Protocol.as_bool(owned_entry(skin_id).get("equipped_before")):
		return 0
	var at := now if now >= 0.0 else Time.get_unix_time_from_system()
	if at - Protocol.as_float(_paid_swaps.get(slot), -1e12) < SWAP_WAIVER_SECONDS:
		return 0
	return Protocol.as_int(Protocol.as_dict(skins_by_id.get(skin_id)).get("swap_cost"), 0)


## 유료 교체가 받아들여졌다. 면제 계산에 쓴다
func note_paid_swap(slot: String) -> void:
	_paid_swaps[slot] = Time.get_unix_time_from_system()
