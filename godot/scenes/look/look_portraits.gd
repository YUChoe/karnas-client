class_name LookPortraits
extends ScrollContainer

## 외형 화면에서 그린 초상화를 고르는 칸들. 첫 칸은 외형에서 만든 내 얼굴(그림을 쓰지 않음)이다.
## 체형을 바꾸면 그 체형에 맞는 그림이 앞으로 온다. 단추 이름은 `LookPortrait_<id>`, 내 얼굴은 `LookPortrait_own`.

signal picked(id: String)

const TILE := 78.0
const RIM := 4.0
const OWN := "own"
const SELECTED := Color("e8c45c")

var _flow := HFlowContainer.new()
var _own := FaceView.new(TILE - RIM * 2.0)
var _own_name := Label.new()
## id(내 얼굴은 빈 문자열) → Button
var _tiles: Dictionary = {}
var _body := ""


func _init() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	follow_focus = true
	_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_flow.add_theme_constant_override("h_separation", 4)
	_flow.add_theme_constant_override("v_separation", 4)
	add_child(_flow)
	_add_tile("", _own)
	_own_name.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE, Control.PRESET_MODE_MINSIZE)
	_own_name.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_own_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_own_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.08, 0.066, 0.05, 0.8)
	_own_name.add_theme_stylebox_override("normal", back)
	TextSize.apply(_own_name, 12)
	_own.add_child(_own_name)
	for id: String in Portraits.table():
		var face := FaceView.new(TILE - RIM * 2.0)
		face.set_face({Faces.PORTRAIT: id})
		_add_tile(id, face)


func set_own_name(text: String) -> void:
	_own_name.text = text
	_tiles[""].tooltip_text = text


## live: 고르는 모습의 실시간 얼굴. 없으면 figure 로 굽거나 도형을 그린다
func refresh(edit: LookEdit, figure: Dictionary, live: Texture2D) -> void:
	if live != null:
		_own.show_texture(live)
	else:
		_own.set_face(figure)
	for id: String in _tiles:
		var tile: Button = _tiles[id]
		tile.set_pressed_no_signal(id == edit.portrait)
	var body := Protocol.as_string(edit.draft.get("body"))
	if body == _body:
		return
	_body = body
	var order := Portraits.ordered(body)
	for i: int in order.size():
		_flow.move_child(_tiles[order[i]], i + 1)


func _add_tile(id: String, face: FaceView) -> void:
	var tile := Button.new()
	tile.name = "LookPortrait_" + (OWN if id.is_empty() else id)
	tile.toggle_mode = true
	tile.custom_minimum_size = Vector2(TILE, TILE)
	var chosen := StyleBoxFlat.new()
	chosen.bg_color = SELECTED
	for state: String in ["pressed", "hover_pressed"]:
		tile.add_theme_stylebox_override(state, chosen)
	# 기본 포커스 테두리는 가늘어 고른 칸의 금색과 헷갈린다
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.border_color = Color.WHITE
	focus.set_border_width_all(2)
	tile.add_theme_stylebox_override("focus", focus)
	tile.pressed.connect(func() -> void: picked.emit(id))
	face.position = Vector2(RIM, RIM)
	face.size = face.custom_minimum_size
	tile.add_child(face)
	_flow.add_child(tile)
	_tiles[id] = tile
