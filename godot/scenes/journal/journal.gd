class_name JournalScreen
extends Control

## 기록(저널) 모달(journal spec R8, design 7.1). 상태 모달처럼 게임 화면 전체(아래 채팅 줄 포함)를
## 막으로 덮고 돌 판 창을 가운데에 띄운다(`StatusScreen` 과 같은 크기 규칙, item 203).
##
## 탭은 진행 중·끝난 일·대화 셋이다. 항목은 제목(줄 끝에 게임 날짜), 요약, 단계 문구다. 문장은
## 서버 quest 묶음의 번역 키로만 그리고, 상태는 `quest_log` 값으로만 정한다(`JournalModel`).
## 머리줄 [기록]·`J` 로 열고 닫으며 `Esc`·[닫기] 로도 닫는다(`JournalEntry`). 열려 있는 동안 키는
## 뒤 화면으로 보내지 않고, 상태(C)·소지품(I)만 넘겨 그 창이 열리면 이 창이 닫힌다.

## 열리거나 닫혔다. 탐험 화면이 뒤 화면의 키 입력을 막고 푼다
signal open_changed(open: bool)
signal action_requested(verb: String, target_id: String, params: Dictionary)

const TITLE_COLOR := Color(0.83, 0.66, 0.29)
const FAILED_COLOR := Color(0.72, 0.42, 0.36)
const MUTED_COLOR := Color(0.62, 0.6, 0.56)
## 단계 문구 앞 표식. 문장이 아니라 번역하지 않는다
const STAGE_MARK := "▸ "

@onready var _frame: PanelContainer = %Frame
@onready var _title: Label = %JournalTitle
@onready var _close: Button = %JournalClose
@onready var _list: VBoxContainer = %EntryList
@onready var _empty: Label = %JournalEmpty

var _state: GameStateStore = null
var _translator: TranslatorService = null
var _tab := JournalModel.TAB_ACTIVE
## 탭 이름 → 버튼
var _tab_buttons: Dictionary = {}
## 대화 탭 본문. 퀘스트 목록(`EntryScroll`) 대신 보인다
var _dialogue: DialogueLogView = null
## 탐험 화면이 보이는가. 거짓이면 열 수 없고 열려 있던 것도 닫는다
var _gate := false


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	resized.connect(_fit)
	_fit()
	_close.pressed.connect(close)
	_tab_buttons = {
		JournalModel.TAB_ACTIVE: %ActiveTab as Button,
		JournalModel.TAB_DONE: %DoneTab as Button,
		JournalModel.TAB_DIALOGUE: %DialogueTab as Button,
	}
	_dialogue = DialogueLogView.new()
	_dialogue.visible = false
	_list.get_parent().get_parent().add_child(_dialogue)
	_dialogue.request_made.connect(
		func(params: Dictionary) -> void:
			action_requested.emit(DialogueLogModel.VERB_REQUEST, "", params))
	var group := ButtonGroup.new()
	for tab: String in _tab_buttons:
		var button: Button = _tab_buttons[tab]
		button.button_group = group
		button.pressed.connect(select_tab.bind(tab))


func bind(state: GameStateStore, translator: TranslatorService) -> void:
	_state = state
	_translator = translator
	_state.quest_log_changed.connect(_refresh)
	_state.dialogue_log_changed.connect(_dialogue.refresh)
	_dialogue.bind(_state.dialogue_log, translator)
	_state.event_received.connect(_on_event)
	_translator.locale_changed.connect(func(_locale: String) -> void: apply_texts())
	apply_texts()


func apply_texts() -> void:
	if _translator == null:
		return
	_title.text = _translator.t("ui.journal.title").to_upper()
	_close.text = _translator.t("ui.journal.close")
	for tab: String in _tab_buttons:
		var button: Button = _tab_buttons[tab]
		button.text = _translator.t("ui.journal.tab.%s" % tab)
	_dialogue.refresh()
	_refresh()


func is_open() -> bool:
	return visible


## 열 때 최신 목록을 요청한다. 이미 열려 있으면 그대로 둔다.
func open() -> void:
	if visible or not _gate:
		return
	visible = true
	_fit()
	open_changed.emit(true)
	request()
	if _tab == JournalModel.TAB_DIALOGUE:
		_dialogue.open()


func close() -> void:
	if not visible:
		return
	visible = false
	open_changed.emit(false)


func toggle() -> void:
	if visible:
		close()
	else:
		open()


## Esc. 열려 있으면 닫는다.
func handle_escape() -> bool:
	if not visible:
		return false
	close()
	return true


func request() -> void:
	action_requested.emit(JournalModel.VERB_REQUEST, "", {})


## 게임 화면에 들어올 때 한 번. 기능을 알린 서버에만 묻는다. 첫 `quest_log` 가 와야 진입점이 보인다.
func prime() -> void:
	if _state != null and _state.has_feature(Protocol.FEATURE_JOURNAL):
		request()


func current_tab() -> String:
	return _tab


func select_tab(tab: String) -> void:
	if tab == JournalModel.TAB_DIALOGUE and not _dialogue_enabled():
		tab = JournalModel.TAB_ACTIVE
	var entering := tab == JournalModel.TAB_DIALOGUE and _tab != tab
	_tab = tab
	# `set_pressed_no_signal` 은 ButtonGroup 의 다른 버튼을 풀지 않는다. 탭마다 맞춘다
	for name: String in _tab_buttons:
		var button: Button = _tab_buttons[name]
		button.set_pressed_no_signal(name == tab)
	_refresh()
	if entering and visible:
		_dialogue.open()


## 서버가 대화 기록 기능을 알렸는가. 상태 저장소가 없는 시험에서는 켠다
func _dialogue_enabled() -> bool:
	return _state == null or JournalModel.dialogue_available(_state)


## 시작·완료 알림은 로그에 남는다(`EventLog`). 열려 있으면 목록을 다시 받는다(R8.7).
func _on_event(event: Dictionary) -> void:
	if visible and JournalModel.is_notice(event):
		request()


## `J` 로 열고 닫는다. 진입점이 켜졌을 때만 연다. 열려 있는 동안 상태(C)·소지품(I) 키만 아래로
## 넘기고 나머지 키는 뒤 화면으로 보내지 않는다. 문자 입력 중에는 받지 않는다.
func _unhandled_key_input(event: InputEvent) -> void:
	if not _gate or KeyBindings.is_typing(get_viewport()):
		return
	if event.is_action_pressed(KeyBindings.TOGGLE_JOURNAL):
		if not visible and (_state == null or not JournalModel.available(_state)):
			return
		toggle()
	elif not visible or event.is_action_pressed(KeyBindings.TOGGLE_STATUS) \
			or event.is_action_pressed(KeyBindings.TOGGLE_INVENTORY):
		return
	elif event.is_action_pressed(KeyBindings.CLOSE):
		close()
	if is_inside_tree():
		get_viewport().set_input_as_handled()


## 탐험 화면이 보이는 동안만 열 수 있다. 가려지면 닫는다.
func set_gate(open: bool) -> void:
	_gate = open
	if not open:
		close()


## 창을 화면 가운데에 둔다. 크기는 상태 모달과 같다(화면의 94% 와 최대 크기 중 작은 쪽).
func _fit() -> void:
	if _frame == null:
		return
	_frame.size = Vector2(
		minf(size.x * StatusScreen.FILL, StatusScreen.MAX_SIZE.x),
		minf(size.y * StatusScreen.FILL, StatusScreen.MAX_SIZE.y))
	_frame.position = ((size - _frame.size) / 2.0).floor()


func _refresh() -> void:
	if _state == null or _translator == null:
		return
	# 옛 서버에서는 대화 탭을 숨기고, 보고 있던 탭이면 진행 중으로 돌아간다
	var dialogue_on := _dialogue_enabled()
	var dialogue_button: Button = _tab_buttons[JournalModel.TAB_DIALOGUE]
	dialogue_button.visible = dialogue_on
	if _tab == JournalModel.TAB_DIALOGUE and not dialogue_on:
		select_tab(JournalModel.TAB_ACTIVE)
		return
	var in_dialogue := _tab == JournalModel.TAB_DIALOGUE
	_list.get_parent_control().visible = not in_dialogue
	_dialogue.visible = in_dialogue
	if in_dialogue:
		return
	for child: Node in _list.get_children():
		if child != _empty:
			_list.remove_child(child)
			child.queue_free()
	var items := JournalModel.entries(_state.quests, _tab)
	_empty.text = _translator.t("ui.journal.empty.%s" % _tab)
	_empty.visible = items.is_empty()
	for entry: Dictionary in items:
		_list.add_child(_build_entry(entry))


func _build_entry(entry: Dictionary) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	var title := _label(_translator.text_of(entry.get("title")), TITLE_COLOR, false)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head.add_child(title)
	if JournalModel.is_failed(entry):
		head.add_child(_label(_translator.t("ui.journal.failed"), FAILED_COLOR, false))
	var day := JournalModel.day_of(entry)
	if day >= 0:
		head.add_child(_label(_translator.t("ui.journal.day", {"n": day}), MUTED_COLOR, false))
	box.add_child(head)

	var summary := _translator.text_of(entry.get("summary"))
	if not summary.is_empty():
		box.add_child(_label(summary))

	# 번역하지 못한 단계 키는 키 문자열 대신 줄을 그리지 않는다(R2.5)
	var stage := JournalModel.stage_text(entry)
	var stage_key := Protocol.as_string(stage.get("key"))
	if not stage_key.is_empty() and _translator.has_key(stage_key):
		box.add_child(_label(STAGE_MARK + _translator.render(stage), MUTED_COLOR))
	return box


## 머리 줄(제목·꼬리표·날짜)은 줄바꿈을 끈다. 켜면 HBox 안에서 폭이 0 으로 줄어 한 글자씩 세로로 선다
func _label(text: String, color: Variant = null, wrap: bool = true) -> Label:
	var label := Label.new()
	label.text = text
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if color is Color:
		label.add_theme_color_override("font_color", color)
	return label
