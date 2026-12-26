extends RefCounted

## 캡처 드라이버(`capture_driver.gd`)의 경매장 단계(item 235). 장면의 `{"market": {"op": ...}}` 한 단계가
## 이곳 `run` 을 부른다. 가짜 메시지는 쓰지 않는다. 버튼을 눌러 창이 서버에 보낸다.
##
## | op | 하는 일 |
## |---|---|
## | `watch` | 거절과 서버가 닫으라는 알림(`market_closed`)을 실행 기록(CAP 줄)에 남긴다. 처음에 한 번 |
## | `tab` | `tab`: browse, sell, mine. 탭 단추를 누른 것과 같다 |
## | `select` | `name`(한국어나 영어 이름). 둘러보기에서는 목록의 그 물건, 팔기에서는 소지품의 그 물건 |
## | `press_key` | `key`(번역 키). 지금 보이는 단추 가운데 그 글자인 것을 누른다 |
## | `code` | `env`(TOTP 비밀이 든 환경 변수 이름), `offset`(30초 단계 어긋남). 인증 코드 칸에 코드를 적는다. 비밀과 코드는 기록에 남기지 않는다 |
## | `buy_units` | 개당 가격 묶음 상세의 [합계 N에 구매] 단추를 누른다 |
## | `star` | `name`. 목록에서 그 물건의 즐겨찾기 별을 누른다 |
## | `filter` | `quality`(0~5), `usable`, `favorites`. 거르기 칸을 정하고 다시 검색한다 |
## | `spin` | `field`(`price`·`quantity`·`bid`·`units`), `value`. 팔기 양식, 입찰 칸, 개당 가격 사기 수량을 바꾼다 |
## | `mode` | `mode`: fixed, auction, unit. 팔기 양식의 방식 단추를 마우스 입력으로 누른다 |
## | `log` | 창이 보이는 상태(탭, 안내 줄, 작은 창, 지갑, 개수)를 실행 기록에 남긴다 |
## | `browser_stub` | 계정 화면 열기가 실제 브라우저를 열지 않고 주소만 기록에 남긴다 |
## | `code_submit` | `env`, `offset`. 인증 코드 칸을 거치지 않고 코드를 곧바로 보낸다(서버의 `MFA_NOT_ENROLLED` 확인용) |
##
## 틀린 값이면 `fail` 에 오류 문장을 넘긴다(드라이버의 `_fail`).

const ALPHABET := "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567"
const TAB_NAMES := {"browse": 0, "sell": 1, "mine": 2}


static func run(root: Node, translator: TranslatorService, step: Dictionary, fail: Callable) -> void:
	var error := _run(root, translator, step)
	if not error.is_empty():
		fail.call(error)


static func _run(root: Node, translator: TranslatorService, step: Dictionary) -> String:
	var screen := _screen(root)
	if screen == null:
		return "경매장 창이 없다"
	match str(step.get("op")):
		"watch": _watch(root, screen)
		"tab":
			if not TAB_NAMES.has(str(step.get("tab"))):
				return "모르는 탭 %s" % step.get("tab")
			screen.show_tab(MarketScreen.Tab.values()[int(TAB_NAMES[str(step.get("tab"))])])
		"select": return _select(screen, translator, str(step.get("name")))
		"press_key": return _press_key(root, translator, str(step.get("key")))
		"code": return _code(screen, step)
		"spin": return _spin(root, step)
		"mode":
			var sell: MarketSell = screen.get_node("%SellPage")
			var buttons := Protocol.as_dict(sell.get("_mode_buttons"))
			var picked: Button = null
			if buttons.has(str(step.get("mode"))):
				picked = buttons[str(step.get("mode"))]
			if picked == null:
				return "모르는 방식 %s" % step.get("mode")
			# 사람이 누르는 것과 같은 마우스 입력. 같은 그룹의 다른 단추가 풀리는지까지 같이 본다
			_click(picked)
		"log": _log(screen)
		"browser_stub":
			screen.url_opener = func(url: String) -> int:
				print("CAP market browser url=%s (열지 않음)" % url)
				return OK
		"code_submit":
			var secret := OS.get_environment(str(step.get("env")))
			screen.flow().submit_code(totp(secret, int(step.get("offset", 0))))
		"buy_units":
			var browse_page: MarketBrowse = screen.get_node("%BrowsePage")
			var detail: MarketDetail = browse_page.get("_detail")
			var buy: Button = detail.get("_buy_units")
			buy.pressed.emit()
		"star": return _star(screen, str(step.get("name")))
		"filter": _filter(screen, step)
		_: return "모르는 경매장 op %s" % step.get("op")
	return ""


## 단추 가운데에 마우스 이동과 왼쪽 단추 누름, 뗌을 넣는다(창의 입력 경로를 그대로 지난다)
static func _click(button: Button) -> void:
	var viewport := button.get_viewport()
	var at := button.get_global_rect().get_center()
	var move := InputEventMouseMotion.new()
	move.position = at
	move.global_position = at
	viewport.push_input(move)
	for down: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		click.position = at
		click.global_position = at
		viewport.push_input(click)


static func _screen(root: Node) -> MarketScreen:
	return root.find_child("Market", true, false) as MarketScreen


static func _watch(root: Node, screen: MarketScreen) -> void:
	var sender := root.find_child("ActionSender", true, false) as ActionSender
	sender.request_rejected.connect(func(seq: int, payload: Dictionary) -> void:
		print("CAP market rejected seq %d %s %s" % [seq, payload.get("verb"), payload.get("reason_code")]))
	var store := (root.get_node("/root/GameState") as GameStateStore).market
	store.closed_by_server.connect(func(reason: String) -> void: print("CAP market closed_by_server %s" % reason))
	screen.open_changed.connect(func(open: bool) -> void: print("CAP market window open=%s" % open))


static func _names(value: Variant) -> Array[String]:
	var names := Protocol.as_dict(value)
	return [str(names.get("ko", "")), str(names.get("en", ""))]


static func _select(screen: MarketScreen, translator: TranslatorService, name: String) -> String:
	var state := screen.get_node("/root/GameState") as GameStateStore
	if screen.current_tab() == MarketScreen.Tab.SELL:
		for raw: Variant in Protocol.as_array(state.inventory.get("items")):
			var item := Protocol.as_dict(raw)
			if name in _names(item.get("name")):
				(screen.get_node("%SellPage") as MarketSell).select(str(item.get("id")))
				return ""
		return "소지품에 %s 이 없다" % name
	var page: MarketBrowse = screen.get_node("%BrowsePage")
	for raw: Variant in Protocol.as_dict(page.get("_rows")).values():
		var listing := Protocol.as_dict(raw)
		if name in _names(listing.get("name")):
			page.select(str(listing.get("id")))
			return ""
	return "목록에 %s 이 없다" % name


static func _press_key(root: Node, translator: TranslatorService, key: String) -> String:
	var label := translator.t(key)
	var found := _find(root, func(n: Node) -> bool:
		var button := n as Button
		return button != null and button.text == label and button.is_visible_in_tree() and not button.disabled)
	if found == null:
		return "보이는 단추 %s 이 없다" % label
	(found as Button).pressed.emit()
	return ""


static func _find(node: Node, check: Callable) -> Node:
	if check.call(node):
		return node
	for child: Node in node.get_children():
		var hit := _find(child, check)
		if hit != null:
			return hit
	return null


static func _code(screen: MarketScreen, step: Dictionary) -> String:
	var secret := OS.get_environment(str(step.get("env")))
	if secret.is_empty():
		return "환경 변수 %s 가 비었다" % step.get("env")
	var edit := screen.get_node("%CodeEdit") as LineEdit
	edit.text = totp(secret, int(step.get("offset", 0)))
	return ""


static func _spin(root: Node, step: Dictionary) -> String:
	var spin: SpinBox = null
	match str(step.get("field")):
		"price": spin = (_screen(root).get_node("%SellPage") as MarketSell).get("_price")
		"quantity": spin = (_screen(root).get_node("%SellPage") as MarketSell).get("_quantity")
		"bid":
			var bid_page: MarketBrowse = _screen(root).get_node("%BrowsePage")
			var bid_detail: MarketDetail = bid_page.get("_detail")
			spin = bid_detail.get("_bid_spin")
		"units":
			var page: MarketBrowse = _screen(root).get_node("%BrowsePage")
			var detail: MarketDetail = page.get("_detail")
			spin = detail.get("_qty_spin")
	if spin == null:
		return "모르는 칸 %s" % step.get("field")
	spin.value = float(step.get("value"))
	spin.value_changed.emit(spin.value)
	return ""


static func _star(screen: MarketScreen, name: String) -> String:
	var browse: MarketBrowse = screen.get_node("%BrowsePage")
	var rows := Protocol.as_dict(browse.get("_rows")).values()
	var list: VBoxContainer = browse.get("_list")
	for index: int in range(mini(rows.size(), list.get_child_count())):
		if name in _names(Protocol.as_dict(rows[index]).get("name")):
			var star := list.get_child(index).get_child(0) as StarButton
			if star == null:
				return "%s 줄에 별이 없다" % name
			star.pressed.emit()
			return ""
	return "목록에 %s 이 없다" % name


## 거르기 칸을 고르고 다시 검색한다. `quality`(0~5), `usable`, `favorites`
static func _filter(screen: MarketScreen, step: Dictionary) -> void:
	var browse: MarketBrowse = screen.get_node("%BrowsePage")
	var filters: MarketFilters = browse.get("_extras")
	var quality: OptionButton = filters.get("_quality")
	var usable: CheckBox = filters.get("_usable")
	var favorites: CheckBox = filters.get("_favorites")
	quality.select(int(step.get("quality", 0)))
	usable.button_pressed = bool(step.get("usable", false))
	favorites.button_pressed = bool(step.get("favorites", false))
	browse.call("_search_now", 1)


static func _log(screen: MarketScreen) -> void:
	var state := screen.get_node("/root/GameState") as GameStateStore
	var market := state.market
	print("CAP market log features=%s wallet_store=%s" % [JSON.stringify(state.server_features),
		JSON.stringify(state.wallet.balance)])
	print("CAP market log tab=%d notice=%s overlay=%d busy=%s" % [int(screen.current_tab()),
		screen.notice_text().replace("\n", " "), int(screen.overlay().mode()), screen.flow().is_busy()])
	print("CAP market log wallet=%s claims=%s mfa=%s results=%d mine=%d/%d/%d" % [
		JSON.stringify(market.state.get("wallet")), market.state.get("claims"),
		JSON.stringify(Protocol.as_dict(market.state.get("mfa")).get("unlocked")),
		Protocol.as_array(market.results.get("listings")).size(),
		Protocol.as_array(market.mine.get("listings")).size(), Protocol.as_array(market.mine.get("bids")).size(),
		Protocol.as_array(market.mine.get("claims")).size()])


## RFC 6238(30초, 6자리, SHA-1). 서버 하니스와 같은 계산이다
static func totp(secret_b32: String, offset: int) -> String:
	var key := PackedByteArray()
	var bits := 0
	var buffer := 0
	for character: String in secret_b32.to_upper().replace("=", ""):
		buffer = (buffer << 5) | ALPHABET.find(character)
		bits += 5
		if bits >= 8:
			bits -= 8
			key.append((buffer >> bits) & 0xFF)
			buffer &= (1 << bits) - 1
	var counter := int(Time.get_unix_time_from_system() / 30.0) + offset
	var message := PackedByteArray()
	message.resize(8)
	for index: int in 8:
		message[7 - index] = (counter >> (8 * index)) & 0xFF
	var digest := Crypto.new().hmac_digest(HashingContext.HASH_SHA1, key, message)
	var start := digest[19] & 0x0F
	var value := ((digest[start] & 0x7F) << 24) | (digest[start + 1] << 16) | (digest[start + 2] << 8) | digest[start + 3]
	return "%06d" % (value % 1000000)
