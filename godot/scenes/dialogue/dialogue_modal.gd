class_name DialogueModal
extends Control

## 대화 모달(UI/UX design "대화 모달", tasks 3.3·3.6).
##
## MainArea 를 반투명 막으로 덮고 가운데에 폭 70%·높이 80% 창을 띄운다. 뒤의 탐험
## 화면, HUD, 로그는 남는다. 막이 마우스 입력을 받아 뒤의 아이소·목록 패널·미니맵은
## 누를 수 없다. 키 입력은 탐험 화면이 `is_open` 을 보고 막는다.
##
## `choices[].index` 는 대화 인스턴스 안에서만 유효한 로컬 번호다. uuid 규약의
## 예외이며 선택지가 엔티티가 아니라 대화 트리의 분기이기 때문이다. 그 번호를
## `dialogue_choice` 의 `params.choice` 로 되돌려 보낸다. 숫자키는 화면 순번이다.

## 열리거나 닫혔다
signal open_changed(open: bool)
## 대화가 끝났다. 기록을 로그 "대화" 탭에 옮긴다
signal transcript_closed(lines: Array[Dictionary], speaker: Variant)

const VERB_CHOICE := "dialogue_choice"
const VERB_END := "dialogue_end"

@onready var _speaker: Label = %SpeakerLabel
@onready var _vitals: Label = %VitalsLabel
@onready var _end: Button = %DialogueEnd
@onready var _lines: RichTextLabel = %DialogueLines
@onready var _no_choices: Label = %NoChoices
@onready var _choices: VBoxContainer = %ChoiceButtons

var _state: GameStateStore = null
var _translator: TranslatorService = null
var _sender: ActionSender = null
var _transcript := DialogueTranscript.new()
## 선택을 보낸 요청. 그 거절·무응답이면 선택지를 되살린다
var _choice_seq := 0
## Esc 를 한 번 눌러 끝내기를 확인하는 중
var _confirming_end := false


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_end.pressed.connect(_send_end)


func bind(state: GameStateStore, translator: TranslatorService, sender: ActionSender) -> void:
	_state = state
	_translator = translator
	_sender = sender
	_state.dialogue_changed.connect(_on_dialogue_changed)
	_state.player_changed.connect(_render_vitals)
	_translator.locale_changed.connect(func(_locale: String) -> void: _render())
	if _sender != null:
		_sender.request_rejected.connect(_on_request_rejected)
		_sender.request_timed_out.connect(_on_request_timed_out)


func transcript() -> DialogueTranscript:
	return _transcript


func is_open() -> bool:
	return visible


## 화면 순번(1부터)의 선택지를 고른다. 고를 수 없으면 아무것도 보내지 않는다.
func choose(number: int) -> void:
	var index := _transcript.choose(number)
	if index < 0:
		return
	_confirming_end = false
	_choice_seq = _sender.send_action(VERB_CHOICE, "", {"choice": index}) if _sender != null else 0
	if _sender != null and _choice_seq == 0:
		_transcript.reject(null)
	_render()


## Esc. 처음엔 끝내기 버튼을 확인 상태로 두고, 한 번 더 누르면 끝낸다.
func handle_escape() -> bool:
	if not visible:
		return false
	if _confirming_end:
		_send_end()
	else:
		_confirming_end = true
		if _end.is_inside_tree():
			_end.grab_focus()
		_render_end()
	return true


func _send_end() -> void:
	_confirming_end = false
	_render_end()
	if _sender != null:
		_sender.send_action(VERB_END)


func _on_dialogue_changed() -> void:
	var finished := _transcript.apply(_state.dialogue)
	if not finished.is_empty():
		transcript_closed.emit(finished, _transcript.speaker)
	var open := _transcript.is_open()
	if not open:
		_confirming_end = false
	_choice_seq = 0
	_render()
	if open != visible:
		visible = open
		open_changed.emit(open)


func _on_request_rejected(seq: int, payload: Dictionary) -> void:
	if seq == 0 or seq != _choice_seq:
		return
	_choice_seq = 0
	var notice := RejectionPolicy.notice_message(payload)
	if _transcript.reject(notice if not notice.is_empty() else null):
		_render()


func _on_request_timed_out(seq: int, _label: String) -> void:
	if seq == 0 or seq != _choice_seq:
		return
	_choice_seq = 0
	if _transcript.reject({"key": "ui.notice.request_timeout", "params": {"label": VERB_CHOICE}}):
		_render()


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or KeyBindings.is_typing(get_viewport()):
		return
	var number := KeyBindings.choice_number(event)
	if number > 0:
		choose(number)
		get_viewport().set_input_as_handled()


func _render() -> void:
	if _translator == null:
		return
	_speaker.text = _translator.pick(_transcript.speaker)
	_render_vitals()
	_render_end()

	_lines.clear()
	var texts: Array[String] = []
	for line: Dictionary in _transcript.lines:
		texts.append(line_text(line, _transcript.speaker, _translator))
	_lines.add_text("\n".join(texts))

	for child: Node in _choices.get_children():
		child.queue_free()
	var enabled := _transcript.choices_enabled()
	_no_choices.text = _translator.t("ui.dialogue.no_choices")
	_no_choices.visible = _transcript.is_open() and _transcript.choices.is_empty()
	for i: int in _transcript.choices.size():
		var button := Button.new()
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.text = "%d  %s" % [i + 1,
			_translator.text_of(_transcript.choices[i].get("text"))]
		button.disabled = not enabled
		button.pressed.connect(choose.bind(i + 1))
		_choices.add_child(button)


func _render_end() -> void:
	if _translator != null:
		_end.text = _translator.t(
			"ui.dialogue.end_confirm" if _confirming_end else "ui.dialogue.end")


## 머리의 HP·기력 수치(R3.8). 일반 로그와 달리 수치로 보인다(Q13).
func _render_vitals() -> void:
	if _state == null or _translator == null:
		return
	var player := _state.player
	_vitals.text = _translator.t("ui.dialogue.vitals", {
		"hp": Protocol.as_int(player.get("hp")),
		"max_hp": Protocol.as_int(player.get("max_hp")),
		"stamina": Protocol.as_float(player.get("stamina")),
		"max_stamina": Protocol.as_float(player.get("max_stamina")),
	})


## 기록 한 줄. 모달과 로그가 같은 모양을 쓴다.
static func line_text(
	line: Dictionary, speaker: Variant, translator: TranslatorService
) -> String:
	var text := translator.text_of(line.get("text"))
	match Protocol.as_string(line.get("who")):
		DialogueTranscript.WHO_ME:
			return translator.t("ui.log.speaker_line", {
				"speaker": translator.t("ui.dialogue.me"), "text": text})
		DialogueTranscript.WHO_NPC:
			return translator.t("ui.log.speaker_line", {
				"speaker": translator.pick(speaker), "text": text})
	return text
