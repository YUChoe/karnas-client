class_name InventoryEntry
extends RefCounted

## 소지품 모달 조립(item 114). 조립 지점(`boot.gd`)이 한 줄로 부른다.
##
## 모달은 탐험 화면의 가운데 영역(MainArea) 맨 뒤 자식이라 대화 모달 위에 뜨고 HUD·로그·
## 말하기 줄은 가리지 않는다. 머리줄 [인벤토리] 는 열고 닫는다. 화면이었을 때처럼 전투가
## 시작되거나 대화가 새로 오면 닫는다(그때 소지품 화면은 탐험·전투 화면으로 밀려났다).

const SCENE := preload("res://scenes/inventory/inventory.tscn")


static func build(
	main: MainScreen, state: GameStateStore, translator: TranslatorService,
	on_action: Callable, on_notice: Callable
) -> InventoryScreen:
	var modal := create(main)
	wire(modal, main, state, translator, on_action, on_notice)
	return modal


## 가운데 영역 맨 뒤에 붙인다. 트리 밖에서 도는 테스트는 여기서 READY 를 보낸 뒤 `wire` 를 부른다.
static func create(main: MainScreen) -> InventoryScreen:
	var modal: InventoryScreen = SCENE.instantiate()
	main.get_node("%MainArea").add_child(modal)
	return modal


static func wire(
	modal: InventoryScreen, main: MainScreen, state: GameStateStore,
	translator: TranslatorService, on_action: Callable, on_notice: Callable
) -> void:
	modal.bind(state, translator)
	InventoryPad.attach(modal)  # 게임패드(3단계)
	modal.action_requested.connect(on_action)
	modal.notice_requested.connect(on_notice)
	modal.open_changed.connect(main.on_overlay_changed)
	main.inventory_requested.connect(modal.toggle)
	# 앞 계정이 열어 둔 컨테이너의 내용이 다른 계정 화면에 남지 않게 닫는다
	state.account_changed.connect(modal.close)
	state.combat_changed.connect(func() -> void:
		if not state.combat.is_empty() and not Protocol.as_bool(state.combat.get("is_over")):
			modal.close())
	state.dialogue_changed.connect(func() -> void:
		if not state.dialogue.is_empty():
			modal.close())
