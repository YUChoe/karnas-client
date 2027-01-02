class_name TradePad
extends Node

## 거래 창의 게임패드와 키보드 조작. 포커스 되찾기와 테두리는 `FocusKeeper` 가 맡는다.
##
##   패드: 방향으로 칸 사이, A 로 고르고 거래 단추로 옮긴다(거래 단추에서는 거래한다). X 하나 바로 거래, Y 거래 단추로,
##     LB·RB 상인 쪽과 내 쪽, B 거래 단추에서는 고른 칸으로, 그 밖에서는 창 닫기
##   키보드: 화살표로 고르고, Tab 으로 쪽을 바꾸고, Enter 로 거래 단추에 간다. 거래 단추에서 Enter 면 거래하고 Tab 이면 목록으로 돌아간다. Esc 는 늘 창을 닫는다
##   거래 단추에서는 둘 다 왼쪽·오른쪽으로 수량을 바꾼다

const STOCK := "stock:"
const BAG := "bag:"
## 장비 칸의 키(`EquipmentPanel`)
const WORN := "item:"
const GO := "deal:go"

var keeper: FocusKeeper = null
var _screen: TradeScreen = null
var _translator: TranslatorService = null
## 내 쪽을 보고 있는가
var _mine := false


static func attach(screen: TradeScreen, translator: TranslatorService) -> TradePad:
	var pad := TradePad.new()
	pad.name = "TradePad"
	pad._screen = screen
	pad._translator = translator
	screen.add_child(pad)
	pad.keeper = FocusKeeper.attach(screen, pad.first_control, pad.hint_text)
	pad.keeper.on(PadInput.NEXT, pad.switch_side).on(PadInput.PREV, pad.switch_side)
	pad.keeper.on(PadInput.MORE, pad.trade_one).on(KeyBindings.TOGGLE_INVENTORY, pad.go_to_deal)
	screen.open_changed.connect(func(open: bool) -> void: if open: pad._mine = false)
	return pad


func hint_text() -> String:
	return _translator.t("ui.pad.hint.trade")


## 처음(또는 되찾을 곳이 없을 때) 포커스: 고른 칸, 보고 있는 쪽의 첫 칸, 다른 쪽의 첫 칸.
func first_control() -> Control:
	var chosen := _chosen_cell()
	if chosen != null:
		return chosen
	for prefix: String in ([BAG, STOCK] if _mine else [STOCK, BAG]):
		var found := keeper.nearest(prefix, Vector2.ZERO, true)
		if found != null:
			return found
	return _screen.get_node("%TradeClose") as Control


func _chosen_cell() -> Control:
	var prefix: String = {TradeRules.STOCK: STOCK, TradeRules.BAG: BAG, TradeRules.WORN: WORN}.get(_screen.side(), "")
	return null if prefix.is_empty() else keeper.find_key(prefix + _screen.key())


func _on_deal(focus: Control) -> bool:
	return focus != null and _screen.deal().is_ancestor_of(focus)


func switch_side() -> void:
	_mine = not _mine
	keeper.focus_to(keeper.nearest(BAG if _mine else STOCK, Vector2.ZERO, true))


## X. 포커스가 있는 칸의 것 하나를 바로 거래한다
func trade_one() -> void:
	var lot := _lot_of(keeper.current_focus())
	if not lot.is_empty():
		_screen.quick(lot, false)


func go_to_deal() -> void:
	var lot := _lot_of(keeper.current_focus())
	if not lot.is_empty():
		_screen.select(lot)
	_focus_deal()


## 거래 단추로 옮긴다. 장착한 것이면 [해제] 다
func _focus_deal() -> bool:
	if _screen.side().is_empty():
		return false
	var deal := _screen.deal()
	keeper.focus_to(deal.gear_button() if _screen.side() == TradeRules.WORN else deal.go_button())
	return true


func _lot_of(focus: Control) -> Dictionary:
	var pad_key := str(focus.get_meta("pad_key", "")) if focus != null else ""
	var lots: Array[Dictionary] = []
	if pad_key.begins_with(STOCK):
		lots = _screen.stock().shown_lots()
	elif pad_key.begins_with(BAG):
		lots = _screen.bag().shown_lots()
	for lot: Dictionary in lots:
		if lot["key"] == pad_key.substr(pad_key.find(":") + 1):
			return lot
	return {}


func _input(event: InputEvent) -> void:
	if not _screen.is_visible_in_tree() or PadDialogs.top(get_viewport()) != null or KeyBindings.is_typing(get_viewport()):
		return
	if handle(event):
		get_viewport().set_input_as_handled()


## 입력 하나. 맡았으면 참이다. 테스트가 직접 부른다.
func handle(event: InputEvent) -> bool:
	var focus := keeper.current_focus()
	if _on_deal(focus):
		return _handle_deal(event, focus)
	if PadInput.is_pad_event(event):
		if event.is_action_pressed("ui_accept") and not keeper.guarded():
			return _accept(focus)
		return false
	return event is InputEventKey and _handle_key(event)


func _handle_deal(event: InputEvent, focus: Control) -> bool:
	if focus == _screen.deal().go_button():
		for action: String in ["ui_left", "ui_right"]:
			if event.is_action_pressed(action, true):
				_screen.deal().set_quantity(_screen.deal().quantity + (1 if action == "ui_right" else -1))
				return true
	# 키보드의 Esc 는 맡지 않는다(창이 바로 닫힌다). 마우스로 단추를 누른 뒤에도 포커스는 그 단추에 남아 있다
	if event.is_action_pressed(KeyBindings.CLOSE if PadInput.is_pad_event(event) else "ui_focus_next"):
		_leave_deal(focus)
		return true
	return false


## 거래 단추에서 고른 칸으로 돌아간다
func _leave_deal(focus: Control) -> void:
	if PadInput.using_pad:
		keeper.focus_to(first_control())
	elif focus.is_inside_tree():
		focus.release_focus()


## 패드 A. 칸이면 고르고 거래 단추로 옮긴다
func _accept(focus: Control) -> bool:
	var pad_key := str(focus.get_meta("pad_key", "")) if focus != null else ""
	var lot := _lot_of(focus)
	if not lot.is_empty():
		_screen.select(lot)
	elif pad_key.begins_with(WORN):
		_screen.select_worn(pad_key.trim_prefix(WORN))
	else:
		return false
	return _focus_deal()


func _handle_key(event: InputEvent) -> bool:
	if event.is_action_pressed("ui_focus_next"):
		_mine = not _mine
		_step(0)
		return true
	if event.is_action_pressed("ui_accept"):
		if not _focus_deal():
			_step(0)
		return true
	var steps := {"ui_up": -_screen.bag().columns() if _mine else -1, "ui_down": _screen.bag().columns() if _mine else 1,
		"ui_left": -1 if _mine else 0, "ui_right": 1 if _mine else 0}
	for action: String in steps:
		if event.is_action_pressed(action, true):
			_step(Protocol.as_int(steps[action]))
			return true
	return false


## 보고 있는 쪽에서 고른 것을 `by` 칸 옮긴다. 그 쪽에서 고른 것이 없으면 첫 칸을 고른다.
func _step(by: int) -> void:
	var lots := _screen.bag().shown_lots() if _mine else _screen.stock().shown_lots()
	if lots.is_empty():
		return
	var at := -1
	for index: int in lots.size():
		if lots[index]["side"] == _screen.side() and lots[index]["key"] == _screen.key():
			at = index
	_screen.select(lots[0] if at < 0 else lots[clampi(at + by, 0, lots.size() - 1)])
