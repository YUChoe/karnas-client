class_name JournalEntry
extends RefCounted

## 기록(저널) 모달 조립(journal spec R8, design 7.2). 조립 지점(`boot.gd`)이 한 줄로 부른다.
##
## 모달은 소지품 모달처럼 탐험 화면 가운데 영역(MainArea) 맨 뒤 자식이다. 머리줄 [기록]
## 단추는 서버가 `journal` 기능을 알리고 첫 `quest_log` 를 받은 뒤에만 보인다. 전투가
## 시작되거나 대화가 새로 오면 닫는다.

const SCENE := preload("res://scenes/journal/journal.tscn")


static func build(
	main: MainScreen, state: GameStateStore, translator: TranslatorService, on_action: Callable
) -> JournalScreen:
	var modal := create(main)
	wire(modal, main, state, translator, on_action)
	return modal


## 가운데 영역 맨 뒤에 붙인다. 트리 밖에서 도는 테스트는 여기서 READY 를 보낸 뒤 `wire` 를 부른다.
static func create(main: MainScreen) -> JournalScreen:
	var modal: JournalScreen = SCENE.instantiate()
	main.get_node("%MainArea").add_child(modal)
	return modal


static func wire(
	modal: JournalScreen, main: MainScreen, state: GameStateStore,
	translator: TranslatorService, on_action: Callable
) -> void:
	var button := main.get_node("%JournalButton") as Button
	modal.bind(state, translator)
	modal.action_requested.connect(on_action)
	modal.open_changed.connect(main.on_overlay_changed)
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
