class_name MarketEntry
extends RefCounted

## 경매장 창 조립(item 235). 조립 지점(`boot.gd`)이 한 줄로 부른다.
##
## 창은 조립 지점 바로 아래(모든 화면 위)에 붙어 화면 전체를 덮는다. 경매인을 누르거나 그 팝오버의
## [경매장 열기] 를 누르면(`ActionPopover.market_requested`) 곁으로 간 뒤 연다(`MarketOpener`). 탐험 화면이
## 보일 때만 열 수 있고, 전투나 대화가 시작되면 닫는다. 소지품·기록·상태 모달(`others`)과는 겹쳐 열지 않는다.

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
	modal.opener = MarketOpener.new(modal, state, translator, sender)
	modal.opener.wire(main, others)
	(main.get_node("%ActionPopover") as ActionPopover).market_requested.connect(modal.opener.request)
