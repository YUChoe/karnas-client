extends RefCounted

## 창에 보이는 값(소지품, 전투, 경매장)에 배치를 합치는 규칙. 방과 인물은 `photo_layout.gd` 가 맡는다.
## 고친 값은 같은 `edit` 에 id 로 담는다. 화면과 파일을 모른다.
##
##   내 캐릭터    {hp, max_hp, stamina, max_stamina, silver}
##   전투 참가자  {hp, max_hp, stamina, max_stamina}. 몹의 종류는 방의 엔티티처럼 {name, sprite} 다
##   소지품       {stack_count, is_equipped}. 더한 것은 `added` 에 `owned` 표시로 구별한다
##   경매장 줄    {price, item: 목록의 물건}

const OWNED := "owned"
const VITALS: Array[String] = ["hp", "max_hp", "stamina", "max_stamina"]


## 기록한 `inventory` 에 배치를 합친 것. 입은 칸과 무게는 항목에 맞춘다
static func inventory(base: Dictionary, layout: Dictionary, my_id: String) -> Dictionary:
	var out := base.duplicate(true)
	var edits := Protocol.as_dict(layout["edit"])
	var items: Array = []
	var weight := 0.0
	for value: Variant in Protocol.as_array(out.get("items")):
		weight -= Items.total_weight(Protocol.as_dict(value))
	for value: Variant in Protocol.as_array(out.get("items")) + owned(layout):
		var item := Protocol.as_dict(value)
		if Protocol.as_array(layout["removed"]).has(item.get("id")):
			continue
		var edit := Protocol.as_dict(edits.get(item.get("id")))
		if not edit.is_empty():
			# 서버가 조립한 이름에는 옛 개수와 "입음" 이 들어 있다. 지우면 화면이 이름과 개수로 다시 적는다
			item.erase("display_name")
		item.merge(edit, true)
		weight += Items.total_weight(item)
		items.append(item)
	out["items"] = items
	out["total_weight"] = snappedf(Protocol.as_float(base.get("total_weight")) + weight, 0.01)
	var equipped: Dictionary = {}
	for value: Variant in items:
		var item := Protocol.as_dict(value)
		if Protocol.as_bool(item.get("is_equipped")) and item.get("equipment_slot") != null:
			equipped[item["equipment_slot"]] = item.get("id")
	out["equipped"] = equipped
	var mine := Protocol.as_dict(edits.get(my_id))
	if mine.has("silver"):
		out["silver"] = mine["silver"]
	return out


## 소지품에 더한 것들
static func owned(layout: Dictionary) -> Array:
	return Protocol.as_array(layout["added"]).duplicate(true).filter(
		func(entry: Dictionary) -> bool: return entry.has(OWNED))


## 기록한 `combat_state` 에 배치를 합친 것. HP 가 0 이면 쓰러진 참가자다
static func combat(base: Dictionary, layout: Dictionary) -> Dictionary:
	var out := base.duplicate(true)
	var edits := Protocol.as_dict(layout["edit"])
	for value: Variant in Protocol.as_array(out.get("enemies")) + Protocol.as_array(out.get("allies")):
		var fighter := Protocol.as_dict(value)
		var edit := Protocol.as_dict(edits.get(fighter.get("id")))
		for key: String in VITALS + ["name", "look", "gear_look"]:
			if edit.has(key):
				fighter[key] = edit[key]
		if edit.has("hp"):
			fighter["is_alive"] = Protocol.as_int(edit["hp"]) > 0
	return out


## 기록한 `market_results` 에 배치를 합친 것
static func results(base: Dictionary, layout: Dictionary) -> Dictionary:
	var out := base.duplicate(true)
	for value: Variant in Protocol.as_array(out.get("listings")):
		var row := Protocol.as_dict(value)
		var edit := Protocol.as_dict(Protocol.as_dict(layout["edit"]).get(row.get("id")))
		if edit.has("price"):
			row["unit_price" if row.get("mode") == MarketRules.MODE_UNIT else "price"] = edit["price"]
		row.merge(Protocol.as_dict(edit.get("item")), true)
	return out


## 고른 줄의 상세(`market_listing`). 개당 가격이면 같은 물건의 줄들로 값 단계를 다시 만든다.
## recorded: 기록한 상세. 같은 물건일 때만 설명이 이어진다
static func detail(recorded: Dictionary, listings: Array, picked: String) -> Dictionary:
	var row: Dictionary = {}
	for value: Variant in listings:
		if Protocol.as_dict(value).get("id") == picked:
			row = value
	var out := row.duplicate(true)
	if recorded.get("template_id") == row.get("template_id"):
		out = recorded.duplicate(true)
		out.merge(row, not recorded.has("ladder"))
	out["type"] = Protocol.MARKET_LISTING
	if row.get("mode") != MarketRules.MODE_UNIT:
		return out
	var steps: Dictionary = {}
	for value: Variant in listings:
		var other := Protocol.as_dict(value)
		if other.get("mode") == MarketRules.MODE_UNIT and other.get("template_id") == row.get("template_id"):
			var price := Protocol.as_int(other.get("unit_price"))
			steps[price] = Protocol.as_int(steps.get(price)) + Protocol.as_int(other.get("remaining"))
	var prices := steps.keys()
	prices.sort()
	out["ladder"] = prices.map(func(price: int) -> Dictionary: return {"unit_price": price, "quantity": steps[price]})
	out["available"] = steps.values().reduce(func(sum: int, n: int) -> int: return sum + n, 0)
	return out


## 기록한 마감까지 남은 초(`ends_in`)를 지금부터의 마감 시각으로 바꾼다
static func with_deadlines(message: Dictionary, now: float) -> Dictionary:
	var out := message.duplicate(true)
	for value: Variant in [out] + Protocol.as_array(out.get("listings")):
		var row := Protocol.as_dict(value)
		if row.has("ends_in"):
			row["ends_at"] = Time.get_datetime_string_from_unix_time(int(now + Protocol.as_float(row["ends_in"]))) + "Z"
	return out
