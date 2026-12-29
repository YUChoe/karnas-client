class_name EventLog
extends VBoxContainer

## 이벤트와 채팅 로그.
##
## 서버는 완성된 문장을 보내지 않으므로 이벤트는 키와 params 를 보관하고 표시할
## 때 번역한다. locale 이 바뀌면 같은 로그가 다른 언어로 다시 그려진다.
##
## 채팅 본문은 번역하지 않는다. 플레이어가 입력한 문장을 그대로 보여준다.
##
## `RichTextLabel` 의 BBCode 를 켜지 않는다. 채팅 본문이 사용자 입력이므로
## BBCode 를 해석하면 다른 플레이어가 태그를 심을 수 있다.

## 채널 필터.
##
## 탭은 셋이다. 전투·이동·아이템·사회·시스템 탭은 없앴다. 그 내용은 "전체"
## 에 그대로 남는다. 탭이 여덟이면 고르는 일이 읽는 일보다 번거롭다.
##
## "대화" 는 채팅과 대화를 함께 받는다. NPC 와의 대화도 플레이어끼리의 말도
## 사용자에게는 같은 일이다.
const CHANNEL_ALL := "all"
const CHANNEL_CHAT := "chat"
const CHANNEL_DIALOGUE := "dialogue"
const CHANNEL_PARTY := "party"
const FILTERS: Array[String] = [
	CHANNEL_ALL, CHANNEL_CHAT, CHANNEL_PARTY,
]

## 필터가 받는 채널. 목록에 없는 필터는 자기 이름만 받는다.
const FILTER_CHANNELS := {
	CHANNEL_CHAT: [CHANNEL_CHAT, CHANNEL_DIALOGUE],
}

## 사용자가 탭을 바꿨다. 채팅 입력은 대화와 파티 탭에서만 동작한다
signal filter_changed(channel: String)

## 보관 상한. 상태 저장소와 같은 값을 쓴다.
const LIMIT := GameStateStore.LOG_LIMIT
## 탐험 화면 4분할에서 본문 높이. 가운데 영역에 자리를 더 준다
const COMPACT_HEIGHT := 96.0
## 본문이 내줄 수 있는 하한. 한 줄은 남긴다
const MIN_VIEW_HEIGHT := 24.0

@onready var _tabs: HFlowContainer = %LogTabs
## 본문에 내준 자리. 본문은 이 안에서 아래에 붙고, 높이는 온전한 줄만큼이다(`_fit_lines`)
@onready var _room: Control = %LogRoom
@onready var _view: RichTextLabel = %LogView

var _translator: TranslatorService = null
## {"channel": String, "kind": "event"|"chat", ...}
var _entries: Array[Dictionary] = []
var _filter := CHANNEL_ALL
## 필터 → 버튼
var _buttons: Dictionary = {}


func _ready() -> void:
	# 본문은 아이소 이름표와 같은 글자 크기다(owner 지시 2026-12-04)
	_view.add_theme_font_size_override("normal_font_size", RoomLabels.font_size_of(_view))
	# 채팅 보낸 이의 이름 색(스킨)만 BBCode 로 칠한다. 다른 글자는 모두 이스케이프한다
	_view.bbcode_enabled = true
	_room.resized.connect(_fit_lines)


## 채널을 하나로 고정하고 탭을 숨긴다. 전투 화면이 전투 기록만 보일 때 쓴다.
func set_fixed_filter(channel: String) -> void:
	_filter = channel
	_tabs.visible = false
	_render()


func bind(translator: TranslatorService) -> void:
	_translator = translator
	_translator.locale_changed.connect(_on_locale_changed)

	for channel: String in FILTERS:
		var button := Button.new()
		button.toggle_mode = true
		button.button_pressed = channel == CHANNEL_ALL
		button.pressed.connect(_on_filter_pressed.bind(channel))
		_tabs.add_child(button)
		_buttons[channel] = button

	apply_texts()


func apply_texts() -> void:
	if _translator == null:
		return
	for channel: String in FILTERS:
		var button: Button = _buttons[channel]
		button.text = _translator.t("ui.log.%s" % channel)
	_render()


func add_event(payload: Dictionary) -> void:
	_append({
		"channel": Protocol.as_string(payload.get("category"), "system"),
		"kind": "event",
		"message": Protocol.as_dict(payload.get("message")),
	})


## 끝난 대화의 기록을 "대화" 탭으로 옮긴다(UI/UX R3.4). 모달과 같은 모양으로 그린다.
func add_transcript(lines: Array[Dictionary], speaker: Variant) -> void:
	for line: Dictionary in lines:
		_append({
			"channel": CHANNEL_DIALOGUE, "kind": "transcript",
			"line": line, "speaker": speaker,
		})


## 서버 문장 그대로의 줄(언어별 dict). 입장 때 방 설명 등.
func add_text(channel: String, text: Variant) -> void:
	if text == null:
		return
	_append({"channel": channel, "kind": "text", "text": text})


func add_chat(payload: Dictionary) -> void:
	var from: Dictionary = Protocol.as_dict(payload.get("from"))
	_append({
		"channel": CHANNEL_CHAT,
		"kind": "chat",
		"chat_channel": Protocol.as_string(
			payload.get("channel"), Protocol.CHAT_ROOM),
		# 이름 값(문자열 또는 이름 없는 표기 번역 메시지). 그릴 때 문장으로 바꾼다
		"from": from.get("display_name"),
		"from_colour": Appearance.name_colour({"appearance": {"name_color": from.get("name_color")}}),
		"message": Protocol.as_string(payload.get("message")),
	})


## 지금 고른 탭.
func current_filter() -> String:
	return _filter


## 기록을 비운다. 다른 계정으로 들어왔을 때 부른다.
func clear() -> void:
	_entries.clear()
	_render()


func entry_count() -> int:
	return _entries.size()


## 본문 최소 높이를 바꾼다. 하한(`MIN_VIEW_HEIGHT`) 아래로는 줄이지 않는다.
func set_view_height(height: float) -> void:
	_room.custom_minimum_size.y = maxf(MIN_VIEW_HEIGHT, height)


## 탐험 화면 4분할. 빠른 대화 줄이 한 줄보다 높아진 만큼 본문(`COMPACT_HEIGHT`)을
## 줄여 둘의 합을 지킨다. 그러면 가운데 영역 높이가 바뀌지 않는다.
## 대화 창이 열려 있는 동안은 채팅 줄 몫도 본문이 내준다. 채팅은 그대로 쓰면서 대사 칸이 줄지 않는다.
func yield_height_to(bar: SocialBar, chat: ChatBar = null, modal: DialogueModal = null) -> void:
	var fit := func() -> void:
		var talking := modal != null and modal.is_open()
		set_view_height(COMPACT_HEIGHT - bar.extra_height() - (chat.row_height() if talking else 0.0))
	bar.minimum_size_changed.connect(fit)
	if chat != null and modal != null:
		chat.visibility_changed.connect(fit)
		modal.open_changed.connect(func(_open: bool) -> void: fit.call())
	fit.call()


func view_height() -> float:
	return _room.custom_minimum_size.y


func view_font_size() -> int:
	return _view.get_theme_font_size("normal_font_size")


## 탭을 고른다. 사용자가 누른 것과 같다.
func select_filter(channel: String) -> void:
	if not FILTERS.has(channel) or not _tabs.visible:
		return
	_filter = channel
	for name: String in FILTERS:
		var button: Button = _buttons[name]
		button.button_pressed = name == channel
	_render()
	filter_changed.emit(channel)


## 채팅 입력을 받아도 되는 탭인가.
##
## 다른 탭을 보고 있으면 보낸 말이 그 화면에 나타나지 않는다. 눌러도 결과가
## 보이지 않는 입력을 열어 두지 않는다.
static func allows_chat(filter: String) -> bool:
	return filter == CHANNEL_CHAT or filter == CHANNEL_PARTY


## 필터가 그 채널을 받는가.
##
## 정적 함수인 것은 씬 트리 없이 검증하기 위해서다. 탭 구성이 요구 사항이므로
## 테스트가 그것을 붙잡아야 한다.
static func accepts(filter: String, channel: String) -> bool:
	if filter == CHANNEL_ALL:
		return true
	var accepted: Array = FILTER_CHANNELS.get(filter, [filter])
	return accepted.has(channel)


func _append(entry: Dictionary) -> void:
	_entries.append(entry)
	if _entries.size() > LIMIT:
		_entries.remove_at(0)
	_render()


func _render() -> void:
	if _translator == null:
		return

	var lines: Array[String] = []
	for entry: Dictionary in _entries:
		if not EventLog.accepts(_filter, Protocol.as_string(entry.get("channel"))):
			continue
		lines.append(_rich_line_of(entry))

	_view.text = "\n".join(lines)
	# 새 줄이 보이도록 끝으로 내린다
	_view.scroll_to_line(maxi(0, _view.get_line_count() - 1))
	_fit_lines()


## 맨 아래로 내렸을 때 맨 윗줄이 잘리지 않게 본문 높이를 온전한 줄까지로 줄인다. 이모지가 든 줄은 높이가
## 달라 글자 크기로 셈하지 않고 줄마다 잰다. 줄 높이는 다음 프레임에 정해진다.
func _fit_lines() -> void:
	if not is_inside_tree():
		return
	await get_tree().process_frame
	var tops: Array[float] = []
	for line: int in range(_view.get_line_count()):
		tops.append(_view.get_line_offset(line))
	_view.offset_top = _room.size.y - EventLog.whole_height(tops, _view.get_content_height(), _room.size.y)
	_view.scroll_to_line(maxi(0, _view.get_line_count() - 1))


## 높이 `room` 안에 아래부터 온전히 들어가는 줄들의 높이. `tops` 는 줄마다 윗변, `total` 은 전체 높이다.
## 다 들어가면 `room` 그대로다. 한 줄도 들어가지 않으면 잘리더라도 `room` 을 쓴다.
static func whole_height(tops: Array[float], total: float, room: float) -> float:
	if total <= room:
		return room
	for top: float in tops:
		if total - top <= room:
			return total - top
	return room


## 화면에 넣을 BBCode 한 줄. 채팅이면 보낸 이 이름만 색을 입히고 나머지는 이스케이프한다
func _rich_line_of(entry: Dictionary) -> String:
	if Protocol.as_string(entry.get("kind")) != "chat":
		return Appearance.escape_bbcode(_line_of(entry))
	var key := ("ui.chat.line_whisper"
		if Protocol.as_string(entry.get("chat_channel")) == Protocol.CHAT_WHISPER else "ui.chat.line_room")
	var template := Appearance.escape_bbcode(_translator.t(key, {"from": "\u0001", "message": "\u0002"}))
	return template.replace("\u0001", Appearance.coloured_bbcode(
		_from_text(entry), entry.get("from_colour"))).replace(
		"\u0002", Appearance.escape_bbcode(Protocol.as_string(entry.get("message"))))


## 채팅 보낸 이 이름. 없으면 "?"
func _from_text(entry: Dictionary) -> String:
	var name := _translator.text_of(entry.get("from"))
	return "?" if name.is_empty() else name


func _line_of(entry: Dictionary) -> String:
	match Protocol.as_string(entry.get("kind")):
		"transcript":
			return DialogueModal.line_text(
				Protocol.as_dict(entry.get("line")), entry.get("speaker"), _translator)
		"text":
			return _translator.pick(entry.get("text"))
	if Protocol.as_string(entry.get("kind")) == "chat":
		var key := ("ui.chat.line_whisper"
			if Protocol.as_string(entry.get("chat_channel")) == Protocol.CHAT_WHISPER
			else "ui.chat.line_room")
		return _translator.t(key, {
			"from": _from_text(entry),
			"message": Protocol.as_string(entry.get("message")),
		})
	var message := ItemQuality.revealed_message(
		CarryLoad.event_message(Protocol.as_dict(entry.get("message"))))
	var text := _translator.render(message)
	# 공격 굴림은 보너스 항목별 내역을 둘째 줄로 단다(서버 8 `parts`)
	var parts := RollParts.text(message, _translator)
	if not parts.is_empty():
		text += "
" + parts
	# NPC 외침(category dialogue)은 말한 이를 `params.speaker` 로 싣는다
	var speaker: Variant = Protocol.as_dict(message.get("params")).get("speaker")
	if speaker == null or text.is_empty():
		return text
	return _translator.t("ui.log.speaker_line", {
		"speaker": _translator.pick(speaker), "text": text,
	})


func _on_filter_pressed(channel: String) -> void:
	select_filter(channel)


func _on_locale_changed(_locale: String) -> void:
	apply_texts()
