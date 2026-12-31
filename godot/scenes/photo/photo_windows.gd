extends RefCounted

## 방 위에 열린 창과 전투 화면. 기록을 넣는 동안 사람이 열었던 창을 대신 열고, 그 창에 보이는 값에
## 배치를 합쳐 같은 길(디스패처)로 다시 넣는다. 화면은 모두 게임의 것이다.

const VALUES := preload("res://scripts/photo/photo_values.gd")
## 창을 여는 요청 → 조립 지점(`boot.gd`)의 화면
const OPENERS := {"request_inventory": "_inventory", "request_state": "_status"}
## 알림을 붙들어 두는 시간(초). 찍기 전까지 사라지지 않는다
const HELD := 100000.0
const MARKET_TABS := {"browse": MarketScreen.Tab.BROWSE, "sell": MarketScreen.Tab.SELL}

## 이 장면이 연 창의 요청(장면 파일의 `windows`). 다른 화면도 같은 요청을 보내므로 있는 것만 연다
var allowed: Array = []
var _boot: Node = null
var _store: GameStateStore = null
var _combat: CombatScreen = null
var _market: MarketScreen = null
var _inventory_base: Dictionary = {}
var _combat_base: Dictionary = {}
var _results_base: Dictionary = {}
var _listing_base: Dictionary = {}
## 차례 알림이 뜬 순간의 전투 이벤트(마지막으로 휘두른 것부터)
var _last_swing: Array[Dictionary] = []


func _init(boot: Node, store: GameStateStore) -> void:
	_boot = boot
	_store = store


## 기록에 있는데 화면이 스스로 보내지 않은 요청. 창을 여는 것이면 그 창을 연다(요청은 창이 보낸다).
func open_for(verb: String, target: String) -> bool:
	_combat = _boot.get("_combat")
	_market = _boot.get("_market")
	if not allowed.has(verb):
		return false
	if verb == MarketRules.VERB_OPEN:
		_market.open(target)
		return _market.visible
	var window: Control = _boot.get(OPENERS[verb])
	if window.visible:
		return false
	window.call("open")
	return window.visible


func capture() -> void:
	_combat = _boot.get("_combat")
	_market = _boot.get("_market")
	_inventory_base = {"type": Protocol.INVENTORY, "equipped": _store.equipped}
	_inventory_base.merge(_store.inventory)
	_inventory_base = _inventory_base.duplicate(true)
	_combat_base = _store.combat.duplicate(true) if _combat.visible else {}
	_results_base = _store.market.results.duplicate(true) if _market.visible else {}
	_listing_base = _store.market.listing.duplicate(true) if _market.visible else {}
	_last_swing = []
	for entry: Dictionary in _store.event_log:
		var key := Protocol.as_string(Protocol.as_dict(entry.get("message")).get("key"))
		if key == "combat.attack_swing":
			_last_swing = []
		if key.begins_with("combat."):
			_last_swing.append(entry)


func covers_room() -> bool:
	for part: String in ["_combat", "_market", "_status", "_inventory", "_look"]:
		if _shown(part):
			return true
	return not _store.dialogue.is_empty()


func _shown(part: String) -> bool:
	var window: Control = _boot.get(part)
	return window.visible


func in_combat() -> bool:
	return not _combat_base.is_empty()


## 조작 창의 목록에 보일 것: 전투 참가자, 소지품, 경매장 줄. 방을 가리는 창이 없으면 비어 있다
func rows() -> Array:
	if in_combat():
		return Protocol.as_array(_store.combat.get("enemies")) + Protocol.as_array(_store.combat.get("allies"))
	if _market.visible and _market.current_tab() == MarketScreen.Tab.BROWSE:
		return Protocol.as_array(_store.market.results.get("listings"))
	if _market.visible or _shown("_inventory"):
		return Protocol.as_array(_store.inventory.get("items"))
	return []


func row(id: String) -> Dictionary:
	for value: Variant in rows():
		if Protocol.as_dict(value).get("id") == id:
			return value
	return {}


## 고른 것의 고칠 수 있는 수. 칸 이름 → 지금 값
func numbers(id: String, layout: Dictionary) -> Dictionary:
	var found := row(id)
	var keys: Array[String] = []
	if id == Protocol.as_string(_store.player.get("id")):
		var mine := {"silver": _store.silver()}
		for key: String in VALUES.VITALS:
			mine[key] = _store.player.get(key)
		return mine
	if in_combat() and not found.is_empty():
		keys = VALUES.VITALS if found.get("stamina") != null else VALUES.VITALS.slice(0, 2)
	elif found.has("mode"):
		return {"price": MarketRules.shown_price(found)}
	elif not found.is_empty():
		var out := {"stack_count": Items.stack_count(found)}
		var view := Protocol.as_dict(Protocol.as_dict(layout["view"]).get("market"))
		if _market.visible and view.get("pick") == id:
			out["price"] = Protocol.as_int(view.get("price"), 1)
		return out
	var out: Dictionary = {}
	for key: String in keys:
		out[key] = found.get(key)
	return out


func apply(layout: Dictionary, my_id: String, handle: Callable) -> void:
	if _inventory_base.has("items"):
		handle.call(VALUES.inventory(_inventory_base, layout, my_id))
	var look: LookModal = _boot.get("_look")
	if look.is_active() and look.edit().mode == LookEdit.Mode.CREATE:
		look.open_create(_store.player.get("look"))
	if _market.visible:
		_apply_market(layout, handle)
	if in_combat():
		_apply_combat(layout, handle)
	# 답이 오지 않는 요청이 나중에 시간 초과로 화면을 바꾸지 않게 한다
	(_boot.get_node("ActionSender") as ActionSender).clear_pending()


func _apply_market(layout: Dictionary, handle: Callable) -> void:
	var view := Protocol.as_dict(Protocol.as_dict(layout["view"]).get("market"))
	var pick := Protocol.as_string(view.get("pick"))
	var now := Time.get_unix_time_from_system()
	var tab: MarketScreen.Tab = MARKET_TABS[Protocol.as_string(view.get("tab"), "browse")]
	if _market.current_tab() != tab:
		_market.show_tab(tab)
	if tab == MarketScreen.Tab.BROWSE:
		var results := VALUES.with_deadlines(VALUES.results(_results_base, layout), now)
		handle.call(results)
		var listings := Protocol.as_array(results.get("listings"))
		var page: MarketBrowse = _market.get_node("%BrowsePage")
		for value: Variant in listings:
			var row := Protocol.as_dict(value)
			if row.get("id") == pick:
				page.select(MarketRules.UNIT_PREFIX + Protocol.as_string(row.get("template_id"))
					if row.get("mode") == MarketRules.MODE_UNIT else pick)
				handle.call(VALUES.with_deadlines(VALUES.detail(_listing_base, listings, pick), now))
		return
	var sell: MarketSell = _market.get_node("%SellPage")
	sell.select(pick)
	if view.has("mode"):
		var modes: Dictionary = sell.get("_mode_buttons")
		var button: Button = modes[view["mode"]]
		button.button_pressed = true
		button.pressed.emit()
	if view.has("price"):
		var price: SpinBox = sell.get("_price")
		price.value = Protocol.as_float(view["price"])


## 고친 전투 상태를 알림과 떠오르는 숫자 없이 그린다.
func _apply_combat(layout: Dictionary, handle: Callable) -> void:
	var snapshot := VALUES.combat(_combat_base, layout)
	_combat.settle()
	_combat.set("_previous", snapshot.duplicate(true))
	_combat.set("_seen_enemies", _absent_enemies(snapshot, Protocol.as_dict(layout["edit"])))
	handle.call(snapshot)
	_combat.settle()
	show_moment(layout)


## 방 목록에서 빠진 적은 기록에 그림이 없다. 종류를 고쳤으면 그 그림으로 세운다
func _absent_enemies(snapshot: Dictionary, edits: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for value: Variant in Protocol.as_array(snapshot.get("enemies")):
		var enemy := Protocol.as_dict(value)
		var edit := Protocol.as_dict(edits.get(enemy.get("id")))
		if edit.has("sprite") and not _store.entities.has(enemy.get("id")):
			out[enemy["id"]] = {"id": enemy["id"], "kind": ActionRules.KIND_MONSTER, "disposition": "hostile",
				"name": enemy.get("name"), "sprite": edit["sprite"]}
	return out


## 시간이 흐르면 바뀌는 것을 찍는 순간으로 되돌린다: 남은 시간, 차례 알림, 마지막 공격의 띠와 숫자
func show_moment(layout: Dictionary) -> void:
	if not in_combat():
		return
	(_combat.get_node("%TurnStrip") as CombatTurnStrip).sync_clock(_store.combat)
	var banner := _combat.get_node("%TurnBanner") as CombatTurnBanner
	banner.cancel()
	(_combat.get_node("%BandPanel") as CombatBanner).clear_flash()
	var stage := _combat.get_node("%Stage") as CombatStage
	var pops: Array = stage.get("_pops")
	pops.clear()
	# 차례 칩은 화면이 자리를 잡은 뒤에 그려야 제 글자 크기다
	_combat.call("_render")
	if not Protocol.as_bool(Protocol.as_dict(layout["view"]).get("moment")):
		return
	for entry: Dictionary in _last_swing:
		_combat.call("_on_combat_event", entry)
	# 띠와 숫자만 되살리고 인물은 서 있는 모습으로 둔다
	stage.set("_motions", {})
	var translator := _boot.get_node("/root/Translator") as TranslatorService
	var names: Dictionary = _combat.get("_names")
	banner.play(translator.t("ui.combat.turn_banner", {"name": names.get(_store.combat.get("current_turn"))}), HELD)
