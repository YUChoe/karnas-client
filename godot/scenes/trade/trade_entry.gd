class_name TradeEntry
extends RefCounted

## 거래 창 조립(item 322). 조립 지점(`boot.gd`)이 한 줄로 부른다.
##
## 창은 조립 지점 바로 아래(모든 화면 위)에 붙어 화면 전체를 덮는다. 상인의 행동 단추 [거래] 로만 연다
## (`ActionPopover.trade_requested`). 여닫는 규칙은 경매장과 같다(`NpcWindowOpener.wire`).

const SCENE := preload("res://scenes/trade/trade.tscn")


static func build(
	root: Node, main: MainScreen, state: GameStateStore, translator: TranslatorService,
	sender: ActionSender, others: Array[Control], on_notice: Callable
) -> TradeScreen:
	var modal := create(root)
	wire(modal, main, state, translator, sender, others, on_notice)
	return modal


## 조립 지점 아래에 붙인다. 트리 밖에서 도는 시험은 여기서 READY 를 보낸 뒤 `wire` 를 부른다.
static func create(root: Node) -> TradeScreen:
	var modal: TradeScreen = SCENE.instantiate()
	root.add_child(modal)
	return modal


static func wire(
	modal: TradeScreen, main: MainScreen, state: GameStateStore, translator: TranslatorService,
	sender: ActionSender, others: Array[Control], on_notice: Callable
) -> void:
	modal.bind(state, translator, sender)
	TradePad.attach(modal, translator)
	modal.notice_requested.connect(on_notice)
	modal.opener = TradeOpener.new(modal, state, translator, sender)
	modal.opener.wire(main, others)
	(main.get_node("%ActionPopover") as ActionPopover).trade_requested.connect(modal.opener.request)
