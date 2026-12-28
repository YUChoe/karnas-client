class_name ShopEntry
extends RefCounted

## 치장 상점 화면 조립(서버 wallet tasks W2.5). 조립 지점(`boot.gd`)이 한 줄로 부른다.
##
## 탐험 화면의 상점 버튼으로 열고, 닫으면 탐험 화면으로 돌아간다. 상점 행동은 다른 화면과
## 같은 송신 경로(`on_action`)로 보내고, 지갑 거절(`COST_CHANGED` 등)은 상점이 받아 다시
## 확인받는다.

const SCENE := preload("res://scenes/shop/shop.tscn")


static func build(
	parent: Node, state: GameStateStore, translator: TranslatorService, config: ClientConfig,
	dispatcher: Dispatcher, main: MainScreen, router: ScreenRouter, on_closed: Callable,
	on_action: Callable
) -> void:
	var shop: ShopScreen = SCENE.instantiate()
	parent.add_child(shop)
	shop.visible = false
	shop.bind(state, translator, config)
	shop.closed.connect(on_closed)
	shop.action_requested.connect(on_action)
	dispatcher.action_rejected.connect(shop.on_rejected)
	main.shop_requested.connect(func() -> void:
		router.show_only(shop)
		shop.on_opened())
	router.add(shop, on_closed)
	# 게임패드(4단계): 구매·유료 바꾸기는 지금 확인 창을 그대로 쓴다(처음 포커스 [취소], `PadDialogs`).
	# 전투·대화·끊김으로 상점이 가려지면 FocusKeeper 가 그 확인 창을 누르지 않고 닫는다
	FocusKeeper.attach(shop, shop.pad_first, func() -> String: return translator.t("ui.pad.hint.shop"))
