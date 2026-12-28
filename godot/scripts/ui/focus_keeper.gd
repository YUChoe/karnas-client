class_name FocusKeeper
extends Control

## 창 안의 패드 포커스(게임패드 design 5절). 창마다 하나 붙이고 화면 파일에는 연결만 둔다.
##
## - 패드로 창을 열면 `first` 가 준 컨트롤에 포커스를 둔다. 닫으면 연 때의 포커스로 돌려놓는다
## - 포커스가 창 밖으로 나가거나(엔진 포커스 이동) 목록을 다시 그려 사라지면 되찾는다. 같은 `pad_key`
##   메타의 컨트롤, 없으면 같은 종류(`pad_key` 의 `:` 앞)에서 마지막 자리에 가장 가까운 것, 없으면 `first` 다
## - 포커스를 옮긴 직후 `GUARD_MS` 동안 패드 A 를 받지 않는다. 창을 연 A, 물건이 사라져 이웃 칸으로
##   옮긴 뒤 연달아 누른 A 가 다른 것을 누르지 않게 한다
## - `pad_focus_only` 메타가 참인 컨트롤(아이템 칸 등)은 패드를 쓸 때만 포커스를 받는다. 마우스·키보드
##   동작은 그대로다
## - `pad_no_auto` 메타가 참인 컨트롤(버리기 등)로는 저절로 옮기지 않는다. 사람이 방향으로 가서 누를 때만 된다
## - 수량 상자(SpinBox)에 포커스가 있으면 방향 패드 왼쪽·오른쪽으로 값을 바꾼다
## - 포커스 테두리와 아래 안내 줄은 패드를 쓸 때만 그린다(이 컨트롤이 창 위에 겹쳐 그린다)

const GUARD_MS := 300
const GOLD := Color(0.95, 0.78, 0.32)
const BACK := Color(0.08, 0.06, 0.05, 0.9)
const FONT_SIZE := 14

## 지금 시각(ms). 테스트가 바꾼다
var now_ms: Callable = Callable(Time, "get_ticks_msec")
## 포커스를 둘 첫 컨트롤. null 이면 포커스를 두지 않는다
var first: Callable = Callable()
## 아래 안내 줄 문구. 비면 그리지 않는다. 창마다 정한다
var hint: Callable = Callable()

var _window: Control = null
var _was_open := false
var _return_to: Control = null
var _last_key := ""
var _last_center := Vector2.ZERO
var _guard_until := 0
## 트리 밖(단위 시험)에서 쓰는 포커스. 트리 안에서는 뷰포트의 포커스를 본다
var _current: Control = null


## 창에 붙인다. 창의 자식이 되고 창 위에 겹쳐 그린다.
static func attach(window: Control, first_control: Callable, hint_text: Callable = Callable()) -> FocusKeeper:
	var keeper := FocusKeeper.new()
	keeper.name = "FocusKeeper"
	keeper.first = first_control
	keeper.hint = hint_text
	keeper._window = window
	window.add_child(keeper)
	return keeper


func _ready() -> void:
	top_level = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 100
	set_process(true)


## 포커스를 옮기고 잠깐 A 를 받지 않는다.
func focus_to(control: Control) -> void:
	if control == null or not shown(control):
		return
	if control.get_meta("pad_focus_only", false):
		control.focus_mode = Control.FOCUS_ALL
	if control.is_inside_tree():
		control.grab_focus()
	_current = control
	_remember(control)
	_guard_until = _now() + GUARD_MS


## 지금 포커스가 있는 컨트롤.
func current_focus() -> Control:
	if is_inside_tree() and get_viewport() != null:
		return get_viewport().gui_get_focus_owner()
	return _current if is_instance_valid(_current) and not _current.is_queued_for_deletion() else null


## 보이는가. 트리 밖(단위 시험)에서는 자기와 조상의 `visible` 을 본다.
static func shown(control: Control) -> bool:
	if control.is_inside_tree():
		return control.is_visible_in_tree()
	var node: Node = control
	while node != null:
		if node is CanvasItem and not (node as CanvasItem).visible:
			return false
		node = node.get_parent()
	return true


## 지금 A 를 받지 않는 동안인가. 테스트가 쓴다.
func guarded() -> bool:
	return _now() < _guard_until


func window() -> Control:
	return _window


func _process(_delta: float) -> void:
	tick()


## 한 프레임. 열림·닫힘, 포커스 되찾기, 패드 전용 칸, 테두리. 테스트가 직접 부른다.
func tick() -> void:
	if _window == null:
		return
	var open := shown(_window)
	var viewport := get_viewport() if is_inside_tree() else null
	if open and not _was_open:
		_return_to = current_focus()
		_last_key = ""
		if PadInput.using_pad:
			_refocus()
	elif not open and _was_open:
		if PadInput.using_pad and is_instance_valid(_return_to) and shown(_return_to):
			if _return_to.is_inside_tree():
				_return_to.grab_focus()
			_current = _return_to
		_return_to = null
	_was_open = open
	if not open:
		return
	_apply_focus_modes()
	if PadInput.using_pad and PadDialogs.top(viewport) == null:
		var focus := current_focus()
		if focus != null and _window.is_ancestor_of(focus) and shown(focus):
			_remember(focus)
		else:
			_refocus()
	queue_redraw()


func _input(event: InputEvent) -> void:
	if _window == null or not _window.is_visible_in_tree() or not PadInput.is_pad_event(event):
		return
	if event.is_action("ui_accept") and guarded():
		get_viewport().set_input_as_handled()
		return
	var focus := get_viewport().gui_get_focus_owner()
	var spin := _spin_of(focus)
	if spin != null and event.is_action("ui_accept"):
		get_viewport().set_input_as_handled()  # 수량 칸을 글자 편집으로 열지 않는다
		return
	if spin != null and (event.is_action("ui_up") or event.is_action("ui_down")):
		# 수량 상자는 위아래(뗌 포함)로 값을 바꾸므로 포커스 이동을 여기서 하고 상자에는 넘기지 않는다
		var next := neighbour(spin, -1.0 if event.is_action("ui_up") else 1.0) if event.is_pressed() else null
		if next != null:
			focus_to(next)
			_guard_until = 0
		get_viewport().set_input_as_handled()
		return
	if spin != null and (event.is_action("ui_left") or event.is_action("ui_right")):
		if event.is_pressed():
			spin.value += spin.step * (1.0 if event.is_action("ui_right") else -1.0)
		get_viewport().set_input_as_handled()


## 마지막 자리를 기억한다.
func _remember(control: Control) -> void:
	_last_key = str(control.get_meta("pad_key", ""))
	_last_center = control.get_global_rect().get_center()


## 사라진 포커스를 되찾는다.
func _refocus() -> void:
	var target: Control = null
	if not _last_key.is_empty():
		target = find_key(_last_key, true)
		if target == null:
			target = nearest(_last_key.get_slice(":", 0) + ":", _last_center, true)
	if target == null and first.is_valid():
		var picked: Variant = first.call()
		if picked is Control:
			target = picked
	if target != null:
		focus_to(target)


## `pad_key` 가 그것인 보이는 컨트롤.
func find_key(key: String, auto: bool = false) -> Control:
	for control: Control in _keyed(auto):
		if str(control.get_meta("pad_key")) == key:
			return control
	return null


## `pad_key` 가 `prefix` 로 시작하는 것 가운데 `point` 에 가장 가까운 보이는 컨트롤.
func nearest(prefix: String, point: Vector2, auto: bool = false) -> Control:
	var best: Control = null
	var best_gap := INF
	for control: Control in _keyed(auto):
		if not str(control.get_meta("pad_key")).begins_with(prefix):
			continue
		var gap := control.get_global_rect().get_center().distance_to(point)
		if gap < best_gap:
			best_gap = gap
			best = control
	return best


## `auto` 면 저절로 옮길 곳만(`pad_no_auto` 빼고).
func _keyed(auto: bool = false) -> Array[Control]:
	var out: Array[Control] = []
	for node: Node in _window.find_children("*", "Control", true, false):
		var control: Control = node
		if auto and control.get_meta("pad_no_auto", false):
			continue
		if control.has_meta("pad_key") and shown(control) and not control.is_queued_for_deletion() \
				and (control.focus_mode != Control.FOCUS_NONE or (PadInput.using_pad and control.get_meta("pad_focus_only", false))):
			out.append(control)
	return out


## 패드 전용 칸은 패드를 쓸 때만 포커스를 받는다.
func _apply_focus_modes() -> void:
	var mode := Control.FOCUS_ALL if PadInput.using_pad else Control.FOCUS_NONE
	for node: Node in _window.find_children("*", "Control", true, false):
		var control: Control = node
		if control.get_meta("pad_focus_only", false) and control.focus_mode != mode:
			control.focus_mode = mode


## 창 안에서 `from` 의 위(-1)·아래(+1)로 가장 가까운, 포커스를 받는 컨트롤. 옆으로 벗어난 만큼 멀게 친다.
func neighbour(from: Control, direction: float) -> Control:
	var origin := from.get_global_rect().get_center()
	var best: Control = null
	var best_score := INF
	for node: Node in _window.find_children("*", "Control", true, false):
		var control: Control = node
		if control == from or from.is_ancestor_of(control) or control.focus_mode == Control.FOCUS_NONE \
				or not shown(control) or control is SpinBox:
			continue
		var offset := control.get_global_rect().get_center() - origin
		if offset.y * direction <= 4.0:
			continue
		var score := absf(offset.y) + absf(offset.x) * 2.0
		if score < best_score:
			best_score = score
			best = control
	return best


static func _spin_of(control: Control) -> SpinBox:
	if control == null:
		return null
	if control is SpinBox:
		return control as SpinBox
	var parent := control.get_parent()
	return parent as SpinBox if parent is SpinBox else null


func _draw() -> void:
	if not PadInput.using_pad or _window == null or not _window.is_visible_in_tree():
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus != null and _window.is_ancestor_of(focus) and focus.is_visible_in_tree():
		var target := focus
		var spin := _spin_of(focus)
		if spin != null:
			target = spin
		var rect := target.get_global_rect().grow(3.0)
		draw_rect(rect, GOLD, false, 2.0)
		draw_colored_polygon(PackedVector2Array([rect.position + Vector2(-10, rect.size.y / 2 - 6),
			rect.position + Vector2(-3, rect.size.y / 2), rect.position + Vector2(-10, rect.size.y / 2 + 6)]), GOLD)
	var text: String = str(hint.call()) if hint.is_valid() else ""
	if text.is_empty():
		return
	var font := get_theme_default_font()
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x + 20.0
	var area := _window.get_global_rect()
	var box := Rect2(area.get_center().x - width / 2.0, area.end.y + 2.0, width, 24.0)
	var style := StyleBoxFlat.new()
	style.bg_color = BACK
	style.border_color = GOLD
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	draw_style_box(style, box)
	draw_string(font, box.position + Vector2(10, 17), text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color.WHITE)


func _now() -> int:
	return Protocol.as_int(now_ms.call())
