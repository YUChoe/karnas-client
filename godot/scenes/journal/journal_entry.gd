class_name JournalEntry
extends RefCounted

## 기록(저널) 모달 조립(journal spec R8, design 7.2). 조립 지점(`boot.gd`)이 한 줄로 부른다.
##
## 모달은 상태 모달처럼 화면이 아니라 모든 화면 위 모달이다. 조립 지점이 준 루트(boot)의 자식이라
## 아래 채팅 줄까지 덮는다. 머리줄 [기록] 단추는 서버가 `journal` 기능을 알리고 첫 `quest_log` 를
## 받은 뒤에만 보인다. 전투가 시작되거나 대화가 새로 오면 닫는다.

const SCENE := preload("res://scenes/journal/journal.tscn")


static func build(
	root: Node, main: MainScreen, state: GameStateStore, translator: TranslatorService,
	on_action: Callable
) -> JournalScreen:
	var modal := create(root)
	wire(modal, main, state, translator, on_action)
	return modal


## 루트에 붙인다. 트리 밖에서 도는 테스트는 여기서 READY 를 보낸 뒤 `wire` 를 부른다.
static func create(root: Node) -> JournalScreen:
	var modal: JournalScreen = SCENE.instantiate()
	root.add_child(modal)
	return modal


static func wire(
	modal: JournalScreen, main: MainScreen, state: GameStateStore,
	translator: TranslatorService, on_action: Callable
) -> void:
	var button := main.get_node("%JournalButton") as Button
	modal.bind(state, translator)
	modal.action_requested.connect(on_action)
	modal.open_changed.connect(func(open: bool) -> void:
		main.journal_open = open
		main.on_overlay_changed(open))
	main.visibility_changed.connect(func() -> void: modal.set_gate(main.is_visible_in_tree()))
	button.pressed.connect(modal.toggle)

	var apply_text := func() -> void: button.text = translator.t("ui.journal.open")
	translator.locale_changed.connect(func(_locale: String) -> void: apply_text.call())
	apply_text.call()

	var refresh_entry := func() -> void:
		button.visible = JournalModel.available(state)
		if not button.visible:
			modal.close()
	state.quest_log_changed.connect(refresh_entry)
	refresh_entry.call()

	state.combat_changed.connect(func() -> void:
		if not state.combat.is_empty() and not Protocol.as_bool(state.combat.get("is_over")):
			modal.close())
	state.dialogue_changed.connect(func() -> void:
		if not state.dialogue.is_empty():
			modal.close())
	# 게임패드(4단계): 처음 포커스는 지금 탭, LB·RB 로 탭을 넘긴다. 글은 오른쪽 스틱으로 굴린다
	var keeper := FocusKeeper.attach(modal.get_node("%Frame") as Control,
		func() -> Control: return JournalEntry.tab_buttons(modal)[JournalEntry.tab_index(modal)],
		func() -> String: return translator.t("ui.pad.hint.journal"))
	keeper.on(PadInput.NEXT, func() -> void: JournalEntry.pad_tab(modal, keeper, 1))
	keeper.on(PadInput.PREV, func() -> void: JournalEntry.pad_tab(modal, keeper, -1))


## 보이는 탭 버튼(진행 중, 끝난 일, 대화 순).
static func tab_buttons(modal: JournalScreen) -> Array[Button]:
	var out: Array[Button] = []
	for node_name: String in ["%ActiveTab", "%DoneTab", "%DialogueTab"]:
		var button := modal.get_node(node_name) as Button
		if button.visible:
			out.append(button)
	return out


## 지금 눌린 탭의 자리. 없으면 0.
static func tab_index(modal: JournalScreen) -> int:
	var tabs := tab_buttons(modal)
	for i: int in tabs.size():
		if tabs[i].button_pressed:
			return i
	return 0


## LB·RB: 탭을 하나 넘기고 그 탭 버튼에 포커스를 둔다.
static func pad_tab(modal: JournalScreen, keeper: FocusKeeper, step: int) -> void:
	var tabs := tab_buttons(modal)
	if tabs.is_empty():
		return
	var next := tabs[posmod(tab_index(modal) + step, tabs.size())]
	next.pressed.emit()
	keeper.focus_to(tabs[tab_index(modal)])
