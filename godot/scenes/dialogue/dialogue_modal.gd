class_name DialogueModal
extends Control

## 대화 모달(UI/UX design "대화 모달", tasks 3.3·3.6).
##
## MainArea 를 반투명 막으로 덮고 가운데에 폭 70%·높이 96% 창을 띄운다. 뒤의 탐험
## 화면, HUD, 로그는 남는다. 막이 마우스 입력을 받아 뒤의 아이소·목록 패널·미니맵은
## 누를 수 없다. 키 입력은 탐험 화면이 `is_open` 을 보고 막는다.
##
## `choices[].index` 는 대화 인스턴스 안에서만 유효한 로컬 번호다. uuid 규약의
## 예외이며 선택지가 엔티티가 아니라 대화 트리의 분기이기 때문이다. 그 번호를
## `dialogue_choice` 의 `params.choice` 로 되돌려 보낸다. 숫자키는 화면 순번이다. 물건 목록(아이콘이 있는
## 사기·팔기 목록)은 번호를 보이지 않고 숫자키로 고르지 않는다. 위아래 방향키와 Enter 는 어디서나 된다.
##
## 선택지 칸은 선택지만큼 자라고 대사·선택지가 나눠 쓰는 높이의 80% 에서 멈춘다.
## 나머지는 대사 칸이 갖는다. 상점 목록(40줄 넘음)이면 대사 칸은 최근 두세 줄만
## 보이고 1280x720 에서 선택지가 한 번에 7줄 이상 보인다. 선택지가 두세 개인 대화는
## 대사 칸이 넓다. 창 크기가 바뀌면 다시 맞춘다. 선택지 버튼은 위아래 안쪽 여백만
## 줄인 테마 스타일을 쓴다. 대사 칸 높이는 글줄 높이의 배수로 맞추고 한 줄이 안 되는 나머지는 선택지 칸이
## 가져간다. 맨 아래로 내렸을 때 맨 윗줄이, 응답 첫 줄부터 보일 때 맨 아랫줄이 잘리지 않는다.
##
## 창 왼쪽에 화자의 얼굴(`Faces`)을 둔다. 목소리 줄은 화자의 말이 아니지만 얼굴은 창의 것이라 바뀌지 않는다.
## 얼굴이 없는 화자(짐승, 사물, 방에서 찾을 수 없는 상대)면 얼굴 열을 숨기고 글이 창의 폭을 다 쓴다.
##
## 서버가 `input` 을 보내면(item 115, 마르쿠스 수도사가 이름을 묻는다) 대사 아래에 한 줄
## 입력칸과 확인 버튼을 띄운다. Enter 나 확인으로 `dialogue_input` 을 보낸다. 입력칸에
## 쓰는 동안 숫자키는 선택지를 고르지 않는다.

## 열리거나 닫혔다
signal open_changed(open: bool)
## 새 대화가 시작됐다. 앞 대화가 있었으면 그 `transcript_closed` 다음에 온다
signal transcript_opened()
## 대화가 끝났다. 기록을 로그 "대화" 탭에 옮긴다
signal transcript_closed(lines: Array[Dictionary], speaker: Variant)

const VERB_CHOICE := "dialogue_choice"
const VERB_END := "dialogue_end"
const VERB_INPUT := "dialogue_input"
## 대사·선택지가 나눠 쓰는 높이 중 선택지 칸의 상한(대사 : 선택지 = 1 : 4)
const CHOICE_SHARE := 0.8
## 대사 칸에 늘 남기는 줄 수
const MIN_ROWS := 2
## 선택지 버튼의 위아래 안쪽 여백(테마 Button 은 6)
const CHOICE_PADDING_Y := 3.0
## 상점 목록 줄의 아이템 아이콘 한 변. 선택지 줄 높이에 맞춘다
const CHOICE_ICON := 24
const BUTTON_STATES: Array[String] = ["normal", "hover", "pressed", "disabled", "focus"]
## 대사 칸 스크롤: 지키던 자리, 새 응답 놓기, 맨 아래
enum Scroll { KEEP, RESPONSE, BOTTOM }
## PageUp·PageDown 한 번에 칸 높이의 몇 배를 넘기는가
const PAGE_STEP := 0.9
## 아래에 글이 더 있다는 표시의 색과 오른쪽 여백
const MORE_COLOUR := Color(0.83, 0.66, 0.29)
const MORE_MARGIN := 14.0
## 화자 얼굴 한 변
const FACE_EDGE := 168.0

@onready var _speaker: Label = %SpeakerLabel
@onready var _vitals: Label = %VitalsLabel
@onready var _silver: Label = %SilverLabel
@onready var _end: Button = %DialogueEnd
@onready var _lines: RichTextLabel = %DialogueLines
@onready var _separator: HSeparator = %ChoiceSeparator
@onready var _no_choices: Label = %NoChoices
@onready var _choices: VBoxContainer = %ChoiceButtons
@onready var _choice_scroll: ScrollContainer = %ChoiceScroll
@onready var _input_row: HBoxContainer = %InputRow
@onready var _input: LineEdit = %DialogueInput
@onready var _submit: Button = %DialogueSubmit
@onready var _frame: Control = $Frame
@onready var _row: Control = $Frame/Margin/Row
@onready var _box: Control = $Frame/Margin/Row/Box

var _face := FaceView.new(FACE_EDGE)
var _state: GameStateStore = null
var _translator: TranslatorService = null
var _sender: ActionSender = null
var _transcript := DialogueTranscript.new()
## 선택을 보낸 요청. 그 거절·무응답이면 선택지를 되살린다
var _choice_seq := 0
## 지금 선택지가 물건 목록인가(`choice_icons`)
var _item_list := false
## Esc 를 한 번 눌러 끝내기를 확인하는 중
var _confirming_end := false
## 상태 이름 → 선택지 버튼 스타일
var _choice_styles: Dictionary = {}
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
	for state: String in BUTTON_STATES:
		var style: StyleBox = get_theme_stylebox(state, "Button").duplicate()
		style.content_margin_top = CHOICE_PADDING_Y
		style.content_margin_bottom = CHOICE_PADDING_Y
		_choice_styles[state] = style
	_lines.custom_minimum_size.y = MIN_ROWS * row_height()
	# 줄바꿈 버튼은 폭이 정해진 뒤에야 높이가 맞으므로 목록의 최소 크기가 바뀔
	# 때마다 다시 맞춘다
	_choices.minimum_size_changed.connect(_fit_choices.call_deferred)
	_lines.get_parent_control().resized.connect(_fit_choices)
	visibility_changed.connect(_fit_choices.call_deferred)
	_face.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_face.visible = false
	_row.add_child(_face)
	_row.move_child(_face, 0)
	_setup_scroll()


func bind(state: GameStateStore, translator: TranslatorService, sender: ActionSender) -> void:
	_state = state
	_translator = translator
	_sender = sender
	_state.dialogue_changed.connect(_on_dialogue_changed)
	_state.player_changed.connect(_render_vitals)
	# 거래하면 서버가 대화 응답 뒤에 inventory, player_state 를 차례로 보낸다
	_state.player_changed.connect(_render_silver)
	_state.inventory_changed.connect(_render_silver)
	_translator.locale_changed.connect(func(_locale: String) -> void: _render())
	if _sender != null:
		_sender.request_rejected.connect(_on_request_rejected)
		_sender.request_timed_out.connect(_on_request_timed_out)


func transcript() -> DialogueTranscript:
	return _transcript


func is_open() -> bool:
	return visible


## 첫 선택지에(없으면 입력 칸, 그것도 없으면 [끝내기]) 포커스를 준다(패드, 방향키). 줄 수 없으면 거짓이다.
func focus_first_choice() -> bool:
	if not visible:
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


## 화면 순번(1부터)의 선택지를 고른다. 고를 수 없으면 아무것도 보내지 않는다.
func choose(number: int) -> void:
	var index := _transcript.choose(number)
	if index < 0:
		return
	_confirming_end = false
	_choice_seq = _sender.send_action(VERB_CHOICE, "", {"choice": index}) if _sender != null else 0
	if _sender != null and _choice_seq == 0:
		_transcript.reject(null)
	_render(Scroll.BOTTOM)


## 입력칸의 글을 보낸다. 보낼 수 없으면(비었거나 응답 대기 중) 아무것도 하지 않는다.
func submit_input() -> void:
	var value := _transcript.submit(_input.text)
	if value.is_empty():
		return
	_confirming_end = false
	_input.clear()
	_choice_seq = _sender.send_action(VERB_INPUT, "", {"text": value}) if _sender != null else 0
	if _sender != null and _choice_seq == 0:
		_transcript.reject(null)
	_render(Scroll.BOTTOM)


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
	var was_open := _transcript.is_open()
	var before := _transcript.dialogue_id
	var finished := _transcript.apply(_state.dialogue)
	if not finished.is_empty():
		transcript_closed.emit(finished, _transcript.finished_speaker)
	var open := _transcript.is_open()
	if open and (not was_open or before != _transcript.dialogue_id):
		transcript_opened.emit()
	if not open:
		_confirming_end = false
	_choice_seq = 0
	_render(Scroll.RESPONSE)
	if open != visible:
		visible = open
		open_changed.emit(open)
	if _input_row.visible:
		_input.grab_focus.call_deferred()


func _on_request_rejected(seq: int, payload: Dictionary) -> void:
	if seq == 0 or seq != _choice_seq:
		return
	_choice_seq = 0
	var notice := RejectionPolicy.notice_message(payload)
	if _transcript.reject(notice if not notice.is_empty() else null):
		_render(Scroll.BOTTOM)


func _on_request_timed_out(seq: int, _label: String) -> void:
	if seq == 0 or seq != _choice_seq:
		return
	_choice_seq = 0
	if _transcript.reject({"key": "ui.notice.request_timeout", "params": {"label": VERB_CHOICE}}):
		_render(Scroll.BOTTOM)


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or KeyBindings.is_typing(get_viewport()):
		return
	var number := KeyBindings.choice_number(event)
	var focus := get_viewport().gui_get_focus_owner()
	var inside := focus != null and is_ancestor_of(focus)
	var arrow := event.is_action("ui_up") or event.is_action("ui_down")
	if number > 0:
		if not _item_list:
			choose(number)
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
	_render_face()
	_render_vitals()
	_render_silver()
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

	# 높이를 맞출 때 지울 버튼이 세어지지 않게 먼저 뗀다
	for child: Node in _choices.get_children():
		_choices.remove_child(child)
		child.queue_free()
	_render_input()
	var enabled := _transcript.choices_enabled()
	_no_choices.text = _translator.t("ui.dialogue.no_choices")
	_no_choices.visible = _transcript.is_open() and _transcript.choices.is_empty()
	var icons := choice_icons(_transcript.choices)
	_item_list = icons.any(func(icon: Texture2D) -> bool: return icon != null)
	for i: int in _transcript.choices.size():
		var button := Button.new()
		button.custom_minimum_size.y = TextSize.MIN_TOUCH
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var text := _translator.text_of(_transcript.choices[i].get("text"))
		button.text = text if _item_list else "%d  %s" % [i + 1, text]
		button.disabled = not enabled
		# 상점·매입 줄은 아이템 아이콘을 글자 왼쪽에 둔다. 없으면 글자만이다
		button.icon = icons[i]
		button.add_theme_constant_override("icon_max_width", CHOICE_ICON)
		button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		for state: String in _choice_styles:
			button.add_theme_stylebox_override(state, _choice_styles[state])
		button.pressed.connect(choose.bind(i + 1))
		_choices.add_child(button)
	DialogueFocus.link(_choices, _choice_scroll)
	_fit_choices.call_deferred()


func _render_face() -> void:
	var id := Protocol.as_string(Protocol.as_dict(_state.dialogue.get("speaker")).get("id"))
	var face := Faces.face_of(Protocol.as_dict(_state.entities.get(id)))
	_face.set_face(face)
	_face.visible = not face.is_empty()


## 선택지마다 글자 왼쪽 아이콘. 한 줄이라도 아이콘이 있으면 없는 줄(돌아가기 등)은 같은 크기의
## 빈 그림을 받아 글 시작 위치가 모든 줄에서 같다. 아이콘이 하나도 없으면 모두 null 이다.
static func choice_icons(choices: Array) -> Array[Texture2D]:
	var icons: Array[Texture2D] = []
	var any := false
	for choice: Variant in choices:
		var icon := IconSheet.texture_of(ItemIcons.number_of_text(Protocol.as_dict(choice).get("text")))
		any = any or icon != null
		icons.append(icon)
	if any:
		for i: int in icons.size():
			if icons[i] == null:
				icons[i] = IconSheet.blank()
	return icons


## 선택지 칸 높이를 선택지만큼, 상한까지 맞춘다. 대사 칸이 남은 높이를 채운다.
##
## 나눠 쓰는 높이는 창 앵커가 정한 높이에서 머리·구분선 같은 고정 몫을 뺀 값이다.
## 고정 몫은 최소 크기로 구한다. 지금 칸 크기는 배치 시점마다 어긋나고, 그 합을
## 쓰면 선택지 칸이 커질 때 창도 커져 상한이 같이 자란다. 옆의 얼굴 열 높이는 세지 않는다.
func _fit_choices() -> void:
	var fixed := (_frame.get_combined_minimum_size().y
		- _row.get_combined_minimum_size().y
		+ _box.get_combined_minimum_size().y
		- _lines.get_combined_minimum_size().y
		- _choice_scroll.get_combined_minimum_size().y)
	var shared := floorf(size.y * (_frame.anchor_bottom - _frame.anchor_top) - fixed)
	var wanted := _choices.get_combined_minimum_size().y
	var limit := maxf(0.0, shared - _lines.custom_minimum_size.y)
	var height := minf(minf(wanted, floorf(shared * CHOICE_SHARE)), limit)
	_choice_scroll.custom_minimum_size.y = height + fmod(maxf(0.0, shared - height), row_height())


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


func _setup_scroll() -> void:
	# 새 응답의 자리는 `DialogueScroll` 이 정한다. 끝을 따라가지 않는다
	_lines.scroll_following = false
	_view = DialogueScroll.LabelView.new(_lines)
	_more = Label.new()
	_more.name = "MoreBelow"
	_more.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_more.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT, Control.PRESET_MODE_KEEP_SIZE)
	_more.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_more.grow_vertical = Control.GROW_DIRECTION_BOTH
	_more.offset_right = -MORE_MARGIN
	_more.add_theme_color_override("font_color", MORE_COLOUR)
	TextSize.apply(_more, ItemCell.SMALL_FONT)
	var back := StyleBoxFlat.new()
	back.bg_color = DialogueVoice.BACKGROUND
	back.set_content_margin_all(0.0)
	back.content_margin_left = 6.0
	back.content_margin_right = 6.0
	_more.add_theme_stylebox_override("normal", back)
	_more.visible = false
	_separator.add_child(_more)
	# 구분선과 그 위아래 간격 안에 표시가 들어간다. 모자란 만큼은 보이든 아니든 늘 비워 두어
	# 표시가 켜지고 꺼져도 대사 칸 높이가 흔들리지 않는다
	var gap := (_separator.get_parent() as BoxContainer).get_theme_constant(&"separation")
	_separator.custom_minimum_size.y = maxf(0.0, _more.get_combined_minimum_size().y - gap * 2)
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
			"ui.dialogue.end_confirm" if _confirming_end else "ui.dialogue.end")


## 머리의 은화. 값과 글은 인벤토리와 같다. 값을 치르는 대화가 상점만이 아니라 늘 보인다.
func _render_silver() -> void:
	if _state != null and _translator != null:
		_silver.text = _translator.t("ui.inventory.silver", {"silver": _state.silver()})


## 머리의 HP·기력 수치(R3.8). 일반 로그와 달리 수치로 보인다(Q13).
func _render_vitals() -> void:
	if _state == null or _translator == null:
		return
	var player := _state.player
	_vitals.text = _translator.t("ui.dialogue.vitals", {
		"hp": Protocol.as_int(player.get("hp")),
		"max_hp": Protocol.as_int(player.get("max_hp")),
		"stamina": Condition.amount_text(Protocol.as_float(player.get("stamina"))),
		"max_stamina": Condition.amount_text(Protocol.as_float(player.get("max_stamina"))),
	})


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
