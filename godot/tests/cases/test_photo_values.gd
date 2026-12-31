extends TestCase

const LAYOUT := preload("res://scripts/photo/photo_layout.gd")
const VALUES := preload("res://scripts/photo/photo_values.gd")


static func _inventory() -> Dictionary:
	return {"type": "inventory", "total_weight": 5.0, "max_weight": 25.0, "silver": 3, "equipped": {"head": "item/cap"}, "items": [
		{"id": "item/cap", "weight": 1.0, "stack_count": 1, "is_equipped": true, "equipment_slot": "head"},
		{"id": "item/potion", "display_name": {"en": "2 Potions"}, "weight": 2.0, "stack_count": 2, "is_equipped": false, "equipment_slot": null}]}


static func _results() -> Dictionary:
	return {"type": "market_results", "listings": [
		{"id": "a", "mode": "unit", "template_id": "potion", "unit_price": 7, "remaining": 5, "ends_in": 7200},
		{"id": "b", "mode": "unit", "template_id": "potion", "unit_price": 8, "remaining": 4, "ends_in": 60},
		{"id": "c", "mode": "fixed", "template_id": "cap", "price": 35}]}


func test_빈_배치는_창의_값을_바꾸지_않는다() -> void:
	var layout := LAYOUT.empty("s", {})
	assert_eq(VALUES.inventory(_inventory(), layout, "me"), _inventory())
	assert_eq(VALUES.results(_results(), layout), _results())


func test_소지품을_더하고_빼고_입으면_무게와_입은_칸이_맞는다() -> void:
	var layout := LAYOUT.empty("s", {})
	LAYOUT.edit_of(layout, "me")["silver"] = 120
	LAYOUT.edit_of(layout, "item/potion")["stack_count"] = 3
	LAYOUT.remove(layout, "item/cap")
	Protocol.as_array(layout["added"]).append({"id": "added/item/1", "kind": "object", "owned": true, "weight": 4.0,
		"is_equipped": true, "equipment_slot": "chest"})

	var out := VALUES.inventory(_inventory(), layout, "me")

	assert_eq(out["silver"], 120)
	assert_eq(Protocol.as_dict(Protocol.as_array(out["items"])[0]).has("display_name"), false, "옛 개수가 든 이름은 지운다")
	assert_eq(out["total_weight"], 10.0, "5 - 모자 1 + 물약 하나 2 + 옷 4")
	assert_eq(out["equipped"], {"chest": "added/item/1"})
	var room := {"entities": [], "room": {}}
	assert_eq(LAYOUT.room_info(room, layout, "me")["entities"], [], "소지품에 더한 것은 방에 놓이지 않는다")


func test_전투_참가자의_값과_종류를_바꾼다() -> void:
	var layout := LAYOUT.empty("s", {})
	LAYOUT.edit_of(layout, "rat").merge({"hp": 0, "max_hp": 9, "name": {"ko": "늑대", "en": "Wolf"}, "sprite": "x"})
	var base := {"enemies": [{"id": "rat", "hp": 5, "max_hp": 6, "is_alive": true, "name": {"ko": "쥐", "en": "Rat"}}],
		"allies": [{"id": "me", "hp": 15, "is_alive": true}]}

	var enemy := Protocol.as_dict(Protocol.as_array(VALUES.combat(base, layout)["enemies"])[0])

	assert_eq(enemy["max_hp"], 9)
	assert_eq(enemy["is_alive"], false)
	assert_eq(Protocol.as_dict(enemy["name"])["ko"], "늑대")


func test_경매장_값을_고치면_상세의_값_단계도_바뀐다() -> void:
	var layout := LAYOUT.empty("s", {})
	LAYOUT.edit_of(layout, "a")["price"] = 9
	LAYOUT.edit_of(layout, "c").merge({"price": 40, "item": {"template_id": "boots"}})
	var listings := Protocol.as_array(VALUES.results(_results(), layout)["listings"])

	var detail := VALUES.detail({"template_id": "potion", "ladder": [], "description": {"ko": "설명"}}, listings, "a")

	assert_eq(detail["ladder"], [{"unit_price": 8, "quantity": 4}, {"unit_price": 9, "quantity": 5}])
	assert_eq(detail["available"], 9)
	assert_eq(detail["description"], {"ko": "설명"})
	assert_eq(Protocol.as_dict(listings[2])["price"], 40)
	assert_eq(VALUES.detail({"template_id": "potion"}, listings, "c")["template_id"], "boots")


func test_마감은_언제_열어도_기록한_만큼_남는다() -> void:
	var now := 1800000000.0
	var row := Protocol.as_dict(Protocol.as_array(VALUES.with_deadlines(_results(), now)["listings"])[0])
	assert_eq(MarketRules.parse_time(Protocol.as_string(row["ends_at"])), now + 7200.0)
