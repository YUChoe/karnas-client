class_name LookEntry
extends RefCounted

## 외형 화면 조립(spec.client.char-appearance design 3장). 조립 지점(`boot.gd`)이 한 줄로 부른다.
##
## - `player_state.look_confirmed` 거짓 → 만들기
## - 상태 화면 "외형 고치기"(`look_free` 참일 때만 보인다) → 무료 바꾸기
## - 대화 `input.kind = "look"`(재단사) → 비용 바꾸기. 대화가 다음 단계로 가면 닫는다
## - 바꾸기 취소 → 대화의 돌아가기 선택지(`npc.shop.choice.back`)를 고른다
##
## 화면은 조립 지점 바로 아래(모든 화면 위)에 붙고 탐험 화면이 보일 때만 보인다.

const INPUT_KIND := "look"
const BACK_KEY := "npc.shop.choice.back"


static func build(
	root: Node, main: MainScreen, status: StatusScreen, state: GameStateStore,
	translator: TranslatorService, sender: ActionSender, show_main: Callable
) -> LookModal:
	var modal := LookModal.new()
	modal.name = "LookModal"
	root.add_child(modal)
	modal.bind(state, translator, sender)
	state.player_changed.connect(func() -> void: on_player_changed(modal, state))
	state.dialogue_changed.connect(func() -> void: on_dialogue_changed(modal, state))
	main.visibility_changed.connect(func() -> void: modal.set_gate(main.is_visible_in_tree()))
	modal.back_requested.connect(func() -> void: choose_back(main, state))
	status.look_requested.connect(func() -> void:
		show_main.call()
		modal.open_change(state.player.get("look"), LookEdit.Mode.FREE))
	# 게임패드(4단계): 처음 포커스는 고르는 줄의 첫 단추(체형), LB·RB 로 머리·몸·초상화 탭을 넘긴다
	var keeper := FocusKeeper.attach(modal, func() -> Control: return LookEntry.first_choice(modal),
		func() -> String: return translator.t("ui.pad.hint.look"))
	keeper.on(PadInput.NEXT, func() -> void: LookEntry.pad_tab(modal, keeper, 1))
	keeper.on(PadInput.PREV, func() -> void: LookEntry.pad_tab(modal, keeper, -1))
	return modal


## 고르는 줄(`LookRows`)이나 초상화 칸(`LookPortraits`)의 보이는 첫 단추. 없으면 null.
static func first_choice(modal: LookModal) -> Control:
	for node: Node in modal.find_children("*", "", true, false):
		if node is LookRows or node is LookPortraits:
			for found: Node in node.find_children("*", "Button", true, false):
				var button: Button = found
				if FocusKeeper.shown(button):
					return button
	return null


## LB·RB: 바꾸기 화면의 탭(머리·몸·초상화)을 넘기고 그 탭 단추에 포커스를 둔다.
static func pad_tab(modal: LookModal, keeper: FocusKeeper, step: int) -> void:
	var tabs: Array[Button] = []
	for found: Node in modal.find_children("LookTab_*", "Button", true, false):
		var button: Button = found
		if FocusKeeper.shown(button):
			tabs.append(button)
	if tabs.is_empty():
		return
	var at := 0
	for i: int in tabs.size():
		if tabs[i].button_pressed:
			at = i
	var next := tabs[posmod(at + step, tabs.size())]
	next.pressed.emit()
	keeper.focus_to(next)


static func on_player_changed(modal: LookModal, state: GameStateStore) -> void:
	if state.player.is_empty():
		modal.close()
		return
	modal.on_player_changed()
	# 외형 적재 전 서버면 필드가 없다. 그때는 묻지 않는다
	if state.player.has("look_confirmed") and not Protocol.as_bool(state.player.get("look_confirmed")) \
			and not modal.is_active():
		modal.open_create(state.player.get("look"))


static func on_dialogue_changed(modal: LookModal, state: GameStateStore) -> void:
	var request := Protocol.as_dict(state.dialogue.get("input"))
	if Protocol.as_string(request.get("kind")) == INPUT_KIND:
		var silver := Protocol.as_int(Protocol.as_dict(request.get("cost_per_item")).get("silver"))
		if modal.mode() != LookEdit.Mode.NPC:
			modal.open_change(state.player.get("look"), LookEdit.Mode.NPC, silver)
	elif modal.mode() == LookEdit.Mode.NPC:
		modal.close()


## 대화의 돌아가기 선택지. 없으면 첫 선택지다
static func choose_back(main: MainScreen, state: GameStateStore) -> void:
	var dialogue: DialogueModal = main.get_node_or_null("%DialogueModal")
	var choices := Protocol.as_array(state.dialogue.get("choices"))
	if dialogue == null or choices.is_empty():
		return
	var number := 1
	for i: int in choices.size():
		var text := Protocol.as_dict(Protocol.as_dict(choices[i]).get("text"))
		if Protocol.as_string(text.get("key")) == BACK_KEY:
			number = i + 1
	dialogue.choose(number)
