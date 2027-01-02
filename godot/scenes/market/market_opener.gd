class_name MarketOpener
extends NpcWindowOpener

## 경매인을 누른 뒤 경매장 창이 열리기까지. `MarketEntry` 가 잇고 창(`MarketScreen.opener`)이 들고 있다.


func _init(modal: MarketScreen, state: GameStateStore, translator: TranslatorService, sender: ActionSender) -> void:
	super(MarketRules.VERB_OPEN, modal, state.market.state_changed, state, translator, sender)


func _answer() -> Dictionary:
	return _state.market.state
