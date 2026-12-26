class_name MarketPriceView
extends RefCounted

## 시세 줄(2차 `price`, 서버 `market_price`). 상세와 팔기 양식이 함께 쓴다.
##
## 경매장 값은 유료 재화(`premium.name`)이고 상인 값(`npc_buy`, `npc_sell`)은 실버다. 한 줄에 섞지 않고
## 단위를 적는다. 거래가 없으면 "거래 기록 없음". 서버가 `price` 기능을 알리지 않으면 아무것도 그리지 않는다.


## 시세 줄 묶음. `quality` 는 퀄리티가 있는 물건의 값(`by_quality`)을 보려 할 때 쓴다(-1 이면 전체)
static func build(translator: TranslatorService, store: MarketStore, template_id: String, quality: int = -1) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	if not store.has_capability("price") or template_id.is_empty():
		box.visible = false
		return box
	var price := Protocol.as_dict(store.prices.get(template_id))
	var days := Protocol.as_int(price.get("window_days"), 7)
	box.add_child(MarketView.wrapped(translator.t("ui.market.price.title",
		{"days": days, "currency": translator.t("premium.name")}), MarketView.MUTED, 12))
	if price.is_empty():
		box.add_child(MarketView.wrapped(translator.t("ui.market.price.loading"), MarketView.MUTED, 12))
		return box
	var stats := MarketUnits.price_stats(price, quality)
	if Protocol.as_int(stats.get("trades")) <= 0:
		box.add_child(MarketView.wrapped(translator.t("ui.market.price.none"), null, 13))
	else:
		box.add_child(MarketView.wrapped(translator.t("ui.market.price.stats", {
			"median": MarketUnits.number_text(Protocol.as_float(stats.get("median"))),
			"last": MarketUnits.number_text(Protocol.as_float(stats.get("last"))),
			"trades": Protocol.as_int(stats.get("trades"))}), null, 13))
	var buy: Variant = price.get("npc_buy")
	var sell: Variant = price.get("npc_sell")
	if buy != null:
		box.add_child(MarketView.wrapped(translator.t("ui.market.price.npc_buy", {"n": Protocol.as_int(buy)}),
			MarketView.MUTED, 12))
	if sell != null:
		box.add_child(MarketView.wrapped(translator.t("ui.market.price.npc_sell", {"n": Protocol.as_int(sell)}),
			MarketView.MUTED, 12))
	return box


## [시세로 맞추기] 가 채울 개당 값(가운데 값을 반올림, 최소 1). 거래가 없거나 시세가 없으면 0
static func suggested_unit(store: MarketStore, template_id: String, quality: int = -1) -> int:
	var stats := MarketUnits.price_stats(Protocol.as_dict(store.prices.get(template_id)), quality)
	if Protocol.as_int(stats.get("trades")) <= 0:
		return 0
	return maxi(roundi(Protocol.as_float(stats.get("median"))), 1)
