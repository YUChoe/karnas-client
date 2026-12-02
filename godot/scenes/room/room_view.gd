class_name RoomView
extends Control

## 방 안 9x9 아이소 화면(아이소 tasks 1.7, 읽기 전용 1단계).
##
## `GameState` 만 읽는 표시 계층이다. 선택은 탐험 화면이 갖고 이 화면은 선택된
## id 를 받아 발밑 고리로 보인다. 엔티티를 누르면 목록 버튼을 누른 것과 같은
## 신호를 낸다. 동사는 목록과 같은 팝오버·`ActionSender` 경로를 쓴다.
##
## 칸 이동(`move_to`)은 서버 2단계 몫이라 빈 칸을 눌러도 아무것도 보내지 않는다.
## 출구 칸과 통로 칸은 지금의 `move`·`enter` 로 보낸다.
##
## 방은 고정 배율로 그리고 영역보다 크면 마우스·터치로 끌어 옮긴다. 누른 채
## `DRAG_THRESHOLD` 보다 적게 움직이고 떼면 누르기, 그보다 많이 움직이면 끌기다.
## 방이 바뀌거나 내 칸이 바뀌어 영역 밖에 있으면 내 칸이 가운데 오게 다시 맞춘다.
##
## 서버가 `room_cells` 를 알리지 않았거나 레이아웃을 읽을 수 없으면 숨는다.
## 그때 탐험 화면은 지금의 목록형 구성 그대로다.

signal entity_selected(entity_id: String)
signal exit_requested(direction: String)
signal passage_requested()

## 그림보다 넓게 잡는 누름 영역(화면 px, design 9.3)
const HIT_PAD := 12.0
const LABEL_WIDTH := 160.0
## 이만큼(px) 움직이기 전에 떼면 누르기로 본다. 터치의 손 떨림을 넘는 값
const DRAG_THRESHOLD := 12.0
## 내 칸이 영역 가장자리에서 이만큼 안쪽에 없으면 다시 맞춘다
const SELF_MARGIN := 32.0

var _state: GameStateStore = null
var _translator: TranslatorService = null
var _layout: RoomLayout = null
## 지금 그리는 방. 방 전환 효과가 다 덮기 전에는 옛 방을 그린다
var _room_id := ""
var _night := false
## 그릴 엔티티. {id, cell: Vector2i, zone, name, resting, is_me, stack}
var _actors: Array[Dictionary] = []
var _selected_id := ""
var _hover_cell := Vector2i(-1, -1)
var _hover_id := ""
## 로컬(IsoGrid) → 컨트롤 좌표
var _xform := Transform2D.IDENTITY
## 로컬 원점의 화면 좌표. 끌기로 바뀐다
var _offset := Vector2.ZERO
## 이 방에서 아직 내 칸에 맞추지 않았다
var _needs_centre := false
## 마지막으로 맞춘 내 칸. 바뀌었을 때만 화면 밖인지 본다
var _last_self: Variant = null
var _pressing := false
var _dragging := false
var _press_at := Vector2.ZERO
var _press_offset := Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	resized.connect(_on_resized)


func bind(state: GameStateStore, translator: TranslatorService) -> void:
	_state = state
	_translator = translator


## 이 상태로 아이소 화면을 그릴 수 있는가.
static func available(state: GameStateStore) -> bool:
	if state == null or not state.has_feature(Protocol.FEATURE_ROOM_CELLS):
		return false
	return RoomLayout.parse(state.room.get("layout")) != null


## 새 방을 그린다. 방 전환 효과가 다 덮은 뒤에 부른다.
func show_room() -> void:
	_layout = null
	_room_id = ""
	if RoomView.available(_state):
		_layout = RoomLayout.parse(_state.room.get("layout"))
		_room_id = Protocol.as_string(_state.room.get("id"))
		_night = _state.time_of_day == "night"
	visible = _layout != null
	_hover_cell = Vector2i(-1, -1)
	_hover_id = ""
	_needs_centre = true
	_last_self = null
	refresh_entities()


## 엔티티를 다시 읽는다. 아직 옛 방을 그리는 중이면 새 방 엔티티를 그리지 않는다.
func refresh_entities() -> void:
	_actors.clear()
	if _layout == null or _room_id != Protocol.as_string(_state.room.get("id")):
		queue_redraw()
		return

	var stacks: Dictionary = {}
	for entity_id: Variant in _state.entities:
		var entity := Protocol.as_dict(_state.entities[entity_id])
		var cell: Variant = IsoGrid.parse_cell(entity.get("cell"))
		# 칸이 없는 엔티티는 그리지 않는다. 목록에서 고른다
		if cell == null:
			continue
		var zone := EntityGroups.zone_of(entity)
		var stack := 0
		if zone == EntityGroups.OBJECTS:
			stack = Protocol.as_int(stacks.get(cell))
			stacks[cell] = stack + 1
		_actors.append(_actor(entity, cell, zone, stack))

	var self_cell: Variant = _state.self_cell
	var me := EntityGroups.self_entity(_state.player)
	if self_cell is Vector2i and not me.is_empty():
		_actors.append(_actor(me, self_cell, EntityGroups.PLAYERS, 0))

	_actors.sort_custom(_draws_before)
	_follow_self()
	queue_redraw()


func set_selected(entity_id: String) -> void:
	if _selected_id == entity_id:
		return
	_selected_id = entity_id
	queue_redraw()


## 그리는 엔티티 id 목록. 뒤에서 앞 순서다. 테스트가 쓴다.
func actor_ids() -> Array[String]:
	var ids: Array[String] = []
	for actor: Dictionary in _actors:
		ids.append(Protocol.as_string(actor.get("id")))
	return ids


func current_layout() -> RoomLayout:
	return _layout


## 엔티티 칸 또는 바닥 칸의 화면 좌표(이 컨트롤 기준). 테스트와 캡처가 쓴다.
func cell_position(cell: Vector2i) -> Vector2:
	return _view_transform() * IsoGrid.cell_to_local(cell)


## 로컬 원점의 화면 좌표. 테스트가 쓴다.
func view_offset() -> Vector2:
	return _offset


## 방이 바뀌었거나 내 칸이 바뀌어 화면 밖이면 내 칸을 가운데로. 칸이 없으면 방 가운데.
func _follow_self() -> void:
	if size.x <= 0 or size.y <= 0:
		return
	var self_cell: Variant = _state.self_cell if _state != null else null
	var moved: bool = self_cell != _last_self
	_last_self = self_cell
	if self_cell is Vector2i:
		var cell: Vector2i = self_cell
		var foot := IsoGrid.cell_to_local(cell) - Vector2(0, RoomPainter.ACTOR_HEIGHT * 0.5)
		if _needs_centre or (moved and not IsoCamera.shows(foot, _offset, size, SELF_MARGIN)):
			_offset = IsoCamera.centre_on(foot, size)
	elif _needs_centre:
		_offset = IsoCamera.centre_on(IsoCamera.content_rect().get_center(), size)
	_needs_centre = false


func _on_resized() -> void:
	if _needs_centre:
		_follow_self()
	_offset = IsoCamera.clamp_offset(_offset, size)
	queue_redraw()


func _actor(entity: Dictionary, cell: Variant, zone: String, stack: int) -> Dictionary:
	var name := ""
	if _translator != null:
		name = _translator.pick(entity.get("name"))
	return {
		"id": Protocol.as_string(entity.get("id")),
		"cell": cell,
		"zone": zone,
		"name": name,
		"resting": Protocol.as_bool(entity.get("resting")),
		"is_me": Protocol.as_bool(entity.get("is_me")),
		"stack": stack,
	}


## 뒤(화면 위)에서 앞으로. 같은 칸이면 물건을 먼저, 쌓인 물건은 아래부터.
static func _draws_before(a: Dictionary, b: Dictionary) -> bool:
	var a_cell: Vector2i = a.get("cell")
	var b_cell: Vector2i = b.get("cell")
	var a_depth := IsoGrid.depth(a_cell)
	var b_depth := IsoGrid.depth(b_cell)
	if a_depth != b_depth:
		return a_depth < b_depth
	var a_object := Protocol.as_string(a.get("zone")) == EntityGroups.OBJECTS
	var b_object := Protocol.as_string(b.get("zone")) == EntityGroups.OBJECTS
	if a_object != b_object:
		return a_object
	return Protocol.as_int(a.get("stack")) < Protocol.as_int(b.get("stack"))


func _view_transform() -> Transform2D:
	return IsoCamera.transform(_offset)


func _draw() -> void:
	if _layout == null:
		return
	_xform = _view_transform()
	draw_set_transform_matrix(_xform)
	RoomPainter.draw_floor(self, _layout, _night, _hover_cell)
	RoomPainter.draw_back_walls(self, _layout)

	for actor: Dictionary in _actors:
		var cell: Vector2i = actor.get("cell")
		if Protocol.as_bool(actor.get("is_me")):
			RoomPainter.draw_ring(self, cell, RoomPainter.SELF_RING)
		if Protocol.as_string(actor.get("id")) == _selected_id:
			RoomPainter.draw_ring(self, cell, RoomPainter.SELECT_RING)

	_draw_sprites()
	RoomPainter.draw_front_walls(self, _layout)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	_draw_labels()


## 장식물과 엔티티를 깊이 순서로 섞어 그린다.
func _draw_sprites() -> void:
	var items: Array[Dictionary] = []
	for prop: Dictionary in _layout.props:
		items.append({"prop": prop, "cell": prop.get("cell"), "zone": "", "stack": 0})
	for actor: Dictionary in _actors:
		items.append(actor)
	items.sort_custom(_draws_before)

	for item: Dictionary in items:
		var cell: Vector2i = item.get("cell")
		if item.has("prop"):
			RoomPainter.draw_prop(self, Protocol.as_dict(item.get("prop")))
		elif Protocol.as_string(item.get("zone")) == EntityGroups.OBJECTS:
			RoomPainter.draw_object(self, cell, Protocol.as_int(item.get("stack")))
		else:
			RoomPainter.draw_actor(self, cell,
				RoomPainter.zone_colour(Protocol.as_string(item.get("zone")),
					Protocol.as_bool(item.get("is_me"))),
				Protocol.as_bool(item.get("resting")))


## 이름표. 생물은 늘, 물건은 가리키거나 골랐을 때만. 화면 배율과 무관한 글자 크기다.
func _draw_labels() -> void:
	var font := get_theme_font("font", "Label")
	var font_size := maxi(11, get_theme_font_size("font_size", "Label") - 4)
	var line := font.get_height(font_size)
	var taken: Array[Rect2] = []
	# 앞(아래)에 있는 엔티티부터 자리를 잡고, 겹치면 한 줄씩 올린다
	for i: int in range(_actors.size() - 1, -1, -1):
		var actor := _actors[i]
		var id := Protocol.as_string(actor.get("id"))
		var is_object := Protocol.as_string(actor.get("zone")) == EntityGroups.OBJECTS
		if is_object and id != _hover_id and id != _selected_id:
			continue
		var text := Protocol.as_string(actor.get("name"))
		if text.is_empty():
			continue
		var cell: Vector2i = actor.get("cell")
		var height := RoomPainter.OBJECT_SIZE.y + 4.0 if is_object else RoomPainter.ACTOR_HEIGHT
		var anchor := _xform * (IsoGrid.cell_to_local(cell) - Vector2(0, height))
		var text_width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var box := Rect2(anchor - Vector2(text_width * 0.5, line), Vector2(text_width, line))
		for _try: int in range(3):
			if not taken.any(func(other: Rect2) -> bool: return other.intersects(box)):
				break
			box.position.y -= line
		taken.append(box)
		var origin := Vector2(anchor.x - LABEL_WIDTH * 0.5, box.end.y - 2.0)
		var colour := RoomPainter.SELECT_RING if id == _selected_id else Color.WHITE
		draw_string_outline(font, origin, text, HORIZONTAL_ALIGNMENT_CENTER,
			LABEL_WIDTH, font_size, 4, Color(0, 0, 0, 0.8))
		draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_CENTER,
			LABEL_WIDTH, font_size, colour)


## 누르고 떼면 누르기, 누른 채 `DRAG_THRESHOLD` 넘게 움직이면 끌기다.
## 터치는 마우스 에뮬레이션으로 같은 길을 탄다.
func _gui_input(event: InputEvent) -> void:
	if _layout == null:
		return
	if event is InputEventMouseMotion:
		var motion: InputEventMouseMotion = event
		if _pressing:
			_drag_to(motion.position)
			accept_event()
		else:
			_update_hover(motion.position)
	elif event is InputEventMouseButton:
		var button: InputEventMouseButton = event
		if button.button_index != MOUSE_BUTTON_LEFT:
			return
		if button.pressed:
			_pressing = true
			_dragging = false
			_press_at = button.position
			_press_offset = _offset
		elif _pressing:
			_pressing = false
			if not _dragging:
				_press(button.position)
			_dragging = false
			_update_hover(button.position)
		accept_event()


func _drag_to(point: Vector2) -> void:
	if not _dragging and point.distance_to(_press_at) < DRAG_THRESHOLD:
		return
	if not _dragging:
		_dragging = true
		mouse_default_cursor_shape = Control.CURSOR_DRAG
	_offset = IsoCamera.clamp_offset(_press_offset + point - _press_at, size)
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and _layout != null and not _pressing:
		_hover_cell = Vector2i(-1, -1)
		_hover_id = ""
		queue_redraw()


## 누른 자리. 엔티티를 먼저 보고, 없으면 출구·통로 칸을 본다.
func _press(point: Vector2) -> void:
	var hit := entity_at(point)
	if not hit.is_empty():
		if hit != Protocol.as_string(EntityGroups.self_entity(_state.player).get("id")):
			entity_selected.emit(hit)
		return
	var cell := IsoGrid.local_to_cell(_view_transform().affine_inverse() * point)
	if not IsoGrid.in_bounds(cell):
		return
	var direction := _layout.exit_at(cell)
	if not direction.is_empty():
		exit_requested.emit(direction)
	elif _layout.is_passage(cell):
		passage_requested.emit()


## 화면 점에 있는 엔티티 id. 앞에 그린 것부터 본다. 없으면 빈 문자열.
func entity_at(point: Vector2) -> String:
	var xform := _view_transform()
	var pad := HIT_PAD / maxf(xform.get_scale().x, 0.01)
	var local := xform.affine_inverse() * point
	for i: int in range(_actors.size() - 1, -1, -1):
		var actor := _actors[i]
		var cell: Vector2i = actor.get("cell")
		var foot := IsoGrid.cell_to_local(cell)
		var box := Rect2(foot - Vector2(RoomPainter.BODY_SIZE.x * 0.5, RoomPainter.ACTOR_HEIGHT),
			Vector2(RoomPainter.BODY_SIZE.x, RoomPainter.ACTOR_HEIGHT))
		if Protocol.as_string(actor.get("zone")) == EntityGroups.OBJECTS:
			box = Rect2(foot - Vector2(RoomPainter.OBJECT_SIZE.x * 0.5, RoomPainter.OBJECT_SIZE.y),
				RoomPainter.OBJECT_SIZE)
		if box.grow(pad).has_point(local):
			return Protocol.as_string(actor.get("id"))
	return ""


func _update_hover(point: Vector2) -> void:
	var hover_id := entity_at(point)
	var cell := IsoGrid.local_to_cell(_view_transform().affine_inverse() * point)
	var clickable := not hover_id.is_empty() or (IsoGrid.in_bounds(cell)
		and (not _layout.exit_at(cell).is_empty() or _layout.is_passage(cell)))
	mouse_default_cursor_shape = (Control.CURSOR_POINTING_HAND if clickable
		else Control.CURSOR_ARROW)
	if hover_id == _hover_id and cell == _hover_cell:
		return
	_hover_id = hover_id
	_hover_cell = cell
	queue_redraw()
