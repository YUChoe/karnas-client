class_name MarketFixtures
extends RefCounted

## 경매장 가짜 서버 메시지. 계약(server-to-client.md "경매장 메시지")의 예시 JSON 을 늘려 만들었다.
## 단위 시험과 화면 캡처(`tools/market_capture`)가 함께 쓴다. 서버 구현이 아니라 계약 모양이다.

const NPC := "3f1c0000-0000-0000-0000-000000000001"
const SWORD := "9c1e0000-0000-0000-0000-000000000001"
const CLOAK := "9c1e0000-0000-0000-0000-000000000002"
const CAP := "9c1e0000-0000-0000-0000-000000000003"
const ACCOUNT_URL := "https://karnas.noizze.net/account/#wallet"


static func state(unlocked: bool = false, enrolled: bool = true, test_units: bool = true,
		eligible: Variant = null, capabilities: Array = [], favorites: Array = [],
		mfa_required: Variant = null) -> Dictionary:
	var payload := {
		"type": "market_state", "seq": 68, "npc": NPC,
		"mfa": {"enrolled": enrolled, "unlocked": unlocked, "account_url": ACCOUNT_URL},
		"eligible": eligible,
		"config": {
			"fees": {"listing": 5, "sale_bp": 1000, "sale_min": 1},
			"min_price": 2, "fixed_hours": 72, "durations_h": [24, 48, 72],
			"min_increment_bp": 500, "snipe_window_min": 5, "max_extension_min": 60,
			"test_units": test_units,
		},
		"wallet": {"available": 280, "pending": 90, "reserved": 0},
		"claims": 2, "notices": 1, "dirty": false, "capabilities": capabilities, "favorites": favorites,
	}
	if mfa_required != null:
		var mfa := Protocol.as_dict(payload.get("mfa"))
		mfa["required"] = mfa_required
	return payload


static func listing(id: String, name_en: String, name_ko: String, template: String, mode: String,
		quality: int, quantity: int, price: int, ends_at: String = "2026-12-28T09:00:00Z") -> Dictionary:
	var row := {
		"id": id, "mode": mode, "kind": "item", "name": {"en": name_en, "ko": name_ko},
		"category": "weapon", "template_id": template, "quantity": quantity, "quality": quality,
		"price": null, "start_price": null, "current_bid": null, "bid_count": 0, "min_bid": null,
		"leading": false, "mine": false, "status": "open", "closing": false,
		"ends_at": ends_at, "created_at": "2026-12-26T09:00:00Z",
	}
	if mode == "fixed":
		row["price"] = price
	else:
		row["start_price"] = price
		row["min_bid"] = price
	return row


## 개당 가격 등록 행(서버 `mode: "unit"`: `unit_price`, `remaining`, 처음 수량 `quantity`)
static func unit_listing(id: String, unit_price: int, remaining: int, quantity: int, mine: bool = false) -> Dictionary:
	var row := listing(id, "Goblin Claw", "고블린 발톱", "goblin_claw", "unit", 3, quantity, 0)
	row["price"] = null
	row["start_price"] = null
	row["min_bid"] = null
	row["unit_price"] = unit_price
	row["remaining"] = remaining
	row["mine"] = mine
	row["category"] = "material"
	return row


static func unit_results() -> Dictionary:
	return {
		"type": "market_results", "seq": 72, "page": 1, "page_size": 20, "total": 3,
		"listings": [
			unit_listing("aa000000-0000-0000-0000-000000000001", 3, 4, 4),
			listing(SWORD, "Guard's Sword", "경비병의 검", "guard_sword", "fixed", 4, 1, 48),
			unit_listing("aa000000-0000-0000-0000-000000000002", 2, 6, 6),
		],
	}


static func ladder_detail() -> Dictionary:
	return {"type": "market_listing", "seq": 76, "template_id": "goblin_claw",
		"name": {"en": "Goblin Claw", "ko": "고블린 발톱"},
		"ladder": [{"unit_price": 2, "quantity": 6}, {"unit_price": 3, "quantity": 4}], "available": 10,
		"description": {"en": "A curved claw.", "ko": "휜 발톱입니다."}, "required_str": 0, "can_wear": true}


static func price(trades: int = 12, median: Variant = 3, last: Variant = 3) -> Dictionary:
	return {"type": "market_price", "seq": 80, "template_id": "goblin_claw", "window_days": 7,
		"median_unit": median if trades > 0 else null, "last_unit": last if trades > 0 else null, "trades": trades,
		"npc_buy": 1, "npc_sell": null, "by_quality": []}


static func results(empty: bool = false) -> Dictionary:
	if empty:
		return {"type": "market_results", "seq": 72, "page": 1, "page_size": 20, "total": 0, "listings": []}
	var bid := listing(CLOAK, "Leather Cloak", "가죽 망토", "leather_cloak", "auction", 3, 1, 11)
	bid["current_bid"] = 11
	bid["bid_count"] = 2
	bid["min_bid"] = 12
	return {
		"type": "market_results", "seq": 72, "page": 1, "page_size": 20, "total": 3,
		"listings": [
			listing(SWORD, "Guard's Sword", "경비병의 검", "guard_sword", "fixed", 4, 1, 48),
			bid,
			listing(CAP, "Iron Cap", "철 모자", "iron_cap", "fixed", 2, 1, 17, "2026-12-26T21:00:00Z"),
		],
	}


static func detail() -> Dictionary:
	return {
		"type": "market_listing", "seq": 73,
		"listing": listing(SWORD, "Guard's Sword", "경비병의 검", "guard_sword", "fixed", 4, 1, 48),
		"item": {"id": "x", "kind": "object", "name": {"en": "Guard's Sword", "ko": "경비병의 검"},
			"quality": 4, "dice": "1d6+1", "weight": 1.5, "stack_count": 1, "template_id": "guard_sword"},
		"description": {"en": "A standard-issue sword carried by town guards.",
			"ko": "마을 경비병이 지급받는 표준 검입니다."},
		"required_str": 2, "can_wear": true,
	}


static func inventory() -> Dictionary:
	return {"type": "inventory", "items": [
		{"id": "b8593baf-0001", "template_id": "guard_sword", "sprite": "object/guard_sword",
			"name": {"en": "Guard's Sword", "ko": "경비병의 검"}, "quality": 4, "stack_count": 1},
		{"id": "b8593baf-0002", "template_id": "wild_berries", "sprite": "object/wild_berries",
			"name": {"en": "Wild Berries", "ko": "산딸기"}, "quality": 3, "stack_count": 12},
		{"id": "b8593baf-0003", "template_id": "soldiers_ring", "sprite": "object/soldiers_ring",
			"name": {"en": "Soldier's Ring", "ko": "병사의 반지"}, "quality": 3, "stack_count": 1},
	], "total_weight": 4.0, "max_weight": 40.0}


static func mine() -> Dictionary:
	var open_row := listing("9c1e0000-0000-0000-0000-000000000009", "Guard's Sword", "경비병의 검",
		"guard_sword", "fixed", 4, 1, 48)
	open_row["mine"] = true
	var bid_row := listing("9c1e0000-0000-0000-0000-00000000000a", "Wild Berries", "산딸기",
		"wild_berries", "auction", 3, 12, 6)
	bid_row["mine"] = true
	bid_row["bid_count"] = 1
	bid_row["current_bid"] = 7
	return {
		"type": "market_mine", "seq": 74,
		"listings": [open_row, bid_row],
		"bids": [{"listing_id": CLOAK, "name": {"en": "Leather Cloak", "ko": "가죽 망토"}, "amount": 31,
			"state": "leading", "ends_at": "2026-12-27T03:00:00Z", "template_id": "leather_cloak"}],
		"claims": [{"object_id": "c1", "name": {"en": "Iron Cap", "ko": "철 모자"}, "quantity": 1,
			"weight": 1.0, "template_id": "iron_cap"}],
		"sellable": [{"object_id": "b8593baf-0001", "reject": null},
			{"object_id": "b8593baf-0002", "reject": null},
			{"object_id": "b8593baf-0003", "reject": "EQUIPPED"}],
	}


## 거절 `action_rejected`. `message` 는 서버가 `market.reject.<코드 소문자>` 와 params 를 싣는다
static func rejection(verb: String, seq: int, code: String, params: Dictionary = {}) -> Dictionary:
	return {"type": "action_rejected", "seq": seq, "verb": verb, "reason_code": code,
		"message": {"key": "market.reject." + code.to_lower(), "params": params}}
