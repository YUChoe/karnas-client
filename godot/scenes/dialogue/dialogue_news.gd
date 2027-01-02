class_name DialogueNews
extends PanelContainer

## 소식 줄. 대화 창이 로그를 덮는 동안, 대화를 시작한 뒤에 로그에 온 줄(채팅 포함)의 마지막 몇 줄을 가운데
## 영역 왼쪽 위에 보인다. 온 줄이 없으면 [말하기] 단추만 남는다. 로그 탭이 창 밑에 있어 마우스로 말하기 줄을
## 열 곳이 이 단추뿐이다. 단추는 포커스를 받지 않는다(방향키는 선택지를 옮긴다).

const ROWS := 3
const WIDTH := 560.0
const MARGIN := Vector2(8, 6)
const BACK := Color(0.09, 0.08, 0.07, 0.72)

var _modal: DialogueModal = null
var _log: EventLog = null
var _translator: TranslatorService = null
var _rows := VBoxContainer.new()
var _speak := Button.new()


static func attach(
	modal: DialogueModal, log: EventLog, translator: TranslatorService, speak: Callable
) -> DialogueNews:
	var news := DialogueNews.new()
	news.name = "DialogueNews"
	news._modal = modal
	news._log = log
	news._translator = translator
	modal.add_child(news)
	news._speak.pressed.connect(speak)
	log.news_changed.connect(news.refresh)
	modal.open_changed.connect(func(_open: bool) -> void: news.refresh())
	translator.locale_changed.connect(func(_locale: String) -> void: news.refresh())
	return news


func _init() -> void:
	position = MARGIN
	var back := StyleBoxFlat.new()
	back.bg_color = BACK
	back.set_content_margin_all(6.0)
	back.set_corner_radius_all(4)
	add_theme_stylebox_override("panel", back)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	add_child(line)
	_rows.name = "NewsRows"
	_rows.custom_minimum_size.x = WIDTH
	_rows.add_theme_constant_override("separation", 0)
	line.add_child(_rows)
	for i: int in ROWS:
		var label := Label.new()
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		TextSize.apply(label, ItemCell.SMALL_FONT)
		_rows.add_child(label)
	_speak.name = "SpeakButton"
	_speak.focus_mode = Control.FOCUS_NONE
	_speak.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(_speak)


## 지금 보이는 줄. 오래된 것부터다.
func shown_lines() -> Array[String]:
	var out: Array[String] = []
	for label: Label in _rows.get_children():
		if label.visible:
			out.append(label.text)
	return out


func refresh() -> void:
	if not _modal.is_open():
		return
	_speak.text = _translator.t("ui.dialogue.speak")
	var lines := _log.news(ROWS)
	_rows.visible = not lines.is_empty()
	for i: int in ROWS:
		var label: Label = _rows.get_child(i)
		label.visible = i < lines.size()
		label.text = lines[i] if label.visible else ""
	# 열린 목록 패널의 머리를 덮지 않는다
	var panel := _modal.get_parent().get_node_or_null("ListPanel") as Control
	position.x = MARGIN.x + (ListPanel.WIDTH if panel != null and panel.visible else 0.0)
	reset_size()
