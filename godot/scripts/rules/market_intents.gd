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
	else:
		params["price"] = price
	return {
		"verb": MarketRules.VERB_POST,
		"params": params,
		"text_key": CONFIRM_PREFIX + ("post_auction" if mode == MarketRules.MODE_AUCTION else "post_fixed"),
		"text_params": {"name": name, "quantity": maxi(quantity, 1), "price": price, "currency": currency,
			"listing": Protocol.as_int(estimate.get("listing_fee")), "hours": duration_h},
		"confirm": true,
	}


static func cancel(listing: Dictionary, name: String) -> Dictionary:
	return {
		"verb": MarketRules.VERB_CANCEL,
		"params": {"listing_id": Protocol.as_string(listing.get("id"))},
		"text_key": CONFIRM_PREFIX + "cancel_listing",
		"text_params": {"name": name},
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
