class_name ItemCards
extends RefCounted

## 내 소지품 하나의 정보 창(`ItemCard`)과, 같은 칸에 장착한 것의 정보 창을 나란히 그린다.


## `box` 를 비우고 다시 그린다. compare: 장착한 것을 견주고 나란히 둘지. extra: `ItemCard` 의 options 에 더할 것
static func fill(box: BoxContainer, item: Dictionary, state: GameStateStore, translator: TranslatorService,
		width: float, compare: bool, extra: Dictionary = {}) -> void:
	MarketView.clear(box)
	var items := Protocol.as_array(state.inventory.get("items"))
	var worn := ItemCompare.worn_against(item, items) if compare else {}
	var strength := EolRules.base_value(state.player, "strength")
	var equipped := Protocol.as_bool(item.get("is_equipped"))
	var options := {"worn": worn, "strength": strength, "notes": notes(item, state, translator),
		"count": Items.grouped_count(item, items),
		"band": translator.t("ui.item_card.equipped" if equipped else "ui.item_card.in_bag")}
	var card := ItemCard.make(item, translator, width, options.merged(extra, true))
	box.add_child(card)
	if worn.is_empty():
		return
	var other := ItemCard.make(worn, translator, width, {"dim": true, "strength": strength,
		"notes": notes(worn, state, translator), "band": translator.t("ui.item_card.equipped")})
	box.add_child(other)
	ItemCard.align(card, other)


## 광원의 남은 시간, 굴에서 얻은 것
static func notes(item: Dictionary, state: GameStateStore, translator: TranslatorService) -> Array[String]:
	var out: Array[String] = []
	if TorchRules.is_light(item):
		out.append(TorchRules.left_text(TorchRules.seconds_left(item, state, Time.get_ticks_msec()), translator))
	if DungeonView.is_run_loot(item):
		out.append(DungeonView.run_loot_text(item, translator))
	return out
