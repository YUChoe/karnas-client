class_name OfferEntry
extends RefCounted

## 재물 바치기 모달 조립(item 173 C2). 조립 지점(`boot.gd`)이 한 줄로 부른다.
##
## 모달은 소지품·기록 모달처럼 탐험 화면 가운데 영역(MainArea) 맨 뒤 자식이다. 제단 팝오버의
## [재물 바치기](`MainScreen.offer_requested`)가 연다. 다른 모달(`others`)과 겹쳐 열지 않는다.
## 전투가 시작되거나 대화가 새로 오면 닫는다.

const SCENE := preload("res://scenes/offer/offer.tscn")


static func build(
	main: MainScreen, state: GameStateStore, translator: TranslatorService, sender: ActionSender,
	others: Array[Control]
) -> OfferScreen:
	var modal := create(main)
	wire(modal, main, state, translator, sender, others)
	return modal


## 가운데 영역 맨 뒤에 붙인다. 트리 밖에서 도는 테스트는 여기서 READY 를 보낸 뒤 `wire` 를 부른다.
static func create(main: MainScreen) -> OfferScreen:
	var modal: OfferScreen = SCENE.instantiate()
	main.get_node("%MainArea").add_child(modal)
	return modal


## `others` 는 `open_changed(open)` 신호와 `close()` 가 있는 모달(소지품, 기록)이다.
static func wire(
	modal: OfferScreen, main: MainScreen, state: GameStateStore, translator: TranslatorService,
	sender: ActionSender, others: Array[Control]
) -> void:
	modal.bind(state, translator, sender)
	FocusKeeper.attach(modal, modal.pad_first, modal.pad_hint)  # 게임패드(3단계)
	modal.open_changed.connect(main.on_overlay_changed)
	main.offer_requested.connect(modal.open_for)
	for node: Control in others:
		modal.open_changed.connect(func(open: bool) -> void:
			if open:
				node.call("close"))
		node.connect("open_changed", func(open: bool) -> void:
			if open:
				modal.close())
	state.combat_changed.connect(func() -> void:
		if not state.combat.is_empty() and not Protocol.as_bool(state.combat.get("is_over")):
			modal.close())
	state.dialogue_changed.connect(func() -> void:
		if not state.dialogue.is_empty():
			modal.close())
