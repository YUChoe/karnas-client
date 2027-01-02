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
	on_action: Callable, inventory: InventoryScreen, journal: JournalScreen,
	config: ClientConfig
) -> StatusScreen:
	var modal := create(root)
	wire(modal, main, state, translator, on_action, inventory, journal, config)
	return modal


## 조립 지점 아래에 붙인다. 트리 밖에서 도는 시험은 여기서 READY 를 보낸 뒤 `wire` 를 부른다.
static func create(root: Node) -> StatusScreen:
	var modal: StatusScreen = SCENE.instantiate()
	root.add_child(modal)
	return modal


static func wire(
	modal: StatusScreen, main: MainScreen, state: GameStateStore, translator: TranslatorService,
	on_action: Callable, inventory: InventoryScreen, journal: JournalScreen,
	config: ClientConfig = ClientConfig.new()
) -> void:
	modal.bind(state, translator)
	modal.action_requested.connect(on_action)
	var cosmetics: StatusCosmetics = modal.get_node("%Cosmetics")
	cosmetics.bind(state, translator, config)
	cosmetics.action_requested.connect(on_action)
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
	# 게임패드(4단계): 처음 포커스는 누를 수 있는 첫 흡수 버튼, 없으면 [닫기]. 글은 오른쪽 스틱으로 굴린다
	var stats := modal.get_node("%StatRows")
	var close := modal.get_node("%StatusClose") as Control
	var first := func() -> Control:
		for child: Node in stats.get_children():
			if child is Button and (child as Button).visible and not (child as Button).disabled:
				return child as Control
		return close
	FocusKeeper.attach(modal.get_node("%Frame") as Control, first,
		func() -> String: return translator.t("ui.pad.hint.status"))
