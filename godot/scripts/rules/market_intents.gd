class_name MarketIntents
extends RefCounted

## 경매장 쓰기 한 건을 `MarketFlow` 가 다루는 "하려는 일"(intent)로 만든다.
##
## `text_key` 와 `text_params` 는 확인 창 문구이고, `params` 는 서버로 가는 값이다. 사기에는
## 사용자에게 보인 가격을 `expected_price` 로 보낸다. 가격이 바뀌었으면 서버가 `PRICE_CHANGED` 로 거절한다.

const CONFIRM_PREFIX := "ui.market.confirm."


static func buy(listing: Dictionary, name: String, currency: String) -> Dictionary:
	var price := Protocol.as_int(listing.get("price"))
	return {
		"verb": MarketRules.VERB_BUY,
		"params": {"listing_id": Protocol.as_string(listing.get("id")), "expected_price": price},
		"text_key": CONFIRM_PREFIX + "buy",
		"text_params": {"name": name, "quantity": maxi(Protocol.as_int(listing.get("quantity"), 1), 1),
			"price": price, "currency": currency},
		"confirm": true,
	}


static func bid(listing: Dictionary, amount: int, name: String, currency: String) -> Dictionary:
	return {
		"verb": MarketRules.VERB_BID,
		"params": {"listing_id": Protocol.as_string(listing.get("id")), "amount": amount},
		"text_key": CONFIRM_PREFIX + "bid",
		"text_params": {"name": name, "price": amount, "currency": currency},
		"confirm": true,
	}


## 등록. `quantity` 는 쌓이는 물건의 일부만 올릴 때만 싣는다(0 이하면 그 행 전체)
static func post(object_id: String, name: String, mode: String, price: int, quantity: int,
		duration_h: int, estimate: Dictionary, currency: String) -> Dictionary:
	var params: Dictionary = {"object_id": object_id, "mode": mode}
	if quantity > 0:
		params["quantity"] = quantity
	if mode == MarketRules.MODE_AUCTION:
		params["start_price"] = price
		params["duration_h"] = duration_h
	elif mode == MarketRules.MODE_UNIT:
		params["unit_price"] = price
	else:
		params["price"] = price
	var text_key := "post_fixed"
	if mode == MarketRules.MODE_AUCTION:
		text_key = "post_auction"
	elif mode == MarketRules.MODE_UNIT:
		text_key = "post_unit"
	return {
		"verb": MarketRules.VERB_POST,
		"params": params,
		"text_key": CONFIRM_PREFIX + text_key,
		"text_params": {"name": name, "quantity": maxi(quantity, 1), "price": price, "currency": currency,
			"listing": Protocol.as_int(estimate.get("listing_fee")), "hours": duration_h},
		"confirm": true,
	}


## 개당 가격으로 사기. `total` 은 사다리로 계산해 사용자에게 보인 합계이고 `expected_total` 로 보낸다.
## 서버 계산이 다르면 `PRICE_CHANGED`(`params.total`)다
static func buy_units(template_id: String, name: String, quantity: int, total: int, currency: String) -> Dictionary:
	return {
		"verb": MarketRules.VERB_BUY_UNITS,
		"params": {"template_id": template_id, "quantity": quantity, "expected_total": total},
		"text_key": CONFIRM_PREFIX + "buy_units",
		"text_params": {"name": name, "quantity": quantity, "price": total, "currency": currency},
		"confirm": true,
	}


## 등록 취소. 개당 가격 등록이면 남은 수가 수령함으로 돌아온다고 적는다(일부 팔렸어도 취소할 수 있다)
static func cancel(listing: Dictionary, name: String) -> Dictionary:
	var is_unit := Protocol.as_string(listing.get("mode")) == MarketRules.MODE_UNIT
	return {
		"verb": MarketRules.VERB_CANCEL,
		"params": {"listing_id": Protocol.as_string(listing.get("id"))},
		"text_key": CONFIRM_PREFIX + ("cancel_units" if is_unit else "cancel_listing"),
		"text_params": {"name": name, "remaining": Protocol.as_int(listing.get("remaining"))},
		"confirm": true,
	}


static func claim(claim_entry: Dictionary) -> Dictionary:
	return {
		"verb": MarketRules.VERB_CLAIM,
		"params": {"object_id": Protocol.as_string(claim_entry.get("object_id"))},
		"text_key": "",
		"text_params": {},
		"confirm": false,
	}


## 수령함 묶음의 행마다 하나씩. 서버가 행마다만 받게 하므로 흐름이 차례로 보낸다.
## `claim_quantity` 는 그 행의 수량으로, 받은 수와 남은 수를 안내하는 데 쓴다
static func claims(group: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for raw: Variant in Protocol.as_array(group.get("rows")):
		var row := Protocol.as_dict(raw)
		var intent := claim(row)
		intent["claim_quantity"] = Protocol.as_int(row.get("quantity"), 1)
		out.append(intent)
	return out
