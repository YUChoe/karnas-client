class_name AboutScreen
extends Control

## 정보 창. 게임 이름·판·제작사·저작권 줄, 쓴 아셋의 출처와 라이선스, Godot 엔진 표기를 보인다.
##
## 모든 화면 위 모달이다. 로그인 화면과 설정 화면의 [정보] 단추가 열고, 로그인 전에도 볼 수 있다.
## 목록은 `CreditsCatalog`(아셋 출처 파일에서 만든 credits.json)를 그대로 그린다. 항목을 누르면 같은 창에서
## 라이선스 원문을 읽는다. 긴 원문은 줄 묶음마다 Label 하나로 나눠 그린다.
##
## 열려 있는 동안 키는 모두 여기서 끝난다. 뒤 화면의 입력창이나 단축키로 새지 않는다. 방향키·PageUp·
## PageDown·Home·End 로 굴리고 Esc 로 원문에서 목록으로, 목록에서 닫기로 간다. 마우스는 휠과 끌기,
## 터치는 끌기로 굴린다(터치 화면에서는 ScrollContainer 가 끌기를 맡는다).

signal open_changed(open: bool)

const STUDIO := "noizze games"
## 저장소에 저작권 줄이 따로 없어 제작사 이름과 첫 공개 연도로 둔다
const COPYRIGHT := "© 2026 noizze games"
const ENGINE_LICENCE_URL := "https://godotengine.org/license"
## 창 크기. 화면의 94% 와 최대 크기 중 작은 쪽(상태 창과 같다)
const FILL := 0.94
const MAX_SIZE := Vector2(960, 680)
## 원문을 나눠 그리는 줄 수. Label 하나가 너무 길어지지 않게 한다
const CHUNK_LINES := 40
const KEY_STEP := 48
const HEADING := Color(0.82, 0.71, 0.48)
const MUTED := Color(1, 1, 1, 0.7)

@onready var _frame: PanelContainer = %Frame
@onready var _title: Label = %AboutTitle
@onready var _list_button: Button = %ListButton
@onready var _close: Button = %AboutClose
@onready var _scroll: ScrollContainer = %Scroll
@onready var _content: VBoxContainer = %Content
@onready var _text_scroll: ScrollContainer = %TextScroll
@onready var _text_content: VBoxContainer = %TextContent

var _translator: TranslatorService = null
var _catalog: CreditsCatalog = null
## 목록을 다시 그려야 하는가(처음, 언어 바뀜)
var _dirty := true
## 끌어 굴리는 중인가(터치 화면이 아닐 때 마우스 왼쪽 단추)
var _dragging := false
## 출처 주소를 여는 함수. 시험이 바꿔 넘어가는 주소를 본다
var url_opener: Callable = CreditsCatalog.open_url


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	resized.connect(_fit)
	_fit()
	_close.pressed.connect(close)
	_list_button.pressed.connect(show_list)
	# 마우스·키보드는 포커스 없이 쓰고 패드는 단추와 링크로 포커스를 옮긴다(FocusKeeper, 게임패드 4단계)
	_close.set_meta("pad_focus_only", true)
	_list_button.set_meta("pad_focus_only", true)
	_scroll.gui_input.connect(_on_scroll_input.bind(_scroll))
	_text_scroll.gui_input.connect(_on_scroll_input.bind(_text_scroll))


func bind(translator: TranslatorService, catalog: CreditsCatalog = null) -> void:
	_translator = translator
	_catalog = catalog if catalog != null else CreditsCatalog.load_default()
	_translator.locale_changed.connect(func(_locale: String) -> void:
		_dirty = true
		apply_texts()
		if visible and _scroll.visible:
			_render_list())
	apply_texts()


func apply_texts() -> void:
	if _translator == null:
		return
	_list_button.text = _translator.t("ui.about.back_to_list")
	_close.text = _translator.t("ui.about.close")
	if _scroll.visible:
		_title.text = _translator.t("ui.about.title")


func is_open() -> bool:
	return visible


func open() -> void:
	if visible:
		return
	if is_inside_tree():
		# 뒤 화면의 입력창이 포커스를 쥐고 있으면 키가 그리로 간다
		get_viewport().gui_release_focus()
	visible = true
	_fit()
	show_list()
	_scroll.scroll_vertical = 0
	open_changed.emit(true)


func close() -> void:
	if not visible:
		return
	visible = false
	_dragging = false
	open_changed.emit(false)


## Esc. 원문을 보고 있으면 목록으로, 아니면 닫는다.
func handle_escape() -> bool:
	if not visible:
		return false
	if _text_scroll.visible:
		show_list()
	else:
		close()
	return true


func show_list() -> void:
	if _dirty:
		_render_list()
	_scroll.visible = true
	_text_scroll.visible = false
	_list_button.visible = false
	if _translator != null:
		_title.text = _translator.t("ui.about.title")


## 원문 하나를 같은 창에서 보인다. 목록의 굴린 자리는 그대로 남는다.
func show_text(title: String, body: String) -> void:
	_clear(_text_content)
	var lines := body.split("\n")
	for start: int in range(0, lines.size(), CHUNK_LINES):
		var chunk := "\n".join(lines.slice(start, start + CHUNK_LINES))
		_text_content.add_child(_label(chunk, 14, Color.WHITE))
	_title.text = title
	_scroll.visible = false
	_text_scroll.visible = true
	_text_scroll.scroll_vertical = 0
	_list_button.visible = true


## 목록에 보이는 아셋 항목 수
func entry_count() -> int:
	return _catalog.entries.size() if _catalog != null else 0


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if PadInput.is_pad_event(event):
		# 패드: B 는 Esc 와 같고 LB·RB 는 한 쪽씩. 방향은 엔진 포커스 이동(링크·버튼), 오른쪽 스틱은 굴리기(FocusKeeper)
		if event.is_action_pressed(KeyBindings.CLOSE):
			handle_escape()
		elif event.is_action_pressed(PadInput.PREV):
			_scroll_by_key(KEY_PAGEUP)
		elif event.is_action_pressed(PadInput.NEXT):
			_scroll_by_key(KEY_PAGEDOWN)
		elif event.is_action("ui_accept") or event.is_action("ui_up") or event.is_action("ui_down") \
				or event.is_action("ui_left") or event.is_action("ui_right"):
			return
		get_viewport().set_input_as_handled()
		return
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if key.pressed:
		if event.is_action_pressed(KeyBindings.CLOSE):
			handle_escape()
		else:
			_scroll_by_key(key.keycode)
	get_viewport().set_input_as_handled()


func _scroll_by_key(keycode: Key) -> void:
	var scroll := _text_scroll if _text_scroll.visible else _scroll
	var page := int(scroll.size.y * 0.9)
	match keycode:
		KEY_UP:
			scroll.scroll_vertical -= KEY_STEP
		KEY_DOWN:
			scroll.scroll_vertical += KEY_STEP
		KEY_PAGEUP:
			scroll.scroll_vertical -= page
		KEY_PAGEDOWN, KEY_SPACE:
			scroll.scroll_vertical += page
		KEY_HOME:
			scroll.scroll_vertical = 0
		KEY_END:
			scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)


## 마우스로 끌어 굴린다. 터치 화면에서는 ScrollContainer 가 직접 끌기를 맡으므로 겹치지 않게 비켜 간다.
func _on_scroll_input(event: InputEvent, scroll: ScrollContainer) -> void:
	if DisplayServer.is_touchscreen_available():
		return
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_LEFT:
			_dragging = button.pressed
	elif event is InputEventMouseMotion and _dragging:
		var motion := event as InputEventMouseMotion
		if motion.button_mask & MOUSE_BUTTON_MASK_LEFT:
			scroll.scroll_vertical -= int(motion.relative.y)
		else:
			_dragging = false


func _fit() -> void:
	if _frame == null:
		return
	_frame.size = Vector2(minf(size.x * FILL, MAX_SIZE.x), minf(size.y * FILL, MAX_SIZE.y))
	_frame.position = ((size - _frame.size) / 2.0).floor()


func _render_list() -> void:
	if _translator == null or _catalog == null:
		return
	_dirty = false
	_clear(_content)
	var game := Protocol.as_string(ProjectSettings.get_setting("application/config/name"))
	_content.add_child(_label(game, 22, HEADING))
	_content.add_child(_label(_t("ui.about.version", {"version": BuildInfo.load_current().short_label()}), 14, MUTED))
	_content.add_child(_label(_t("ui.about.made_by", {"studio": STUDIO}), 15, Color.WHITE))
	_content.add_child(_label(COPYRIGHT, 15, Color.WHITE))
	for kind: String in _catalog.kinds():
		_add_heading(_t("ui.about.kind.%s" % kind))
		for entry: Dictionary in _catalog.of_kind(kind):
			_add_entry(entry)
	_add_engine()


func _add_heading(text: String) -> void:
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 10)
	_content.add_child(gap)
	_content.add_child(_label(text, 18, HEADING))
	_content.add_child(HSeparator.new())


func _add_entry(entry: Dictionary) -> void:
	var asset := Protocol.as_string(entry.get("asset"))
	_content.add_child(_label(asset, 16, Color.WHITE))
	var lines: Array[String] = [
		_t("ui.about.by", {"author": Protocol.as_string(entry.get("author"))}),
		_t("ui.about.licence", {"licence": Protocol.as_string(entry.get("license"))}),
	]
	for line: Variant in Protocol.as_array(entry.get("copyright")):
		lines.append(Protocol.as_string(line))
	var changes := Protocol.as_string(entry.get("changes"))
	if not changes.is_empty():
		lines.append(_t("ui.about.changes", {"changes": changes}))
	var ai := Protocol.as_string(entry.get("ai"))
	if not ai.is_empty():
		lines.append(_t("ui.about.ai", {"ai": ai}))
	_content.add_child(_label("\n".join(lines), 14, MUTED))

	var links := _links_row()
	links.add_child(_link(Protocol.as_string(entry.get("source"))))
	var licence_url := Protocol.as_string(entry.get("license_url"))
	if not licence_url.is_empty():
		links.add_child(_link(licence_url))
	var text := _catalog.licence_text(entry)
	if not text.is_empty():
		links.add_child(_button(_t("ui.about.read_licence"), show_text.bind(asset, text),
			"ReadLicence " + asset.validate_node_name()))


func _add_engine() -> void:
	_add_heading(_t("ui.about.engine"))
	_content.add_child(_label(CreditsCatalog.engine_heading(), 14, Color.WHITE))
	_content.add_child(_label(_t("ui.about.engine_note"), 14, MUTED))
	var links := _links_row()
	links.add_child(_link(ENGINE_LICENCE_URL))
	var engine := _t("ui.about.engine_licence")
	links.add_child(_button(engine, func() -> void: show_text(engine, Engine.get_license_text()), "EngineLicence"))
	var parts := _t("ui.about.engine_components")
	links.add_child(_button(parts, func() -> void: show_text(parts, CreditsCatalog.engine_components_text()),
		"EngineComponents"))
	var texts := _t("ui.about.engine_licences")
	links.add_child(_button(texts, func() -> void: show_text(texts, CreditsCatalog.engine_licences_text()),
		"EngineLicences"))
	var tail := Control.new()
	tail.custom_minimum_size = Vector2(0, 8)
	_content.add_child(tail)


func _links_row() -> HFlowContainer:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 12)
	_content.add_child(row)
	return row


func _label(text: String, font_size: int, colour: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	return label


## 출처 주소. 눌러서 브라우저로 연다. http·https 가 아니면 글자로만 보인다.
func _link(url: String) -> Control:
	if not CreditsCatalog.is_openable_url(url):
		return _label(url, 14, MUTED)
	var link := LinkButton.new()
	link.text = url
	link.tooltip_text = url
	link.focus_mode = Control.FOCUS_NONE
	link.set_meta("pad_focus_only", true)
	link.add_theme_font_size_override("font_size", 14)
	link.name = "Link " + url.validate_node_name()
	link.pressed.connect(func() -> void: url_opener.call(url))
	return link


## 이름은 캡처 장면이 단추를 찾는 데 쓴다
func _button(text: String, action: Callable, node_name: String) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.set_meta("pad_focus_only", true)
	button.pressed.connect(action)
	return button


func _clear(box: Container) -> void:
	for child: Node in box.get_children():
		box.remove_child(child)
		child.queue_free()


func _t(key: String, params: Dictionary = {}) -> String:
	return _translator.t(key, params)
