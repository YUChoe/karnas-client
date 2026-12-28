class_name MarketEntry
extends RefCounted

## 경매장 창 조립(item 235). 조립 지점(`boot.gd`)이 한 줄로 부른다.
##
## 창은 조립 지점 바로 아래(모든 화면 위)에 붙어 화면 전체를 덮는다. 경매인 NPC 팝오버의
## [경매장 열기](`MainScreen.market_requested`)로 연다. 탐험 화면이 보일 때만 열 수 있고, 전투나
## 대화가 시작되면 닫는다. 소지품·기록·상태 모달(`others`)과는 겹쳐 열지 않는다.

const SCENE := preload("res://scenes/market/market.tscn")


static func build(
	root: Node, main: MainScreen, state: GameStateStore, translator: TranslatorService,
	sender: ActionSender, others: Array[Control], on_notice: Callable
) -> MarketScreen:
	var modal := create(root)
	wire(modal, main, state, translator, sender, others, on_notice)
	return modal


## 조립 지점 아래에 붙인다. 트리 밖에서 도는 시험은 여기서 READY 를 보낸 뒤 `wire` 를 부른다.
static func create(root: Node) -> MarketScreen:
	var modal: MarketScreen = SCENE.instantiate()
	root.add_child(modal)
	return modal


## `others` 는 `open_changed(open)` 신호와 `close()` 가 있는 모달(소지품, 기록, 상태)이다.
static func wire(
	modal: MarketScreen, main: MainScreen, state: GameStateStore, translator: TranslatorService,
	sender: ActionSender, others: Array[Control], on_notice: Callable
) -> void:
	modal.bind(state, translator, sender)
	MarketPad.attach(modal, translator)  # 게임패드(5단계)
	modal.notice_requested.connect(on_notice)
	var popover: ActionPopover = main.get_node("%ActionPopover")
	popover.market_requested.connect(func(npc_id: String) -> void:
		var npc := Protocol.as_dict(state.entities.get(npc_id))
		modal.open(npc_id, translator.pick(npc.get("name"))))
	modal.open_changed.connect(func(open: bool) -> void:
		main.on_overlay_changed(open)
		if open:
			for node: Control in others:
				node.call("close"))
	for node: Control in others:
		node.connect("open_changed", func(open: bool) -> void:
			if open:
				modal.close())
	main.visibility_changed.connect(func() -> void: modal.set_gate(main.is_visible_in_tree()))
	state.combat_changed.connect(func() -> void:
		if not state.combat.is_empty() and not Protocol.as_bool(state.combat.get("is_over")):
			modal.close())
	state.dialogue_changed.connect(func() -> void:
		if not state.dialogue.is_empty():
			modal.close())
