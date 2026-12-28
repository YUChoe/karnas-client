class_name MarketPad
extends Node

## 경매장 창의 게임패드 조작(게임패드 design 5.6, 12절 5단계).
##
##   LB·RB: 탭(둘러보기, 팔기, 내 경매)
##   둘러보기: 방향으로 줄 사이, A 로 줄을 골라 상세를 열고 상세의 첫 칸(입찰 금액·구매 단추)으로, B 로 그 줄에 돌아온다.
##     LT·RT 쪽 넘기기, X 거르기(분류 고르기)로, Y 검색 칸으로. 즐겨찾기 별은 줄 왼쪽이다
##   팔기·내 경매: 방향으로 줄·단추 사이, A 누르기
## 쓰기(입찰, 즉시 구매, 등록, 경매 취소)는 지금 확인 창(`MarketOverlay`)을 그대로 거친다. 패드로 띄우면 처음 포커스는
## [취소]다. 확인 창이 닫히면 띄우기 전의 칸으로 돌아간다.
## 목록을 다시 받아 그려도 같은 경매(`pad_key`)에 남는다. 그 경매가 사라지면 가까운 줄로 가고 잠깐 A 를 받지 않는다
## (FocusKeeper). 상세의 단추 키는 경매마다 따로라 사라진 경매의 자리에서 다른 경매의 구매로 옮겨 가지 않는다.
## 글자(검색어, 인증 코드)는 키보드로 친다. 화면 키보드는 없다.

const ROW := "row:"
const STAR := "star:"
const SELL := "sell:"
const MINE := "mine:"
## 상세가 줄을 고른 뒤 첫 칸이 그려지기를 기다리는 시간(ms). 지나면 줄에 남는다
const WAIT_MS := 2000

var keeper: FocusKeeper = null
var _market: MarketScreen = null
var _translator: TranslatorService = null
var _browse: MarketBrowse = null
## A 로 고른 줄 id. 상세의 첫 칸이 그려지면 그리로 옮긴다
var _pending := ""
var _pending_until := 0
## 확인 창을 띄우기 전의 포커스
var _before: Control = null
## 열 때 목록이 아직 없어 검색 칸에 둔 처음 포커스를, 첫 쪽이 오면 첫 줄로 옮길지(5.2). 패드를 누르면 그만둔다
var _auto_first := false


## 칸에 키를 붙인다. `focus_only` 면 패드를 쓸 때만 포커스를 받는다(마우스·키보드 화면은 그대로).
static func key(control: Control, pad_key: String, focus_only: bool = true) -> void:
	control.set_meta("pad_key", pad_key)
	if focus_only:
		control.set_meta("pad_focus_only", true)


## 상세 칸의 키. 경매마다 앞머리가 달라 다른 경매의 칸으로 저절로 옮겨 가지 않는다.
static func action_key(listing_id: String, slot: String) -> String:
	return "act%s:%s" % [listing_id, slot]


static func attach(market: MarketScreen, translator: TranslatorService) -> MarketPad:
	var pad := MarketPad.new()
	pad.name = "MarketPad"
	pad._market = market
	pad._translator = translator
	pad._browse = market.get_node("%BrowsePage") as MarketBrowse
	market.add_child(pad)
	pad.keeper = FocusKeeper.attach(market, pad.first_control, pad.hint_text)
	pad.keeper.on(PadInput.NEXT, pad.next_tab.bind(1)).on(PadInput.PREV, pad.next_tab.bind(-1))
	pad.keeper.on(PadInput.TRIGGER_LEFT, pad.page.bind(-1)).on(PadInput.TRIGGER_RIGHT, pad.page.bind(1))
	pad.keeper.on(PadInput.MORE, pad.focus_filters).on(KeyBindings.TOGGLE_INVENTORY, pad.focus_search)
	market.open_changed.connect(func(open: bool) -> void: pad._auto_first = open)
	var overlay := market.overlay()
	overlay.visibility_changed.connect(func() -> void: pad._on_overlay(overlay.visible))
	return pad


func _overlay_first() -> Control:
	var overlay := _market.overlay()
	if overlay.mode() == MarketOverlay.Mode.CODE:
		return overlay.get_node("%CodeEdit") as Control
	return overlay.get_node("%OverlayCancel") as Control


## 처음(또는 되찾을 곳이 없을 때) 포커스.
func first_control() -> Control:
	if _market.overlay().is_active():
		return _overlay_first()
	match _market.current_tab():
		MarketScreen.Tab.BROWSE:
			var selected := keeper.find_key(ROW + _browse.selected_id())
			if selected != null:
				return selected
			var row := keeper.nearest(ROW, Vector2.ZERO, true)
			return row if row != null else _browse.pad_search()
		MarketScreen.Tab.SELL:
			var item := keeper.nearest(SELL, Vector2.ZERO, true)
			if item != null:
				return item
		MarketScreen.Tab.MINE:
			var line := keeper.nearest(MINE, Vector2.ZERO, true)
			if line != null:
				return line
	return tab_button(_market.current_tab())


func tab_button(tab: MarketScreen.Tab) -> Button:
	var tabs := _market.get_node("%Tabs")
	return tabs.get_child(int(tab)) as Button if int(tab) < tabs.get_child_count() else null


func hint_text() -> String:
	if _translator == null:
		return ""
	match _market.current_tab():
		MarketScreen.Tab.BROWSE:
			return _translator.t("ui.pad.hint.market_browse")
		MarketScreen.Tab.SELL:
			return _translator.t("ui.pad.hint.market_sell")
	return _translator.t("ui.pad.hint.market_mine")


## LB·RB: 탭을 넘기고 그 탭의 처음 칸에 포커스를 둔다.
func next_tab(step: int) -> void:
	if _market.overlay().is_active():
		return
	var tab: MarketScreen.Tab = posmod(int(_market.current_tab()) + step, 3) as MarketScreen.Tab
	_market.show_tab(tab)
	var target := first_control()
	keeper.focus_to(target if target != null else tab_button(tab))


## LT·RT: 둘러보기의 쪽 넘기기.
func page(delta: int) -> void:
	if _market.current_tab() == MarketScreen.Tab.BROWSE and not _market.overlay().is_active():
		_browse.pad_page(delta)


## X: 거르기(분류 고르기)로.
func focus_filters() -> void:
	if _market.current_tab() == MarketScreen.Tab.BROWSE and not _market.overlay().is_active():
		keeper.focus_to(_browse.pad_filters())


## Y: 검색 칸으로. 글자는 키보드로 친다.
func focus_search() -> void:
	if _market.current_tab() == MarketScreen.Tab.BROWSE and not _market.overlay().is_active():
		keeper.focus_to(_browse.pad_search())


func _input(event: InputEvent) -> void:
	if not _market.is_visible_in_tree() or not PadInput.is_pad_event(event) or not event.is_pressed():
		return
	_auto_first = false
	if handle(event):
		get_viewport().set_input_as_handled()


## 패드 입력 하나. 삼켰으면 참이다. A 를 줄에서 누르면 단추가 받도록 넘기고 기억만 한다. 테스트가 직접 부른다.
func handle(event: InputEvent) -> bool:
	if _market.overlay().is_active():
		# 인증 코드 칸에 글자 포커스가 있어도 B 는 작은 창 취소다(라우터는 글자 칸에서 Esc 를 넘긴다)
		if event.is_action_pressed(KeyBindings.CLOSE):
			_market.handle_escape()
			return true
		return false
	var focus := keeper.current_focus()
	var pad_key := str(focus.get_meta("pad_key", "")) if focus != null else ""
	if event.is_action_pressed(PadInput.CONFIRM):
		if pad_key.begins_with(ROW) and not keeper.guarded():
			_pending = pad_key.trim_prefix(ROW)
			_pending_until = keeper._now() + WAIT_MS
		return false
	if event.is_action_pressed(KeyBindings.CLOSE) and pad_key.begins_with("act"):
		var row := keeper.find_key(ROW + _browse.selected_id())
		if row != null:
			keeper.focus_to(row)
			return true
	return false


func _process(_delta: float) -> void:
	tick()


## 한 프레임. A 로 고른 줄의 상세가 그려졌으면 상세의 첫 칸으로 옮긴다. 테스트가 직접 부른다.
func tick() -> void:
	if _auto_first and PadInput.using_pad and _market.current_tab() == MarketScreen.Tab.BROWSE:
		var row := keeper.nearest(ROW, Vector2.ZERO, true)
		if row != null:
			_auto_first = false
			var focus := keeper.current_focus()
			if focus == null or focus == _browse.pad_search():
				keeper.focus_to(row)
	if _pending.is_empty() or not PadInput.using_pad:
		return
	if keeper._now() > _pending_until or _browse.selected_id() != _pending:
		_pending = ""
		return
	var target := keeper.nearest(action_key(_pending, ""), Vector2.ZERO)
	if target != null:
		_pending = ""
		keeper.focus_to(target)


func _on_overlay(shown: bool) -> void:
	if not PadInput.using_pad:
		return
	if shown:
		var focus := keeper.current_focus()
		if focus != null and not _market.overlay().is_ancestor_of(focus):
			_before = focus
		return
	if is_instance_valid(_before) and FocusKeeper.shown(_before) and _market.is_visible_in_tree():
		keeper.focus_to(_before)
	_before = null
