class_name DialogueChoices
extends RefCounted

## 대화 창의 선택지 칸. 단추 만들기, 물건 아이콘, 온전한 줄까지만 보이기를 맡는다. 어느 줄을 보일지는
## `DialogueTopics` 가 정한다.
##
## 줄이 칸을 넘치면 칸 높이를 온전히 들어가는 줄까지로 줄인다. 줄 높이가 모두 같으면(상점 목록) 한 줄씩
## 굴러가므로 어디서 멈춰도 줄이 잘리지 않는다.

## 선택지 단추의 위아래 안쪽 여백(테마 Button 은 6)
const PADDING_Y := 3.0
## 상점 목록 줄의 아이템 아이콘 한 변. 선택지 줄 높이에 맞춘다
const ICON := 24
const STATES: Array[String] = ["normal", "hover", "pressed", "disabled", "focus"]
## 이 대화에서 이미 고른 답의 글자색
const ASKED := Color(0.60, 0.56, 0.50)
## 주제 줄과 연 주제 이름의 색
const TOPIC := Color(0.83, 0.66, 0.29)

## 마지막으로 누른 줄을 마우스(손가락)로 눌렀는가
var by_mouse := false

var _box: VBoxContainer
var _scroll: ScrollContainer
## 칸을 감싸 아래 나머지를 비우는 여백
var _pane: MarginContainer
var _styles: Dictionary = {}


func _init(box: VBoxContainer, scroll: ScrollContainer, pane: MarginContainer) -> void:
	_box = box
	_scroll = scroll
	_pane = pane
	for state: String in STATES:
		var style: StyleBox = box.get_theme_stylebox(state, "Button").duplicate()
		style.content_margin_top = PADDING_Y
		style.content_margin_bottom = PADDING_Y
		_styles[state] = style


## 줄을 새로 그린다. 물건 목록(아이콘이 있는 줄이 하나라도 있다)이면 참이다. 물건 목록에는 번호를 달지 않는다.
func render(
	transcript: DialogueTranscript, topics: DialogueTopics, translator: TranslatorService, pick: Callable
) -> bool:
	# 높이를 맞출 때 지울 단추가 세어지지 않게 먼저 뗀다
	for child: Node in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	var enabled := transcript.choices_enabled()
	var art := icons(transcript.choices)
	var items := art.any(func(icon: Texture2D) -> bool: return icon != null)
	var asked := {} if items else transcript.asked_texts(translator)
	var line := 0
	for row: Dictionary in topics.rows():
		line += 1
		var icon: Texture2D = null
		var text := "0  " + translator.t("ui.dialogue.back")
		var colour: Variant = null
		if row.has("number"):
			var at := Protocol.as_int(row["number"]) - 1
			icon = art[at]
			text = translator.text_of(transcript.choices[at].get("text"))
			colour = ASKED if asked.has(text) else null
			text = text if items else "%d  %s" % [line, text]
		elif row.has("topic"):
			colour = TOPIC
			text = "%d  %s" % [line, translator.t("ui.dialogue.topic", {
				"name": translator.text_of(topics.name_of(Protocol.as_string(row["topic"]))), "count": row["count"]})]
		_add(text, icon, colour, enabled, pick.bind(line))
	return items


func _add(text: String, icon: Texture2D, colour: Variant, enabled: bool, on_pressed: Callable) -> void:
	var button := Button.new()
	button.custom_minimum_size.y = TextSize.MIN_TOUCH
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.text = text
	button.disabled = not enabled
	# 상점·매입 줄은 아이템 아이콘을 글자 왼쪽에 둔다. 없으면 글자만이다
	button.icon = icon
	button.add_theme_constant_override("icon_max_width", ICON)
	button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for state: String in _styles:
		var style: StyleBox = _styles[state]
		button.add_theme_stylebox_override(state, style)
	button.button_down.connect(func() -> void: by_mouse = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT))
	button.pressed.connect(on_pressed)
	if colour is Color:
		var tint: Color = colour
		button.add_theme_color_override("font_color", tint)
	_box.add_child(button)


## 칸에 쓸 수 있는 높이 `room` 에 맞춘다.
func fit(room: float) -> void:
	var heights: Array[float] = []
	for child: Node in _box.get_children():
		heights.append((child as Control).get_combined_minimum_size().y)
	var gap := float(_box.get_theme_constant(&"separation"))
	_pane.add_theme_constant_override("margin_bottom", roundi(room - whole_height(heights, gap, room)))
	_scroll.get_v_scroll_bar().step = row_step(heights, gap)


## 높이 `room` 안에 위에서부터 온전히 들어가는 줄들의 높이. 다 들어가거나 한 줄도 들어가지 않으면 `room` 이다.
static func whole_height(heights: Array[float], gap: float, room: float) -> float:
	var used := -gap
	for height: float in heights:
		if used + gap + height > room:
			return used if used > 0.0 else room
		used += gap + height
	return room


## 한 번에 굴리는 단위. 줄 높이가 모두 같으면 한 줄, 아니면 1 이다.
static func row_step(heights: Array[float], gap: float) -> float:
	for height: float in heights:
		if height != heights[0]:
			return 1.0
	return heights[0] + gap if not heights.is_empty() else 1.0


## 선택지마다 글자 왼쪽 아이콘. 한 줄이라도 아이콘이 있으면 없는 줄(돌아가기 등)은 같은 크기의
## 빈 그림을 받아 글 시작 위치가 모든 줄에서 같다. 아이콘이 하나도 없으면 모두 null 이다.
static func icons(choices: Array) -> Array[Texture2D]:
	var out: Array[Texture2D] = []
	var any := false
	for choice: Variant in choices:
		var icon := IconSheet.texture_of(ItemIcons.number_of_text(Protocol.as_dict(choice).get("text")))
		any = any or icon != null
		out.append(icon)
	if any:
		for i: int in out.size():
			if out[i] == null:
				out[i] = IconSheet.blank()
	return out
