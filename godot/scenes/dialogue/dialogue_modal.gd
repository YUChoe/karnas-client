class_name DialogueModal
extends Control

## 대화 모달(UI/UX design "대화 모달", tasks 3.3·3.6, item 308).
##
## 가운데 영역(MainArea)의 아래쪽과 로그를 덮는 창이다. 왼쪽에 대사, 오른쪽에 선택지를 두어 선택지가 많아도
## 대사가 가려지지 않는다. 자리와 크기는 `DialogueLayout` 이 정한다. 창은 영역 밖까지 내려가므로 `top_level` 이다.
## 이 컨트롤은 가운데 영역을 덮어 뒤의 아이소·목록 패널·미니맵을 누르지 못하게 한다. 키 입력은 탐험 화면이
## `is_open` 을 보고 막는다. 다른 창(소지품, 상태, 기록 등)이 열린 동안 `set_covered` 로 숨고, 닫히면 같은 자리와
## 포커스로 돌아온다. 숨어 있어도 대화는 열려 있다(`is_open`).
##
## `choices[].index` 는 대화 인스턴스 안에서만 유효한 로컬 번호다. uuid 규약의
## 예외이며 선택지가 엔티티가 아니라 대화 트리의 분기이기 때문이다. 그 번호를
## `dialogue_choice` 의 `params.choice` 로 되돌려 보낸다. 숫자키는 화면 순번이다. 물건 목록(아이콘이 있는
## 사기·팔기 목록)은 번호를 보이지 않고 숫자키로 고르지 않는다. 위아래 방향키와 Enter 는 어디서나 된다.
## 이 대화에서 이미 고른 답은 글자를 흐리게 한다. 차례와 번호는 바꾸지 않는다.
##
## 선택지가 많고 서버가 주제를 보낸 대화는 주제로 묶는다(`DialogueTopics`). 화면의 줄(`pick`)과 서버의 선택지
## 순번(`choose`)은 다르다. 주제를 여닫는 것은 서버에 보내지 않는다. 작별은 [대화 끝내기]가 보낸다(`DialogueEnd`).
## 대사 칸 높이는 글줄 높이의 배수, 선택지 칸 높이는 온전한 줄까지다(`DialogueChoices`).
##
## 창 왼쪽에 화자의 얼굴과 수치를 둔다(`DialogueSide`). 목소리 줄은 화자의 말이 아니지만 얼굴은 창의 것이라
## 바뀌지 않는다.
##
## 서버가 `input` 을 보내면(item 115, 마르쿠스 수도사가 이름을 묻는다) 대사 아래에 한 줄 입력칸과 확인 버튼을
## 띄운다. Enter 나 확인으로 `dialogue_input` 을 보낸다. 입력칸에 쓰는 동안 숫자키는 선택지를 고르지 않는다.

## 열리거나 닫혔다
signal open_changed(open: bool)
## 새 대화가 시작됐다. 앞 대화가 있었으면 그 `transcript_closed` 다음에 온다
signal transcript_opened()
## 대화가 끝났다. 기록을 로그 "대화" 탭에 옮긴다. `left` 는 내가 작별 선택지로 끝냈는가
signal transcript_closed(lines: Array[Dictionary], speaker: Variant, left: bool)

const VERB_CHOICE := DialogueEnd.VERB_CHOICE
const VERB_INPUT := "dialogue_input"
## 대사 칸에 늘 남기는 줄 수
const MIN_ROWS := 2
## 대사 칸 스크롤: 지키던 자리, 새 응답 놓기, 맨 아래
enum Scroll { KEEP, RESPONSE, BOTTOM }
## PageUp·PageDown 한 번에 칸 높이의 몇 배를 넘기는가
const PAGE_STEP := 0.9

@onready var _speaker: Label = %SpeakerLabel
@onready var _topic: Label = %TopicLabel
@onready var _end: Button = %DialogueEnd
@onready var _lines: RichTextLabel = %DialogueLines
@onready var _more_row: HSeparator = %MoreRow
@onready var _no_choices: Label = %NoChoices
@onready var _choices: VBoxContainer = %ChoiceButtons
@onready var _choice_scroll: ScrollContainer = %ChoiceScroll
@onready var _input_row: HBoxContainer = %InputRow
@onready var _input: LineEdit = %DialogueInput
@onready var _submit: Button = %DialogueSubmit
@onready var _pane: MarginContainer = %ChoicePane
@onready var _frame: Control = $Frame
@onready var _row: Control = $Frame/Margin/Row
@onready var _box: Control = $Frame/Margin/Row/Box
@onready var _right: Control = $Frame/Margin/Row/Right
@onready var _list := DialogueChoices.new(_choices, _choice_scroll, _pane)
@onready var _side := DialogueSide.new(%Side, %Header, %VitalsLabel, %SilverLabel)

var _state: GameStateStore = null
var _translator: TranslatorService = null
var _sender: ActionSender = null
var _transcript := DialogueTranscript.new()
var _topics := DialogueTopics.new()
## 선택을 보낸 요청. 그 거절·무응답이면 선택지를 되살린다
var _choice_seq := 0
## 지금 선택지가 물건 목록인가(`DialogueChoices.icons`)
var _item_list := false
var _leave := DialogueEnd.new(_transcript, _topics)
## 창의 아랫변이 되는 로그. 없으면 이 컨트롤의 아랫변이다
var _floor: Control = null
## 다른 창이 위에 열려 숨어 있다
var _covered := false
## 숨기 전에 포커스가 있던 컨트롤
var _kept: Control = null
var _scroll := DialogueScroll.new()
var _view: DialogueScroll.LabelView = null
## 대사 칸 아래에 글이 더 있을 때의 표시. 구분선 자리에 있어 대사를 덮지 않는다
var _more: Label = null


func _ready() -> void:
	visible = false
	add_to_group(MainArea.OVERLAY_GROUP)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_end.pressed.connect(_send_end)
	_submit.pressed.connect(submit_input)
	_input.text_submitted.connect(func(_text: String) -> void: submit_input())
	_lines.custom_minimum_size.y = MIN_ROWS * row_height()
	# 줄바꿈 버튼은 폭이 정해진 뒤에야 높이가 맞으므로 목록의 최소 크기가 바뀔
	# 때마다 다시 맞춘다
	_choices.minimum_size_changed.connect(_fit_choices.call_deferred)
	item_rect_changed.connect(_fit_choices.call_deferred)
	visibility_changed.connect(_fit_choices.call_deferred)
	_topic.add_theme_color_override("font_color", DialogueChoices.TOPIC)
	_setup_scroll()


func bind(state: GameStateStore, translator: TranslatorService, sender: ActionSender) -> void:
	_state = state
	_translator = translator
	_sender = sender
	_state.dialogue_changed.connect(_on_dialogue_changed)
	# 거래하면 서버가 대화 응답 뒤에 inventory, player_state 를 차례로 보낸다
	_state.player_changed.connect(_render_numbers)
	_state.inventory_changed.connect(_render_numbers)
	_translator.locale_changed.connect(func(_locale: String) -> void: _render())
	if _sender != null:
		_sender.request_rejected.connect(_on_request_rejected)
		_sender.request_timed_out.connect(_on_request_timed_out)


func transcript() -> DialogueTranscript:
	return _transcript


func is_open() -> bool:
	return visible


## 창의 아랫변을 로그의 아랫변에 맞춘다.
func rest_on(log: Control) -> void:
	_floor = log
	log.item_rect_changed.connect(_fit_choices.call_deferred)


## 다른 창이 위에 열렸다(닫혔다). 숨은 동안 키와 패드를 받지 않고, 닫히면 고르던 자리로 돌아온다.
func set_covered(covered: bool) -> void:
	if covered == _covered:
		return
	_covered = covered
	if covered:
		var focus := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
		_kept = focus if focus != null and is_ancestor_of(focus) else null
	for child: Node in get_children():
		if child is CanvasItem:
			(child as CanvasItem).visible = not covered
	if not covered and is_instance_valid(_kept) and _kept.is_visible_in_tree():
		_kept.grab_focus()


## 첫 선택지에(없으면 입력 칸, 그것도 없으면 [끝내기]) 포커스를 준다(패드, 방향키). 줄 수 없으면 거짓이다.
func focus_first_choice() -> bool:
	if not visible or _covered:
		return false
	for child: Node in _choices.get_children():
		if child is Button and not child.is_queued_for_deletion():
			var button: Button = child
			button.grab_focus()
			_choice_scroll.ensure_control_visible(button)
			return true
	var target: Control = _input if _input_row.visible else _end
	target.grab_focus()
	return true


## 화면의 줄(1부터)을 고른다. 선택지면 서버에 보내고, 주제면 열고, 뒤로면 첫 화면으로 간다.
func pick(line: int) -> void:
	var rows := _topics.rows()
	if line < 1 or line > rows.size() or _topics.locked() or not _transcript.choices_enabled():
		return
	var row := rows[line - 1]
	if row.has("number"):
		choose(Protocol.as_int(row["number"]))
	elif row.has("topic"):
		_show_topic(Protocol.as_string(row["topic"]))
	else:
		close_topic()


## 연 주제를 닫고 포커스를 그 주제의 줄로 돌린다. 열려 있지 않으면 거짓이다.
func close_topic() -> bool:
	var line := _topics.close()
	if line < 0:
		return false
	_render()
	_focus_line(line)
	return true


## 키나 패드로 열었으면 첫 질문에 포커스를 준다. 마우스로 열면 두지 않는다(Enter 는 말하기다).
func _show_topic(id: String) -> void:
	var focus := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var keep := focus != null and is_ancestor_of(focus) and not _list.by_mouse
	_leave.confirming = false
	_topics.open(id)
	_render()
	if keep:
		_focus_line(0)


func _focus_line(line: int) -> void:
	if line < _choices.get_child_count() and is_visible_in_tree() and not _covered:
		(_choices.get_child(line) as Control).grab_focus()


## 서버 순번(1부터)의 선택지를 고른다. 고를 수 없으면 아무것도 보내지 않는다.
func choose(number: int) -> void:
	var index := _transcript.choose(number)
	if index < 0:
		return
	_leave.confirming = false
	_choice_seq = _sender.send_action(VERB_CHOICE, "", {"choice": index}) if _sender != null else 0
	if _sender != null and _choice_seq == 0:
		_transcript.reject(null)
	_render(Scroll.BOTTOM)


## 입력칸의 글을 보낸다. 보낼 수 없으면(비었거나 응답 대기 중) 아무것도 하지 않는다.
func submit_input() -> void:
	var value := _transcript.submit(_input.text)
	if value.is_empty():
		return
	_leave.confirming = false
	_input.clear()
	_choice_seq = _sender.send_action(VERB_INPUT, "", {"text": value}) if _sender != null else 0
	if _sender != null and _choice_seq == 0:
		_transcript.reject(null)
	_render(Scroll.BOTTOM)


## Esc. 연 주제가 있으면 닫는다. 첫 화면이면 처음엔 끝내기 버튼을 확인 상태로 두고, 한 번 더 누르면 끝낸다.
func handle_escape() -> bool:
	if not visible:
		return false
	if close_topic():
		return true
	if _leave.confirming:
		_send_end()
	else:
		_leave.confirming = true
		if _end.is_inside_tree():
			_end.grab_focus()
		_render_end()
	return true


func _send_end() -> void:
	if _leave.send(_sender):
		_render()
	_render_end()


func _on_dialogue_changed() -> void:
	var was_open := _transcript.is_open()
	var before := _transcript.dialogue_id
	var finished := _transcript.apply(_state.dialogue)
	_topics.apply(_transcript, _translator)
	var left := _leave.settle()
	if not finished.is_empty():
		transcript_closed.emit(finished, _transcript.finished_speaker, left)
	var open := _transcript.is_open()
	if open and (not was_open or before != _transcript.dialogue_id):
		transcript_opened.emit()
	_leave.confirming = _leave.confirming and open
	_choice_seq = 0
	_render(Scroll.RESPONSE)
	if open != visible:
		visible = open
		open_changed.emit(open)
	if _input_row.visible:
		_input.grab_focus.call_deferred()


func _on_request_rejected(seq: int, payload: Dictionary) -> void:
	var notice := RejectionPolicy.notice_message(payload)
	_on_choice_failed(seq, notice if not notice.is_empty() else null)


func _on_request_timed_out(seq: int, _label: String) -> void:
	_on_choice_failed(seq, {"key": "ui.notice.request_timeout", "params": {"label": VERB_CHOICE}})


func _on_choice_failed(seq: int, reason: Variant) -> void:
	if not _leave.failed(seq) and (seq == 0 or seq != _choice_seq):
		return
	_choice_seq = 0
	if _transcript.reject(reason):
		_render(Scroll.BOTTOM)


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or _covered or KeyBindings.is_typing(get_viewport()):
		return
	var number := KeyBindings.choice_number(event)
	var focus := get_viewport().gui_get_focus_owner()
	var inside := focus != null and is_ancestor_of(focus)
	var arrow := event.is_action("ui_up") or event.is_action("ui_down")
	if number > 0:
		if not _item_list:
			pick(number)
		get_viewport().set_input_as_handled()
	elif event.is_action(KeyBindings.BACK) and not _topics.opened.is_empty():
		if event.is_action_pressed(KeyBindings.BACK) and not _topics.locked():
			close_topic()
		get_viewport().set_input_as_handled()
	elif event.is_action("ui_accept") and focus != _end and _leave.only_way():
		# [끝내기]에 포커스가 있으면 단추가 스스로 눌린다
		if event.is_action_pressed("ui_accept"):
			_send_end()
		get_viewport().set_input_as_handled()
	elif arrow or (event.is_action("ui_accept") and (inside or not _transcript.choices_enabled())):
		# 버튼은 Enter 를 소비하지 않는다. 여기서 막아야 뒤의 말하기가 포커스를 가져가지 않는다
		if arrow and event.is_pressed() and not event.is_echo() and not inside and _transcript.choices_enabled():
			focus_first_choice()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey:
		var key: InputEventKey = event
		if key.pressed and (key.keycode == KEY_PAGEUP or key.keycode == KEY_PAGEDOWN):
			scroll_page(1 if key.keycode == KEY_PAGEDOWN else -1)
			get_viewport().set_input_as_handled()


## `scroll`: 다 그린 뒤 대사 칸을 어디에 둘지(새 응답, 맨 아래, 지키던 자리)
func _render(scroll: Scroll = Scroll.KEEP) -> void:
	if _translator == null:
		return
	_speaker.text = _translator.pick(_transcript.speaker)
	_side.render_face(_state)
	_render_numbers()
	_render_end()

	_lines.clear()
	for segment: Dictionary in line_segments(_transcript.lines, _transcript.speaker, _translator):
		var colour: Variant = segment.get("colour")
		if colour is Color:
			_lines.push_color(colour)
		# add_text 는 서식 태그를 해석하지 않는다. 서버 문장이 그대로 글자로 들어간다
		_lines.add_text(Protocol.as_string(segment.get("text")))
		if colour is Color:
			_lines.pop()
	_settle_scroll.call_deferred(scroll)

	_render_input()
	_no_choices.text = _translator.t("ui.dialogue.no_choices")
	_no_choices.visible = _leave.only_way()
	_topic.text = _translator.text_of(_topics.name_of(_topics.opened)) if not _topics.opened.is_empty() else ""
	_item_list = _list.render(_transcript, _topics, _translator, pick)
	DialogueFocus.link(_choices, _choice_scroll, _input if _input_row.visible else null)
	_fit_choices.call_deferred()


## 창과 두 칸의 자리를 맞춘다. 고정 몫은 최소 크기로 구한다. 지금 칸 크기는 배치 시점마다 어긋난다.
func _fit_choices() -> void:
	var area := get_global_rect()
	var chrome := _frame.get_combined_minimum_size().y - _row.get_combined_minimum_size().y
	var rect := DialogueLayout.frame_rect(area, _floor.get_global_rect().end.y if _floor != null else area.end.y,
		chrome + _box.get_combined_minimum_size().y - _lines.get_combined_minimum_size().y, row_height())
	_list.fit(rect.size.y - chrome - _right.get_combined_minimum_size().y + _pane.get_combined_minimum_size().y)
	_frame.global_position = rect.position
	_frame.size = rect.size


## 대사 한 줄의 높이
func row_height() -> float:
	var font := _lines.get_theme_font("normal_font")
	return (font.get_height(_lines.get_theme_font_size("normal_font_size"))
		+ _lines.get_theme_constant("line_separation"))


## 대사 칸을 한 쪽 넘긴다(PageUp -1, PageDown 1)
func scroll_page(direction: int) -> void:
	var bar := _lines.get_v_scroll_bar()
	bar.value += bar.page * PAGE_STEP * direction
	_scroll.remember(_view)
	_update_more()


## 오른쪽 스틱으로 대사를 굴린다
func _process(delta: float) -> void:
	if is_visible_in_tree() and not _covered and PadInput.using_pad:
		scroll_lines(PadInput.scroll_axis() * FocusKeeper.SCROLL_SPEED * delta)


func scroll_lines(pixels: float) -> void:
	if is_zero_approx(pixels):
		return
	_lines.get_v_scroll_bar().value += pixels
	_scroll.remember(_view)
	_update_more()


func _setup_scroll() -> void:
	# 새 응답의 자리는 `DialogueScroll` 이 정한다. 끝을 따라가지 않는다
	_lines.scroll_following = false
	_view = DialogueScroll.LabelView.new(_lines)
	_more = DialogueScroll.more_label(_more_row)
	var bar := _lines.get_v_scroll_bar()
	# 높이를 재면 막대 범위가 바뀌어 changed 가 다시 온다. 다음 차례로 미뤄 되부르지 않는다
	bar.value_changed.connect(func(_value: float) -> void: _update_more.call_deferred())
	bar.changed.connect(_update_more.call_deferred)
	bar.scrolling.connect(func() -> void: _scroll.remember(_view))
	_lines.gui_input.connect(_on_lines_input)
	# 선택지 칸이 자라거나 창 크기가 바뀌면 지키던 자리로 다시 둔다
	_lines.resized.connect(func() -> void: _settle_scroll.call_deferred(Scroll.KEEP))


## 다 그린 뒤(줄바꿈이 끝난 높이로) 대사 칸 자리를 정한다
func _settle_scroll(scroll: Scroll) -> void:
	# RichTextLabel 은 다음 프레임에 줄을 잰다
	if not is_inside_tree():
		return
	await get_tree().process_frame
	match scroll:
		Scroll.RESPONSE:
			_scroll.place_response(_view, _transcript.response_start)
		Scroll.BOTTOM:
			_scroll.to_bottom(_view)
		_:
			_scroll.reapply(_view)
	_update_more()


## 휠·터치 끌기·팬 제스처. 휠과 팬은 RichTextLabel 이 넘기고, 터치 끌기는 여기서 넘긴다
func _on_lines_input(event: InputEvent) -> void:
	if event is InputEventScreenDrag:
		var drag: InputEventScreenDrag = event
		_lines.get_v_scroll_bar().value -= drag.relative.y
		_lines.accept_event()
	elif not (event is InputEventMouseButton or event is InputEventPanGesture or event is InputEventKey):
		return
	_remember_scroll.call_deferred()


func _remember_scroll() -> void:
	_scroll.remember(_view)
	_update_more()


func _update_more() -> void:
	if _more == null or _translator == null:
		return
	_more.text = _translator.t("ui.dialogue.more_below")
	_more.visible = DialogueScroll.more_below(_view)


## 서버가 입력을 요청한 동안만 입력칸을 보인다. 응답을 기다리는 동안은 막는다.
func _render_input() -> void:
	var request := _transcript.input
	_input_row.visible = _transcript.is_open() and _transcript.text_input()
	if not _input_row.visible:
		return
	_input.max_length = maxi(0, Protocol.as_int(request.get("max_length")))
	_input.placeholder_text = _translator.t(
		"ui.dialogue.input." + Protocol.as_string(request.get("kind")))
	_input.editable = _transcript.input_enabled()
	_submit.disabled = not _transcript.input_enabled()
	_submit.text = _translator.t("ui.dialogue.input.submit")


func _render_end() -> void:
	if _translator != null:
		_end.text = _translator.t(
			"ui.dialogue.end_confirm" if _leave.confirming else "ui.dialogue.end")


func _render_numbers() -> void:
	_side.render_numbers(_state, _translator)


## 대사 칸에 넣을 글 조각 `{"text", "colour"}`. 목소리 줄만 색(Color)을 갖고 나머지는 null 이다.
## 목소리 줄이 없으면 모든 줄을 줄바꿈으로 이은 조각 하나다(목소리 줄 전과 같은 글).
static func line_segments(
	lines: Array[Dictionary], speaker: Variant, translator: TranslatorService
) -> Array[Dictionary]:
	var segments: Array[Dictionary] = []
	for i: int in lines.size():
		var line := lines[i]
		var text := line_text(line, speaker, translator)
		if i > 0:
			text = "\n" + text
		var colour: Variant = null
		if Protocol.as_string(line.get("who")) == DialogueTranscript.WHO_VOICE:
			colour = DialogueVoice.colour_of(Protocol.as_dict(line.get("voice")))
		if not (colour is Color) and not segments.is_empty() and not (segments[-1].get("colour") is Color):
			segments[-1]["text"] = Protocol.as_string(segments[-1].get("text")) + text
		else:
			segments.append({"text": text, "colour": colour})
	return segments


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
		DialogueTranscript.WHO_VOICE:
			return DialogueVoice.line_text(Protocol.as_dict(line.get("voice")), text, translator)
	return text
