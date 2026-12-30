extends CanvasLayer

## 게임 화면 위의 덮개. 눌러 고르기, 끌어 옮기기, 자르는 영역 표시를 맡는다. 찍을 때는 숨긴다.

const STAGE := preload("res://scenes/photo/photo_stage.gd")
const SELECT_COLOUR := Color("fff176")
const DROP_COLOUR := Color("80e27e")
const REFUSE_COLOUR := Color("ef5350")
const CROP_COLOUR := Color("4fc3f7")

## 고른 것 {id, prop}. 빈 사전이면 고른 것이 없다
signal picked(target: Dictionary)
signal dropped(target: Dictionary, cell: Vector2i)
signal key_pressed(event: InputEventKey)

var stage: STAGE = null
var selection: Dictionary = {}
## 표시할 자르는 영역. 이름 → [x1, y1, x2, y2]
var crops: Dictionary = {}
## 참이면 누르기와 키를 게임 화면에 그대로 넘긴다
var pass_through := false:
	set(value):
		pass_through = value
		_area.mouse_filter = Control.MOUSE_FILTER_IGNORE if value else Control.MOUSE_FILTER_STOP

var _area := Control.new()
var _dragging := false
var _target: Variant = null


func _ready() -> void:
	layer = 120
	_area.set_anchors_preset(Control.PRESET_FULL_RECT)
	_area.gui_input.connect(_on_gui_input)
	_area.draw.connect(_draw_area)
	add_child(_area)


func _process(_delta: float) -> void:
	_area.queue_redraw()


func _input(event: InputEvent) -> void:
	if pass_through or not visible:
		return
	if event is InputEventKey:
		var key: InputEventKey = event
		if key.pressed and not key.echo:
			key_pressed.emit(key)
	if not event is InputEventMouse:
		get_viewport().set_input_as_handled()


func _on_gui_input(event: InputEvent) -> void:
	if not stage.ready_scene:
		return
	if event is InputEventMouseButton:
		var button: InputEventMouseButton = event
		if button.button_index != MOUSE_BUTTON_LEFT:
			return
		if button.pressed:
			selection = stage.hit(button.position)
			_dragging = not selection.is_empty()
			_target = null
			picked.emit(selection)
		elif _dragging:
			_dragging = false
			if _target is Vector2i and _can_drop(_target):
				dropped.emit(selection, _target)
	elif event is InputEventMouseMotion and _dragging:
		var cell: Variant = stage.cell_at((event as InputEventMouseMotion).position)
		_target = cell if cell != _cell_of_selection() else null


func _cell_of_selection() -> Variant:
	if selection.is_empty():
		return null
	var id := Protocol.as_string(selection.get("id"))
	return stage.prop_cell(id) if Protocol.as_bool(selection.get("prop")) else stage.cell_of(id)


## 사람과 몬스터는 막힌 칸에 설 수 없다. 물건과 장식은 어디든 놓는다.
func _can_drop(cell: Vector2i) -> bool:
	return Protocol.as_bool(selection.get("prop")) or not stage.is_blocked(cell) \
		or stage.entity(Protocol.as_string(selection.get("id"))).get("kind") == ActionRules.KIND_OBJECT


func _draw_area() -> void:
	for name: Variant in crops:
		var box := Protocol.as_array(crops[name])
		var from := Vector2(Protocol.as_float(box[0]), Protocol.as_float(box[1]))
		var to := Vector2(Protocol.as_float(box[2]), Protocol.as_float(box[3]))
		_area.draw_rect(Rect2(from, to - from), CROP_COLOUR, false, 2.0)
	if not stage.ready_scene:
		return
	var at: Variant = null if stage.covers_room() else _cell_of_selection()
	if at is Vector2i:
		_outline(at, SELECT_COLOUR)
	if _dragging and _target is Vector2i:
		_outline(_target, DROP_COLOUR if _can_drop(_target) else REFUSE_COLOUR)


func _outline(cell: Vector2i, colour: Color) -> void:
	var points := stage.diamond(cell)
	points.append(points[0])
	_area.draw_polyline(points, colour, 3.0)
