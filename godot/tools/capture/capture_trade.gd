extends RefCounted

## 캡처 드라이버(`capture_driver.gd`)의 거래 창 단계(item 322). 장면의 `{"trade": {"op": ...}}` 한 단계가 이곳 `run` 을 부른다.
##
## | op | 하는 일 |
## |---|---|
## | `watch` | 거절, 거래 결과, 창의 여닫기를 실행 기록(CAP 줄)에 남긴다. 처음에 한 번 |
## | `pick` | `name`(한국어나 영어 이름. 없으면 아무것이나), `side`: stock(기본), bag, worn. 그 물건을 누른다(같은 이름이 여럿이면 가장 많은 것). `right` 면 오른쪽 단추, `shift` 면 Shift 와 함께 |
## | `focus` | `pick` 처럼 찾아 누르지 않고 포커스만 둔다(패드 장면에서 자리 잡기) |
## | `button` | `name`: less, more, one, ten, all, go, gear. 가운데의 단추를 누른다 |
## | `log` | 은화, 무게, 고른 것, 까닭, 단추의 글, 결과 줄, 가방의 종류 수, 누르는 곳의 크기를 실행 기록에 남긴다 |
##
## 누르기는 창의 입력 경로를 그대로 지나는 마우스 입력이다.

const BUTTONS := {"less": "_less", "more": "_more", "one": "_one", "ten": "_ten", "all": "_all", "go": "_go", "gear": "_gear"}


static func run(root: Node, translator: TranslatorService, step: Dictionary, fail: Callable) -> void:
	var error := _run(root, translator, step)
	if not error.is_empty():
		fail.call(error)


static func _run(root: Node, translator: TranslatorService, step: Dictionary) -> String:
	var screen := root.find_child("Trade", true, false) as TradeScreen
	if screen == null:
		return "거래 창이 없다"
	match str(step.get("op")):
		"watch": _watch(root, screen)
		"pick", "focus": return _pick(screen, step)
		"button":
			var button: Button = screen.deal().get(str(BUTTONS.get(str(step.get("name")), "")))
			if button == null or not button.is_visible_in_tree():
				return "단추 %s 가 보이지 않는다" % step.get("name")
			_click(button)
		"log": _log(screen, translator)
		_: return "모르는 거래 창 op %s" % step.get("op")
	return ""


static func _watch(root: Node, screen: TradeScreen) -> void:
	var sender := root.find_child("ActionSender", true, false) as ActionSender
	sender.request_rejected.connect(func(_seq: int, payload: Dictionary) -> void:
		print("CAP trade rejected %s %s" % [payload.get("verb"), payload.get("reason_code")]))
	var store := (root.get_node("/root/GameState") as GameStateStore).trade
	store.result_received.connect(func(payload: Dictionary) -> void:
		print("CAP trade result %s %s x%s total %s" % [payload.get("kind"), Protocol.as_dict(payload.get("name")).get("en"),
			payload.get("quantity"), payload.get("total")]))
	store.closed_by_server.connect(func(reason: String) -> void: print("CAP trade closed_by_server %s" % reason))
	screen.open_changed.connect(func(open: bool) -> void: print("CAP trade window open=%s" % open))


static func _pick(screen: TradeScreen, step: Dictionary) -> String:
	var name := str(step.get("name", ""))
	var side := str(step.get("side", TradeRules.STOCK))
	if not screen.visible:
		return "거래 창이 열려 있지 않다"
	var lots := screen.stock().shown_lots() if side == TradeRules.STOCK else screen.bag().shown_lots()
	var prefix := TradePad.STOCK if side == TradeRules.STOCK else TradePad.BAG
	if side == TradeRules.WORN:
		lots = []
		prefix = TradePad.WORN
		var store := screen.get_node("/root/GameState") as GameStateStore
		for item: Dictionary in Protocol.as_array(store.inventory.get("items")):
			if Protocol.as_bool(item.get("is_equipped")):
				lots.append(TradeRules.worn_lot(item, store.trade.offers()))
	lots.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["count"]) > int(b["count"]))
	for lot: Dictionary in lots:
		var names := Protocol.as_dict(Protocol.as_dict(lot.get("item")).get("name"))
		# 강화한 것은 서버가 이름 앞에 수치를 붙인다("+1 경비병의 검")
		if not (str(names.get("en")).ends_with(name) or str(names.get("ko")).ends_with(name)):
			continue
		for node: Node in screen.find_children("*", "Button", true, false):
			if node.get_meta("pad_key", "") == prefix + str(lot["key"]):
				if step.get("op") == "focus":
					(screen.find_child("TradePad", true, false) as TradePad).keeper.focus_to(node as Button)
					return ""
				_click(node as Button, Protocol.as_bool(step.get("right")), Protocol.as_bool(step.get("shift")))
				return ""
	return "%s 에 %s 이 없다" % [side, name]


static func _click(button: Button, right: bool = false, shift: bool = false) -> void:
	var viewport := button.get_viewport()
	var at := button.get_global_rect().get_center()
	var move := InputEventMouseMotion.new()
	move.position = at
	move.global_position = at
	viewport.push_input(move)
	for down: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_RIGHT if right else MOUSE_BUTTON_LEFT
		click.pressed = down
		click.shift_pressed = shift
		click.position = at
		click.global_position = at
		viewport.push_input(click)


static func _log(screen: TradeScreen, translator: TranslatorService) -> void:
	var text := func(path: String) -> String: return (screen.get_node(path) as Label).text
	var go := screen.deal().go_button()
	print("CAP trade open=%s npc[%s %s] me[%s %s] pick=%s:%s x%d why[%s] go[%s disabled=%s] notice[%s] confirm=%s" % [screen.visible,
		text.call("%MerchantName"), text.call("%MerchantSilver"), text.call("%MySilver"), text.call("%MyWeight"), screen.side(),
		screen.key(), screen.deal().quantity, screen.deal().message(), go.text, go.disabled, text.call("%TradeNotice"),
		screen.confirm_dialog().visible])
	print("CAP trade sizes bag=%d kinds, %d columns, go=%s, locale=%s" % [screen.bag().shown_lots().size(),
		screen.bag().columns(), go.size, translator.get_locale()])
