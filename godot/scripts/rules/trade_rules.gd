class_name TradeRules
extends RefCounted

## 상인과의 거래 창(item 322)의 표시 규칙. 값과 재고, 거래가 되는지는 서버가 정한다. 여기의 계산은 단추를 끄고 까닭을
## 적는 데만 쓴다.
##
## 창의 두 쪽은 같은 모양의 묶음(lot)으로 다룬다.
##   side: STOCK(상인의 물건) | BAG(내 가방) | WORN(장착한 것)
##   key: 그 쪽에서 묶음을 가리키는 이름. 거래한 뒤에도 같은 묶음이면 같다
##   item: 그리는 아이템, count: 사고팔 수 있는 낱개 수, total: 보이는 낱개 수, price: 낱개 값
##   ids: 팔 때 보낼 소지품 uuid, reject: 팔 수 없는 까닭(없으면 빈 문자열), known: 서버가 값을 알려 주었는가

const VERB_OPEN := "trade_open"
const VERB_BUY := "trade_buy"
const VERB_SELL := "trade_sell"
const VERB_CLOSE := "trade_close"
## 거절 안내를 거래 창이 직접 하는 verb
const SCREEN_VERBS: Array[String] = [VERB_BUY, VERB_SELL, VERB_CLOSE]

const STOCK := "stock"
const BAG := "bag"
const WORN := "worn"

const BUY_ONLY := "buy_only"
const REJECTS: Array[String] = ["no_value", "bound", "light_used", "equipped"]
const CURRENCY := "currency"

## 팔기 전에 한 번 더 묻는 값비싼 물건의 기준(owner 2027-01-02): 퀄리티가 우수(4) 이상, 강화한 것, 낱개의 파는 값이 은화 30 이상
const PRECIOUS_QUALITY := 4
const PRECIOUS_PRICE := 30


## 상인 엔티티에 [거래] 를 낼까. 서버가 기능을 알렸고 지금 거래할 수 있는 상인(`merchant`)일 때만이다.
static func offers_trade(entity: Dictionary, trade_enabled: bool) -> bool:
	return trade_enabled and Protocol.as_bool(entity.get("merchant"))


static func is_precious(lot: Dictionary) -> bool:
	var item := Protocol.as_dict(lot.get("item"))
	return ItemQuality.of(item) >= PRECIOUS_QUALITY or Protocol.as_int(item.get("ench")) > 0 \
		or Protocol.as_int(lot.get("price")) >= PRECIOUS_PRICE


static func stock_lots(trade: Dictionary) -> Array[Dictionary]:
	var lots: Array[Dictionary] = []
	for value: Variant in Protocol.as_array(trade.get("stock")):
		var item := Protocol.as_dict(value).duplicate()
		var row := Protocol.as_string(item.get("row"))
		# 정보 창이 내 소지품과 헷갈리지 않게 줄 이름을 id 로 준다
		item["id"] = row
		var count := maxi(1, Protocol.as_int(item.get("count"), 1))
		lots.append({"side": STOCK, "key": row, "item": item, "count": count, "total": count,
			"price": Protocol.as_int(item.get("price")), "ids": [], "reject": "", "known": true})
	return lots


## 장착하지 않은 소지품. 화폐는 머리의 은화로 보이므로 뺀다.
static func bag_lots(items: Array, offers: Dictionary) -> Array[Dictionary]:
	var members := {}
	var carried: Array = []
	for value: Variant in items:
		var item := Protocol.as_dict(value)
		if Protocol.as_bool(item.get("is_equipped")) or item.get("category") == CURRENCY:
			continue
		carried.append(item)
		var key := key_of(item)
		if not members.has(key):
			members[key] = []
		Protocol.as_array(members[key]).append(item)
	var lots: Array[Dictionary] = []
	for group: Dictionary in Items.group(carried):
		var key := key_of(Protocol.as_dict(group.get("item")))
		lots.append(_bag_lot(key, Protocol.as_array(members[key]), offers, Protocol.as_int(group.get("count"), 1)))
	return lots


## 한 칸의 묶음. 팔 수 있는 것이 하나라도 있으면 값이 같은 것끼리 모아 그것만 판다.
static func _bag_lot(key: String, group: Array, offers: Dictionary, total: int) -> Dictionary:
	var lot := {"side": BAG, "key": key, "item": group[0], "count": total, "total": total, "price": 0, "ids": [],
		"reject": "", "known": false}
	var ids: Array = []
	var count := 0
	for value: Variant in group:
		var item := Protocol.as_dict(value)
		var id := Protocol.as_string(item.get("id"))
		var offer := Protocol.as_dict(offers.get(id))
		if offer.has("reject") and not lot["known"]:
			lot["reject"] = reject_of(offer)
		if offer.has("reject") or not offer.has("price"):
			continue
		var price := Protocol.as_int(offer.get("price"))
		if ids.is_empty():
			lot["item"] = item
			lot["price"] = price
		if price == lot["price"]:
			ids.append(id)
			count += Items.stack_count(item)
			lot["known"] = true
	if not ids.is_empty():
		lot["ids"] = ids
		lot["count"] = count
		lot["reject"] = ""
	elif lot["reject"] != "":
		lot["known"] = true
	return lot


static func worn_lot(item: Dictionary, offers: Dictionary) -> Dictionary:
	var id := Protocol.as_string(item.get("id"))
	var offer := Protocol.as_dict(offers.get(id))
	return {"side": WORN, "key": id, "item": item, "count": 1, "total": 1, "price": Protocol.as_int(offer.get("price")),
		"ids": [id], "reject": reject_of(offer) if offer.has("reject") else "equipped", "known": true}


static func key_of(item: Dictionary) -> String:
	var key := Items.group_key_of(item)
	return Protocol.as_string(item.get("id")) if key.is_empty() else key


## 모르는 까닭은 값이 없는 것으로 다룬다.
static func reject_of(offer: Dictionary) -> String:
	var reason := Protocol.as_string(offer.get("reject"))
	return reason if REJECTS.has(reason) else REJECTS[0]


## 이 묶음을 `amount` 개 거래할 수 없는 까닭 `{key, params}`. 할 수 있으면 빈 dict 다.
static func blocked(lot: Dictionary, amount: int, trade: Dictionary, merchant: Variant) -> Dictionary:
	var reject := Protocol.as_string(lot.get("reject"))
	if not reject.is_empty():
		return {"key": "ui.trade.reject." + reject, "params": {}}
	var total := Protocol.as_int(lot.get("price")) * amount
	if lot.get("side") != STOCK:
		if trade.get("npc_silver") != null and total > Protocol.as_int(trade.get("npc_silver")):
			return {"key": "ui.trade.npc_short", "params": {"name": merchant, "silver": Protocol.as_int(trade.get("npc_silver"))}}
		return {}
	var silver := Protocol.as_int(trade.get("silver"))
	if total > silver:
		return {"key": "ui.trade.short", "params": {"n": total - silver}}
	if weight_after(lot, amount, trade) > _carry(trade, "refuse_over") + 0.001:
		return {"key": "ui.trade.too_heavy", "params": {}}
	return {}


## 사고 난 뒤의 무게
static func weight_after(lot: Dictionary, amount: int, trade: Dictionary) -> float:
	return _carry(trade, "current") + Protocol.as_float(Protocol.as_dict(lot.get("item")).get("weight")) * amount


## 살 수는 있지만 짐 한도를 넘게 되는가
static func over_limit(lot: Dictionary, amount: int, trade: Dictionary) -> bool:
	return lot.get("side") == STOCK and weight_after(lot, amount, trade) > _carry(trade, "max") + 0.001


static func params_of(lot: Dictionary, amount: int, revision: int) -> Dictionary:
	var params := {"quantity": amount, "unit_price": Protocol.as_int(lot.get("price")), "revision": revision}
	if lot.get("side") == STOCK:
		params["row"] = lot.get("key")
	else:
		params["ids"] = lot.get("ids")
	return params


## 목록의 둘째 줄: 보통이 아닌 퀄리티, 피해나 방어, 쓰면 생기는 일
static func summary(item: Dictionary, translator: TranslatorService) -> String:
	var parts: PackedStringArray = []
	if ItemQuality.is_gear(item) and ItemQuality.of(item) != ItemQuality.STANDARD:
		parts.append(translator.t(ItemQuality.grade_key(ItemQuality.of(item))))
	var dice := Protocol.as_string(item.get("dice"))
	if not dice.is_empty():
		var span := ItemCompare.dice_range(dice)
		parts.append("%s %d–%d" % [translator.t("ui.item_card.damage"), span.x, span.y])
	if item.get("defense") != null:
		parts.append("%s %d" % [translator.t("ui.item_card.defence"), Protocol.as_int(item.get("defense"))])
	parts.append_array(ItemCard.effect_texts(item, translator))
	return " · ".join(parts)


static func _carry(trade: Dictionary, field: String) -> float:
	return Protocol.as_float(Protocol.as_dict(trade.get("carry")).get(field))
