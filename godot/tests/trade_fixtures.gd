class_name TradeFixtures
extends RefCounted

## 거래 창 가짜 서버 메시지. 서버 계약(server-to-client.md "거래 창")의 모양이다. 시험만 쓴다.

const NPC := "5d2a0000-0000-0000-0000-000000000001"
const NAME := {"en": "Thorin", "ko": "토린"}


static func item(id: String, name_en: String, template: String, extra: Dictionary = {}) -> Dictionary:
	var row := {"id": id, "template_id": template, "name": {"en": name_en, "ko": name_en}, "class": "misc", "category": "misc",
		"equipment_slot": null, "weight": 0.1, "quality": 3, "ench": null, "dice": null, "defense": null,
		"stat_bonuses": {}, "required_str": 0, "effects": [], "is_equipped": false, "stack_count": 1, "group_key": template}
	row.merge(extra, true)
	return row


static func weapon(id: String, name_en: String, template: String, dice: String, extra: Dictionary = {}) -> Dictionary:
	return item(id, name_en, template, {"class": "weapon", "category": "weapon", "equipment_slot": "right_hand",
		"dice": dice, "weight": 2.0}.merged(extra, true))


static func inventory() -> Dictionary:
	return {"type": "inventory", "silver": 140, "total_weight": 10.0, "max_weight": 25.0, "equipped": {"right_hand": "w1"},
		"items": [
			weapon("w1", "Guard's Sword", "guard_sword", "1d6", {"is_equipped": true}),
			item("c1", "Goblin Claw", "goblin_claw", {"stack_count": 23, "weight": 0.05}),
			item("p1", "Health Potion", "health_potion", {"category": "consumable", "class": "potion"}),
			item("p2", "Health Potion", "health_potion", {"category": "consumable", "class": "potion"}),
			item("p3", "Health Potion", "health_potion", {"category": "consumable", "class": "potion"}),
			weapon("h1", "Fine Club", "club", "1d6", {"quality": 4, "group_key": "club#4"}),
			item("q1", "Old Letter", "old_letter"),
			item("s1", "Silver Coin", "silver_coin", {"category": "currency", "class": "currency", "stack_count": 140}),
		]}


static func stock() -> Array:
	return [
		_row("r1", weapon("", "Guard's Halberd", "guard_halberd", "1d10", {"required_str": 6, "weight": 3.0}), 2, 80),
		_row("r2", weapon("", "Club", "club", "1d4"), 3, 15),
		_row("r3", item("", "Great Anvil", "great_anvil", {"weight": 30.0}), 1, 10),
	]


static func _row(row: String, base: Dictionary, count: int, price: int) -> Dictionary:
	base.erase("id")
	base.erase("group_key")
	base.erase("is_equipped")
	base.erase("stack_count")
	return base.merged({"row": row, "count": count, "price": price})


static func state(revision: int = 4, extra: Dictionary = {}) -> Dictionary:
	return {"type": "trade_state", "npc": NPC, "revision": revision, "mode": "both", "npc_silver": 100, "silver": 140,
		"carry": {"current": 10.0, "max": 25.0, "refuse_over": 37.5}, "stock": stock(),
		"offers": {"w1": {"reject": "equipped", "price": 9}, "c1": {"price": 1}, "p1": {"price": 4}, "p2": {"price": 4},
			"p3": {"price": 4}, "h1": {"price": 12}, "q1": {"reject": "no_value"}, "s1": {"reject": "no_value"}}}.merged(extra, true)


static func result(kind: String, name_en: String, quantity: int, total: int, revision: int = 5) -> Dictionary:
	return {"type": "trade_result", "revision": revision, "kind": kind, "name": {"en": name_en, "ko": name_en},
		"quantity": quantity, "unit_price": total / maxi(1, quantity), "total": total}


static func rejected(verb: String, code: String, params: Dictionary = {}) -> Dictionary:
	return {"type": "action_rejected", "verb": verb, "reason_code": code,
		"message": {"key": "trade.reject." + code.to_lower(), "params": params}}
