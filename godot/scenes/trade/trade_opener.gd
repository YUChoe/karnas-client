class_name TradeOpener
extends NpcWindowOpener

## 상인의 [거래] 를 누른 뒤 거래 창이 열리기까지. `TradeEntry` 가 잇고 창(`TradeScreen.opener`)이 들고 있다.


func _init(modal: TradeScreen, state: GameStateStore, translator: TranslatorService, sender: ActionSender) -> void:
	super(TradeRules.VERB_OPEN, modal, state.trade.state_changed, state, translator, sender)


func _answer() -> Dictionary:
	return _state.trade.state
