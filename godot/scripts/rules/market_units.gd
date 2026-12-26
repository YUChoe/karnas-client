class_name MarketUnits
extends RefCounted

## 개당 가격(2차 `units`)의 순수 계산. 서버 `market_buy_units` 는 같은 템플릿의 열린 등록을 개당 가격이 싼
## 순서로 채운다. 클라이언트는 사다리(`ladder`)로 같은 합계를 미리 계산해 확인받고 `expected_total` 로 보낸다.
## 계산이 다르면 서버가 `PRICE_CHANGED`(`params.total`)로 거절하고 아무것도 사지 않는다.


## 검색 결과를 화면 줄로 바꾼다. 남의 개당 가격 등록은 템플릿마다 한 줄로 묶는다(`MODE_UNIT_GROUP`).
## 묶음은 이 쪽(20건)에 있는 등록만 센다. 쪽을 넘어 흩어진 같은 종류는 상세의 사다리(`available`)가 정확하다.
## 내 등록과 다른 방식은 그대로 둔다. 순서는 처음 나온 자리를 지킨다.
static func group_rows(listings: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var at: Dictionary = {}
	for raw: Variant in listings:
		var row := Protocol.as_dict(raw)
		if Protocol.as_string(row.get("mode")) != MarketRules.MODE_UNIT or Protocol.as_bool(row.get("mine")):
			out.append(row)
			continue
		var template := Protocol.as_string(row.get("template_id"))
		if not at.has(template):
			at[template] = out.size()
			out.append({
				"id": MarketRules.UNIT_PREFIX + template, "mode": MarketRules.MODE_UNIT_GROUP,
				"template_id": template, "name": row.get("name"), "category": row.get("category"),
				"quality": null, "unit_price": Protocol.as_int(row.get("unit_price")),
				"remaining": Protocol.as_int(row.get("remaining")), "rows": 1,
				"ends_at": Protocol.as_string(row.get("ends_at")), "mine": false, "status": "open",
			})
			continue
		var group := out[int(at[template])]
		group["unit_price"] = mini(Protocol.as_int(group.get("unit_price")), Protocol.as_int(row.get("unit_price")))
		group["remaining"] = Protocol.as_int(group.get("remaining")) + Protocol.as_int(row.get("remaining"))
		group["rows"] = Protocol.as_int(group.get("rows")) + 1
		var ends := Protocol.as_string(row.get("ends_at"))
		if MarketRules.parse_time(ends) < MarketRules.parse_time(Protocol.as_string(group.get("ends_at"))):
			group["ends_at"] = ends
	return out


## 사다리에서 `quantity` 개를 싼 것부터 채운 결과. `lines`: [{unit_price, quantity, cost}], `total`: 합계,
## `short`: 모자란 수(0 이면 다 채움)
static func fill(ladder: Array, quantity: int) -> Dictionary:
	var lines: Array[Dictionary] = []
	var left := maxi(quantity, 0)
	var total := 0
	for raw: Variant in ladder:
		if left <= 0:
			break
		var step := Protocol.as_dict(raw)
		var take := mini(left, Protocol.as_int(step.get("quantity")))
		if take <= 0:
			continue
		var unit := Protocol.as_int(step.get("unit_price"))
		lines.append({"unit_price": unit, "quantity": take, "cost": unit * take})
		total += unit * take
		left -= take
	return {"lines": lines, "total": total, "short": left}


## 사다리 한 칸까지의 누적 수량(상세 표의 셋째 열)
static func cumulative(ladder: Array) -> Array[int]:
	var out: Array[int] = []
	var sum := 0
	for raw: Variant in ladder:
		sum += Protocol.as_int(Protocol.as_dict(raw).get("quantity"))
		out.append(sum)
	return out


## 소지품 한 행을 개당 가격으로 올릴 때 모을 수 있는 최대 수. 서버가 `market_mine.sellable[].unit_max` 를
## 보내면 그 값(null 이면 올릴 수 없어 0)을 쓴다. 필드가 없는 서버는 그 행에 여럿(`stack_count` > 1)일 때만
## 그 수까지다. 틀리면 서버가 `WRONG_MODE`(`params.reason`)나 `INSUFFICIENT_QUANTITY` 로 거절한다
static func unit_max(mine: Dictionary, item: Dictionary) -> int:
	var entry := MarketRules.sellable_entry(mine, Protocol.as_string(item.get("id")))
	if entry.has("unit_max"):
		return maxi(Protocol.as_int(entry.get("unit_max")), 0)
	var count := Items.stack_count(item)
	return count if count > 1 else 0


## 수령함 행을 같은 물건끼리 묶는다(템플릿, 품질, 이름이 같은 것). 개당 가격 구매나 취소 하나로 행이 여럿 들어온다.
## 템플릿을 모르는 행(옛 서버)은 묶지 않는다. 묶음은 `{name, template_id, quality, quantity, rows}` 이고
## `rows` 는 `{object_id, quantity}` 의 목록이다
static func group_claims(claims: Array) -> Array[Dictionary]:
	var groups: Array[Dictionary] = []
	var index: Dictionary = {}
	for raw: Variant in claims:
		var claim := Protocol.as_dict(raw)
		var id := Protocol.as_string(claim.get("object_id"))
		var template := Protocol.as_string(claim.get("template_id"))
		var key := id if template.is_empty() else "%s|%s|%s" % [template, str(claim.get("quality")),
			JSON.stringify(claim.get("name"))]
		if not index.has(key):
			index[key] = groups.size()
			groups.append({"name": claim.get("name"), "template_id": claim.get("template_id"),
				"quality": claim.get("quality"), "quantity": 0, "rows": []})
		var group := groups[int(index[key])]
		var row_quantity := Protocol.as_int(claim.get("quantity"), 1)
		group["quantity"] = Protocol.as_int(group.get("quantity")) + row_quantity
		Protocol.as_array(group.get("rows")).append({"object_id": id, "quantity": row_quantity})
	return groups


## 시세 줄에 쓸 값. 서버 `market_price` 에서 그 퀄리티의 것(`by_quality`)이 있으면 그것을, 없으면 전체 값을 쓴다.
## `{median, last, trades}`. 거래가 없으면 `trades` 0 이고 값은 -1
static func price_stats(price: Dictionary, quality: int = -1) -> Dictionary:
	var source := price
	if quality >= ItemQuality.MIN and quality <= ItemQuality.MAX:
		for raw: Variant in Protocol.as_array(price.get("by_quality")):
			var entry := Protocol.as_dict(raw)
			if Protocol.as_int(entry.get("quality")) == quality:
				source = entry
	var trades := Protocol.as_int(source.get("trades"))
	var median: Variant = source.get("median_unit")
	var last: Variant = source.get("last_unit")
	if trades <= 0 or median == null:
		return {"median": -1.0, "last": -1.0, "trades": 0}
	return {"median": Protocol.as_float(median), "last": Protocol.as_float(last, -1.0), "trades": trades}


## 개당 값 표시: 정수면 정수로, 소수면 둘째 자리까지(서버 값이 그렇다)
static func number_text(value: float) -> String:
	if is_equal_approx(value, roundf(value)):
		return str(int(roundf(value)))
	return "%.2f" % value
