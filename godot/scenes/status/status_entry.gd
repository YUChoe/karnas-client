class_name StatusEntry
extends RefCounted

## 상태 모달 조립(item 203). 조립 지점(`boot.gd`)이 한 줄로 부른다.
##
## 모달은 조립 지점 바로 아래(모든 화면 위)에 붙어 화면 전체를 덮는다. 탐험 화면이 보일 때만 열 수 있다.
## 전투 화면은 탐험 화면이 가려지므로 열 수 없고, 전투나 대화가 시작되면 열려 있던 것도 닫는다.
## 전투 차례 제한 시간이 흐르는 동안 창이 전투 화면을 가리는 일이 없게 하려는 것이다.
## 소지품·기록 모달과는 겹쳐 열지 않는다(하나를 열면 다른 하나가 닫힌다).

const SCENE := preload("res://scenes/status/status.tscn")


## 머리줄 [상태] 단추와 `C` 로 연다.
static func build(
	root: Node, main: MainScreen, state: GameStateStore, translator: TranslatorService,
	on_action: Callable, inventory: InventoryScreen, journal: JournalScreen
) -> StatusScreen:
	var modal := create(root)
	wire(modal, main, state, translator, on_action, inventory, journal)
	return modal


## 조립 지점 아래에 붙인다. 트리 밖에서 도는 시험은 여기서 READY 를 보낸 뒤 `wire` 를 부른다.
static func create(root: Node) -> StatusScreen:
	var modal: StatusScreen = SCENE.instantiate()
	root.add_child(modal)
	return modal


static func wire(
	modal: StatusScreen, main: MainScreen, state: GameStateStore, translator: TranslatorService,
	on_action: Callable, inventory: InventoryScreen, journal: JournalScreen
) -> void:
	modal.bind(state, translator)
	modal.action_requested.connect(on_action)
	main.status_requested.connect(modal.open)
	modal.open_changed.connect(func(open: bool) -> void:
		main.status_open = open
		main.on_overlay_changed(open)
		if open:
			inventory.close()
			journal.close())
	inventory.open_changed.connect(func(open: bool) -> void: if open: modal.close())
	journal.open_changed.connect(func(open: bool) -> void: if open: modal.close())
	main.visibility_changed.connect(func() -> void: modal.set_gate(main.is_visible_in_tree()))
	state.combat_changed.connect(func() -> void:
		if not state.combat.is_empty() and not Protocol.as_bool(state.combat.get("is_over")):
			modal.close())
	state.dialogue_changed.connect(func() -> void:
		if not state.dialogue.is_empty():
			modal.close())
