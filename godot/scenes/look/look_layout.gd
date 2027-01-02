class_name LookLayout
extends RefCounted

## 외형 화면의 노드 배치(목업 1 만들기, 목업 2 바꾸기). 코드로 짓고 노드 참조를 Dictionary 로 돌려준다.
## 문구는 `LookModal._apply_texts` 가 채운다.

const GOLD := Color(0.83, 0.66, 0.29)
const DIM := Color(0.8, 0.76, 0.68)
const NOTICE := Color("ef9a6a")
const TITLE_SIZE := 26
## 탭 → 그 탭의 줄. 신체 5키만 고른다(옷은 입은 장비가 정한다, equip-look C2)
const TABS := {
	"head": ["hair", "beard", "hair_c"],
	"body": ["body", "skin"],
	# 줄 대신 그린 초상화 칸(`LookPortraits`)을 보인다. 서버가 `portraits` 를 알릴 때만 있다
	"portrait": [],
}
const TAB_ORDER: Array[String] = ["head", "body", "portrait"]
## 만들기 화면의 왼쪽(모양)·오른쪽(색) 줄
const CREATE_SHAPES: Array[String] = ["body", "hair", "beard"]
const CREATE_COLOURS: Array[String] = ["skin", "hair_c"]


## 막과 돌 판 창. 창 안 세로 상자를 돌려준다
static func frame(modal: Control, area: Rect2) -> VBoxContainer:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	modal.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := StonePanel.new()
	modal.add_child(panel)
	# 부모에 붙인 뒤 비율과 여백을 함께 정한다. 비율만 바꾸면 이전 여백이 남아 창이 내용 크기로 줄어든다
	# 오른쪽·아래를 먼저 넣는다. 왼쪽·위를 먼저 넣으면 아직 0 인 맞은편 비율에 눌려 0 이 된다
	panel.set_anchor_and_offset(SIDE_RIGHT, area.end.x, 0.0)
	panel.set_anchor_and_offset(SIDE_BOTTOM, area.end.y, 0.0)
	panel.set_anchor_and_offset(SIDE_LEFT, area.position.x, 0.0)
	panel.set_anchor_and_offset(SIDE_TOP, area.position.y, 0.0)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	return box


static func label(colour: Color = Color.WHITE, font_size: int = 0, wrap: bool = false) -> Label:
	var node := Label.new()
	if colour != Color.WHITE:
		node.add_theme_color_override("font_color", colour)
	if font_size > 0:
		TextSize.apply(node, font_size)
	if wrap:
		node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return node


## name: 노드 이름. 캡처 도구(`press` 단계)가 이 이름으로 누른다
static func button(parent: Control, callback: Callable, name: String = "") -> Button:
	var node := Button.new()
	if not name.is_empty():
		node.name = name
	node.pressed.connect(callback)
	parent.add_child(node)
	return node


## 만들기 화면. refs: title, subtitle, shape_title, colour_title, shapes, colours, preview, note, footnote, notice,
## random, keep, confirm. 초상화를 고를 수 있으면 portrait_title, portraits
static func build_create(modal: LookModal) -> Dictionary:
	var box := frame(modal, Rect2(0.02, 0.02, 0.96, 0.96))
	var refs: Dictionary = {}
	refs["title"] = label(GOLD, TITLE_SIZE)
	refs["subtitle"] = label(DIM)
	for key: String in ["title", "subtitle"]:
		var node: Label = refs[key]
		node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(node)
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 16)
	box.add_child(body)

	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 470
	body.add_child(left)
	refs["shape_title"] = label(GOLD)
	left.add_child(refs["shape_title"])
	var shapes := LookRows.new()
	left.add_child(shapes)
	refs["shapes"] = shapes
	refs["note"] = label(DIM, 0, true)
	left.add_child(refs["note"])

	var preview := LookPreview.new()
	preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(preview)
	refs["preview"] = preview

	var right := VBoxContainer.new()
	right.custom_minimum_size.x = 360
	body.add_child(right)
	refs["colour_title"] = label(GOLD)
	right.add_child(refs["colour_title"])
	var colours := LookRows.new()
	right.add_child(colours)
	refs["colours"] = colours
	if modal.can_pick_portrait():
		refs["portrait_title"] = label(GOLD)
		right.add_child(refs["portrait_title"])
		refs["portraits"] = _portraits(modal, right)

	refs["notice"] = label(NOTICE)
	box.add_child(refs["notice"])
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	box.add_child(footer)
	refs["footnote"] = label(DIM, 0, true)
	var footnote: Label = refs["footnote"]
	footnote.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(footnote)
	refs["random"] = button(footer, modal.randomize_look, "LookRandom")
	refs["keep"] = button(footer, modal.submit.bind(true), "LookKeep")
	refs["confirm"] = button(footer, modal.submit.bind(false), "LookConfirm")
	return refs


## 바꾸기 화면. refs: title, speaker, close, line, preview, skin, tabs({tab: Button}), rows, trait, cost,
## notice, revert, cancel, apply. 초상화를 고를 수 있으면 portraits
static func build_change(modal: LookModal) -> Dictionary:
	var box := frame(modal, Rect2(0.12, 0.05, 0.76, 0.9))
	var refs: Dictionary = {}
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	box.add_child(header)
	refs["title"] = label(GOLD, 22)
	header.add_child(refs["title"])
	refs["speaker"] = label(DIM)
	var speaker: Label = refs["speaker"]
	speaker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(speaker)
	refs["close"] = button(header, modal.cancel, "LookClose")
	refs["line"] = label(Color.WHITE, 0, true)
	box.add_child(refs["line"])

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 16)
	box.add_child(body)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 300
	body.add_child(left)
	var preview := LookPreview.new()
	preview.compare = true
	preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(preview)
	refs["preview"] = preview
	var toggle := CheckButton.new()
	toggle.name = "LookToggle_skin"
	toggle.button_pressed = true
	toggle.toggled.connect(func(_on: bool) -> void: modal.refresh())
	left.add_child(toggle)
	refs["skin"] = toggle

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(right)
	var tabs := HBoxContainer.new()
	right.add_child(tabs)
	var group := ButtonGroup.new()
	var tab_buttons: Dictionary = {}
	for tab: String in TAB_ORDER:
		if tab == "portrait" and not modal.can_pick_portrait():
			continue
		var node := button(tabs, modal.show_tab.bind(tab), "LookTab_" + tab)
		node.toggle_mode = true
		node.button_group = group
		tab_buttons[tab] = node
	refs["tabs"] = tab_buttons
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(scroll)
	var rows := LookRows.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(rows)
	refs["rows"] = rows
	refs["rows_scroll"] = scroll
	if modal.can_pick_portrait():
		refs["portraits"] = _portraits(modal, right)

	refs["trait"] = label(DIM, 0, true)
	box.add_child(refs["trait"])
	refs["notice"] = label(NOTICE)
	box.add_child(refs["notice"])
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	box.add_child(footer)
	refs["cost"] = label(Color.WHITE, 0, true)
	var cost: Label = refs["cost"]
	cost.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(cost)
	refs["revert"] = button(footer, modal.revert, "LookRevert")
	refs["cancel"] = button(footer, modal.cancel, "LookCancel")
	refs["apply"] = button(footer, modal.submit.bind(false), "LookApply")
	return refs


static func _portraits(modal: LookModal, parent: Control) -> LookPortraits:
	var picker := LookPortraits.new()
	picker.picked.connect(modal.pick_portrait)
	parent.add_child(picker)
	return picker
