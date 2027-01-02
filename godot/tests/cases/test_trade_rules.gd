extends TestCase

## 거래 창의 표시 규칙(`TradeRules`, item 322)


func _bag() -> Dictionary:
	var lots := {}
	for lot: Dictionary in TradeRules.bag_lots(Protocol.as_array(TradeFixtures.inventory()["items"]), Protocol.as_dict(TradeFixtures.state()["offers"])):
		lots[lot["key"]] = lot
	return lots


func _stock(row: String) -> Dictionary:
	for lot: Dictionary in TradeRules.stock_lots(TradeFixtures.state()):
		if lot["key"] == row:
			return lot
	return {}


func test_trade_button_is_first_only_for_a_merchant_the_server_offers() -> void:
	var npc := {"kind": "monster", "disposition": "neutral", "is_alive": true, "merchant": true}
	assert_eq(ActionRules.for_room_entity(npc, {"trade_enabled": true}),
		["trade_open", "talk", "examine", "attack"] as Array[String], "거래, 대화, 살펴보기, 공격")
	assert_false(ActionRules.for_room_entity(npc).has("trade_open"), "기능이 없으면 지금과 같다")
	npc["merchant"] = false
	assert_false(ActionRules.for_room_entity(npc, {"trade_enabled": true}).has("trade_open"))


func test_bag_groups_without_worn_and_coins() -> void:
	var bag := _bag()
	assert_eq(bag.keys(), ["goblin_claw", "health_potion", "club#4", "old_letter"])
	var potions := Protocol.as_dict(bag["health_potion"])
	assert_eq([potions["ids"], potions["count"], potions["price"]], [["p1", "p2", "p3"], 3, 4])
	assert_eq(Protocol.as_dict(bag["goblin_claw"])["count"], 23, "수량 행은 uuid 하나에 23개")
	assert_eq(Protocol.as_dict(bag["old_letter"])["reject"], "no_value")


## 한 칸에 팔 수 있는 것과 없는 것이 섞이면 팔 수 있는 것만 보낸다
func test_mixed_group_sells_only_what_has_the_same_price() -> void:
	var torches: Array = []
	for id: String in ["t1", "t2", "t3", "t4"]:
		torches.append(TradeFixtures.item(id, "Torch", "torch"))
	var lots := TradeRules.bag_lots(torches, {"t1": {"reject": "light_used"}, "t2": {"price": 3}, "t3": {"price": 3}, "t4": {"price": 2}})
	assert_eq([lots[0]["ids"], lots[0]["count"], lots[0]["total"], lots[0]["reject"]], [["t2", "t3"], 2, 4, ""])


func test_unknown_offer_waits_for_the_next_state() -> void:
	var lots := TradeRules.bag_lots([TradeFixtures.item("new", "New", "new")], {})
	assert_false(Protocol.as_bool(lots[0]["known"]))
	lots = TradeRules.bag_lots([TradeFixtures.item("new", "New", "new")], {"new": {"reject": "something_else"}})
	assert_eq(lots[0]["reject"], "no_value", "모르는 까닭은 값이 없는 것으로 다룬다")


func test_what_is_precious() -> void:
	var plain := {"item": {"quality": 3, "ench": null}, "price": 29}
	assert_false(TradeRules.is_precious(plain))
	assert_true(TradeRules.is_precious({"item": {"quality": 3}, "price": 30}), "낱개 30 이상")
	assert_true(TradeRules.is_precious({"item": {"quality": 4}, "price": 1}), "우수 이상")
	assert_true(TradeRules.is_precious({"item": {"quality": 2, "ench": 1}, "price": 1}), "강화한 것")
	assert_false(TradeRules.is_precious({"item": {"quality": 2, "ench": -1}, "price": 1}), "깎인 것은 묻지 않는다")


func test_what_blocks_a_trade() -> void:
	var trade := TradeFixtures.state()
	assert_eq(TradeRules.blocked(_stock("r1"), 1, trade, "x"), {})
	assert_eq(TradeRules.blocked(_stock("r1"), 2, trade, "x"), {"key": "ui.trade.short", "params": {"n": 20}})
	assert_eq(TradeRules.blocked(_stock("r3"), 1, trade, "x")["key"], "ui.trade.too_heavy")
	assert_true(TradeRules.over_limit(_stock("r3"), 1, trade))
	assert_false(TradeRules.over_limit(_stock("r1"), 1, trade))
	var potions := Protocol.as_dict(_bag()["health_potion"])
	assert_eq(TradeRules.blocked(potions, 3, trade, "x"), {})
	assert_eq(TradeRules.blocked(potions, 3, TradeFixtures.state(4, {"npc_silver": 11}), "x")["key"], "ui.trade.npc_short")
	assert_eq(TradeRules.blocked(potions, 3, TradeFixtures.state(4, {"npc_silver": null}), "x"), {}, "제한 없음")
	assert_eq(TradeRules.blocked(Protocol.as_dict(_bag()["old_letter"]), 1, trade, "x")["key"], "ui.trade.reject.no_value")


func test_request_params() -> void:
	assert_eq(TradeRules.params_of(_stock("r2"), 2, 4), {"quantity": 2, "unit_price": 15, "revision": 4, "row": "r2"})
	assert_eq(TradeRules.params_of(Protocol.as_dict(_bag()["goblin_claw"]), 10, 5),
		{"quantity": 10, "unit_price": 1, "revision": 5, "ids": ["c1"]})


func test_every_text_is_translated() -> void:
	var translator := TranslatorService.new()
	translator.load_translations()
	var keys: Array[String] = ["ui.verb.trade_open"]
	for code: String in ["trade_stale", "cost_changed", "item_moved", "insufficient_funds", "npc_insufficient_funds",
			"inventory_full", "not_sellable"]:
		keys.append("trade.reject." + code)
	for reason: String in TradeRules.REJECTS:
		keys.append("ui.trade.reject." + reason)
	for reason: String in TradeScreen.CLOSED_NOTICES:
		keys.append("ui.trade.closed." + reason)
	for side: String in [TradeRules.STOCK, TradeRules.BAG, TradeRules.WORN]:
		keys.append("ui.trade.band." + side)
	for key: String in keys:
		assert_true(translator.has_key(key), key)
	translator.free()
