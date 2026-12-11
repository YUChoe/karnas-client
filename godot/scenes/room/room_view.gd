class_name RoomView
extends Control

## 방 안 9x9 아이소 화면(아이소 tasks 1.7, 2.12). `GameState` 만 읽는 표시 계층이다.
## 엔티티를 누르면 목록 버튼과 같은 선택 신호를(더블클릭은 기본 동작 `entity_activated`), 빈 칸은 `move_to`, 출구·통로 칸은
## `move`·`enter` 를 보낸다(`move` 는 2단계 서버에서 출구 칸까지 걸어간다). 걸음은
## `entity_move` 를 `tick_ms` 동안 보간해 그린다. 방은 고정 배율이고 영역보다 크면
## 끌어 옮긴다(`DRAG_THRESHOLD` 미만 움직임은 누르기). 방이 바뀌거나 내 칸이 영역
## 밖으로 바뀌면 내 칸을 가운데로 맞춘다. `room_cells` 나 레이아웃이 없으면 숨는다.

signal entity_selected(entity_id: String)
signal entity_activated(entity_id: String)
signal exit_requested(direction: String)
signal passage_requested()
## 빈 칸 목표를 보냈다. sender 가 있으면 `move_to` 는 이 화면이 보낸다
signal cell_requested(cell: Vector2i)
## 이동 안내 문구. 탐험 화면이 로그 "전체" 에 남긴다(이슈 #45)
signal notice_requested(key: String, params: Dictionary)

## 그림보다 넓게 잡는 누름 영역(화면 px, design 9.3)
const HIT_PAD := 12.0
## 이만큼(px) 움직이기 전에 떼면 누르기로 본다. 터치의 손 떨림을 넘는 값
const DRAG_THRESHOLD := 12.0
## 갈 수 없는 칸 표시가 남는 시간(초)
const REFUSED_SECONDS := 0.8
const NOTICE_UNREACHABLE := "ui.room.cell_unreachable"

var _state: GameStateStore = null
var _translator: TranslatorService = null
var _layout: RoomLayout = null
## 지금 그리는 방. 방 전환 효과가 다 덮기 전에는 옛 방을 그린다
var _room_id := ""
var _night := false
## 그릴 엔티티. {id, cell: Vector2i, zone, name, resting, is_me, stack, sprite, texture}
var _actors: Array[Dictionary] = []
var _selected_id := ""
var _hover_cell := Vector2i(-1, -1)
var _hover_id := ""
## 로컬(IsoGrid) → 컨트롤 좌표
var _xform := Transform2D.IDENTITY
## 화면 위치(끌기)와 내 캐릭터 맞추기
var _camera := RoomCamera.new()
var _pressing := false
var _dragging := false
var _press_at := Vector2.ZERO
var _press_offset := Vector2.ZERO
var _double_press := false
var _sender: ActionSender = null
var _walker := RoomWalker.new()
var _walks := WalkAnimator.new()
## 갈 수 없다고 표시 중인 칸과 남은 시간
var _refused_cell := Vector2i(-1, -1)
var _refused_left := 0.0
## 거짓이면 방향키 이동을 받지 않는다(대화 모달이 열린 동안)
var keys_enabled := true


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS  # Kenney 그림은 줄여 그린다
	resized.connect(_on_resized)
	set_process(false)


## sender 가 있으면 `move_to` 를 직접 보내고 그 거절을 받는다.
func bind(
	state: GameStateStore, translator: TranslatorService, sender: ActionSender = null
) -> void:
	_state = state
	_translator = translator
	_sender = sender
	_state.entities_moved.connect(_on_entities_moved)
	# 걸음이 멈췄다(경로 포기·기력 부족). 목표와 미리보기 선을 지운다
	_state.self_walk_stopped.connect(_walker.clear)
	_walker.requested.connect(_on_walker_requested)
	if _sender != null:
		_sender.request_rejected.connect(_on_request_rejected)


## 목표 등록 요청기. 테스트가 시각을 바꾼다.
func walker() -> RoomWalker:
	return _walker


## 걸음 보간을 진행한다. `_process` 가 부르고 테스트가 직접 부른다.
func advance(delta: float) -> void:
	_walks.advance(delta)
	var me := _self_actor()
	if not me.is_empty():
		_camera.follow(_foot(me), size)
		# 걸음이 끝나면 따라가기를 놓는다. 다음 내 걸음이 다시 켠다
		_camera.following = _camera.following 			and _walks.is_walking(Protocol.as_string(me.get("id")))
	_walker.tick()
	_refused_left = maxf(0.0, _refused_left - delta)
	queue_redraw()
	set_process(_walks.is_active() or _walker.has_pending() or _refused_left > 0.0)


func is_walking(entity_id: String) -> bool:
	return _walks.is_walking(entity_id)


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
		RoomArt.warn_floor_blocks(_layout)
	visible = _layout != null
	_hover_cell = Vector2i(-1, -1)
	_hover_id = ""
	_camera.reset()
	_walks.clear()
	_walker.clear()
	_refused_left = 0.0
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

	_actors.sort_custom(RoomPainter.draws_before)
	# 서버 칸과 어긋난 걸음은 스냅한다(entity_update·room_info)
	var cells: Dictionary = {}
	for actor: Dictionary in _actors:
		cells[Protocol.as_string(actor.get("id"))] = actor.get("cell")
	_walks.keep_matching(cells)
	_walker.arrive(self_cell)
	_camera.settle(self_cell, size)
	queue_redraw()


## 엔티티가 지금 그려지는 발 위치(로컬). 걷는 중이면 보간한 자리다.
func _foot(actor: Dictionary) -> Vector2:
	var cell: Vector2i = actor.get("cell")
	if Protocol.as_string(actor.get("zone")) == EntityGroups.OBJECTS:
		return RoomPainter.object_foot(cell, Protocol.as_int(actor.get("stack")))
	return _walks.position_of(Protocol.as_string(actor.get("id")), IsoGrid.cell_to_local(cell))


func _on_entities_moved(moves: Array, tick_ms: int) -> void:
	if _layout == null:
		return
	for value: Variant in moves:
		var move := Protocol.as_dict(value)
		var to: Vector2i = move.get("to")
		var from: Variant = move.get("from")
		var start := IsoGrid.cell_to_local(from if from is Vector2i else to)
		var seconds := tick_ms * Protocol.as_int(move.get("ticks"), 1) / 1000.0
		var id := Protocol.as_string(move.get("entity_id"))
		_walks.start(id, start, to, seconds)
		# 내 걸음이면 끌어 둔 화면도 다시 나를 따라간다
		if id == Protocol.as_string(_state.player.get("id")):
			_camera.following = true
	refresh_entities()
	set_process(true)


func _process(delta: float) -> void:
	advance(delta)


## 방향키·WASD 는 이웃 칸 `move_to` 다. 문자 입력 칸에 초점이 있으면 무시한다.
func _unhandled_key_input(event: InputEvent) -> void:
	var me := _self_actor()
	var step := RoomWalker.step_for(event)
	if _layout == null or me.is_empty() or step == Vector2i.ZERO or not keys_enabled 			or not is_visible_in_tree() or KeyBindings.is_typing(get_viewport()):
		return
	var cell: Vector2i = me.get("cell")
	var target: Vector2i = cell + step
	if _layout.is_blocked(target):
		refuse(target)
	elif IsoGrid.in_bounds(target):
		_walker.request(target)
	set_process(true)
	get_viewport().set_input_as_handled()


func _on_walker_requested(cell: Vector2i) -> void:
	cell_requested.emit(cell)
	if _sender != null:
		_sender.send_action(RoomWalker.VERB_MOVE_TO, "", {"cell": [cell.x, cell.y]})


## 서버가 그 칸으로 갈 수 없다고 했다(막힘·닿을 수 없음). 그 밖의 거절은 공통 안내가 맡는다.
func _on_request_rejected(_seq: int, payload: Dictionary) -> void:
	if Protocol.as_string(payload.get("verb")) != RoomWalker.VERB_MOVE_TO:
		return
	if Protocol.as_string(payload.get("reason_code")) == Protocol.NOT_APPLICABLE:
		var goal: Variant = _walker.destination
		refuse(goal if goal is Vector2i else Vector2i(-1, -1))
	else:
		_walker.reject()


## 갈 수 없는 칸을 잠깐 표시하고 안내한다. 목표와 선을 지운다.
func refuse(cell: Vector2i) -> void:
	_walker.reject()
	_refused_cell = cell
	_refused_left = REFUSED_SECONDS
	notice_requested.emit(NOTICE_UNREACHABLE, {})
	set_process(true)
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


## 엔티티 칸 또는 바닥 칸의 화면 좌표(이 컨트롤 기준). 테스트와 캡처가 쓴다.
func cell_position(cell: Vector2i) -> Vector2:
	return _view_transform() * IsoGrid.cell_to_local(cell)


## 엔티티 발의 화면 좌표(이 컨트롤 기준). 그리지 않는 엔티티면 null.
func actor_position(entity_id: String) -> Variant:
	for actor: Dictionary in _actors:
		if Protocol.as_string(actor.get("id")) == entity_id:
			return _view_transform() * _foot(actor)
	return null


## 로컬 원점의 화면 좌표. 테스트가 쓴다.
func view_offset() -> Vector2:
	return _camera.offset


func _on_resized() -> void:
	_camera.resized(_state.self_cell if _state != null else null, size)
	queue_redraw()


func _actor(entity: Dictionary, cell: Variant, zone: String, stack: int) -> Dictionary:
	var name := ""
	if _translator != null:
		name = Appearance.display_name(entity, _translator.pick(entity.get("name")), _translator)
	var sprite := EntitySprites.resolve(entity)
	return {
		"id": Protocol.as_string(entity.get("id")), "cell": cell, "zone": zone, "name": name,
		"resting": Protocol.as_bool(entity.get("resting")), "is_me": Protocol.as_bool(entity.get("is_me")),
		"stack": stack, "colour": Appearance.name_colour(entity), "tint": Appearance.tint(entity),
		# 그림 열쇠와 그 그림. 그림이 없으면 null 이고 자리표시자 도형으로 그린다
		"sprite": sprite, "shape": EntitySprites.shape_of(entity), "armed": EntitySprites.is_armed(entity),
		"texture": EntitySprites.texture_of(sprite), "icon": IconSheet.room_texture_of(ItemIcons.number_of_item(entity)) if zone == EntityGroups.OBJECTS else null,
	}


func _view_transform() -> Transform2D:
	return IsoCamera.transform(_camera.offset)


func _draw() -> void:
	if _layout == null:
		return
	_xform = _view_transform()
	draw_set_transform_matrix(_xform)
	RoomPainter.draw_floor(self, _layout, _night, _hover_cell)
	if _refused_left > 0.0 and IsoGrid.in_bounds(_refused_cell):
		RoomPainter.draw_refused(self, _refused_cell, _refused_left / REFUSED_SECONDS)
	_draw_path()
	RoomPainter.draw_back_walls(self, _layout)

	for actor: Dictionary in _actors:
		if Protocol.as_bool(actor.get("is_me")):
			RoomPainter.draw_ring(self, _foot(actor), RoomPainter.SELF_RING)
		if Protocol.as_string(actor.get("id")) == _selected_id:
			RoomPainter.draw_ring(self, _foot(actor), RoomPainter.SELECT_RING)

	_draw_sprites()
	RoomPainter.draw_front_walls(self, _layout)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	RoomLabels.draw(self, _label_items(), _xform)


## 내 자리에서 목표 칸까지 미리보기 선. 실제 경로는 서버가 정한다.
func _draw_path() -> void:
	var goal: Variant = _walker.destination
	if not (goal is Vector2i):
		return
	var me := _self_actor()
	var points := PackedVector2Array()
	if not me.is_empty():
		var start: Vector2i = me.get("cell")
		points.append(_foot(me))
		for cell: Vector2i in RoomWalker.find_path(_layout, start, goal, _occupied()):
			points.append(IsoGrid.cell_to_local(cell))
	RoomPainter.draw_path(self, points, goal)


## 다른 이동 주체가 선 칸. 물건은 막지 않는다.
func _occupied() -> Dictionary:
	var cells: Dictionary = {}
	for actor: Dictionary in _actors:
		var zone := Protocol.as_string(actor.get("zone"))
		if zone != EntityGroups.OBJECTS and not Protocol.as_bool(actor.get("is_me")):
			cells[actor.get("cell")] = true
	return cells


func _self_actor() -> Dictionary:
	for actor: Dictionary in _actors:
		if Protocol.as_bool(actor.get("is_me")):
			return actor
	return {}


## 장식물과 엔티티를 깊이 순서로 섞어 그린다.
func _draw_sprites() -> void:
	var items: Array[Dictionary] = []
	for prop: Dictionary in RoomArt.sorted_props(_layout):
		items.append({"prop": prop, "cell": prop.get("cell"), "zone": "", "stack": 0})
	for actor: Dictionary in _actors:
		items.append(actor)
	items.sort_custom(RoomPainter.draws_before)

	for item: Dictionary in items:
		var cell: Vector2i = item.get("cell")
		var texture: Texture2D = item.get("texture")
		var icon: Texture2D = item.get("icon")
		if item.has("prop"):
			RoomPainter.draw_prop(self, Protocol.as_dict(item.get("prop")))
		elif Protocol.as_string(item.get("zone")) == EntityGroups.OBJECTS:
			RoomPainter.draw_object(self, cell, Protocol.as_int(item.get("stack")), texture, icon)
		else:
			RoomPainter.draw_actor(self, _foot(item),
				RoomPainter.zone_colour(Protocol.as_string(item.get("zone")), Protocol.as_bool(item.get("is_me"))),
				Protocol.as_bool(item.get("resting")), _walks.bob_of(Protocol.as_string(item.get("id"))),
				texture, item.get("tint", Color.WHITE), Protocol.as_string(item.get("shape")),
				Protocol.as_bool(item.get("armed")))


## 이름표. 생물은 늘, 물건은 가리키거나 골랐을 때만.
func _label_items() -> Array[Dictionary]:
	var items: Array[Dictionary] = []
	for i: int in range(_actors.size() - 1, -1, -1):
		var actor := _actors[i]
		var id := Protocol.as_string(actor.get("id"))
		var is_object := Protocol.as_string(actor.get("zone")) == EntityGroups.OBJECTS
		if is_object and id != _hover_id and id != _selected_id:
			continue
		var height := RoomPainter.object_size(actor.get("icon") != null).y + 4.0 if is_object else RoomPainter.actor_size(actor.get("shape")).y
		items.append({
			"text": Protocol.as_string(actor.get("name")),
			"anchor": _foot(actor) - Vector2(0, height + _walks.bob_of(id)),
			"selected": id == _selected_id, "colour": actor.get("colour"),
		})
	return items


## 누르고 떼면 누르기, 누른 채 `DRAG_THRESHOLD` 넘게 움직이면 끌기다(터치도 같다).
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
		# 우클릭은 엔티티를 고르기만 한다(메뉴). 빈 칸이면 빈 id 라 탐험 화면이 무시한다
		if button.button_index == MOUSE_BUTTON_RIGHT and button.pressed:
			entity_selected.emit(entity_at(button.position))
		if button.button_index != MOUSE_BUTTON_LEFT:
			return
		if button.pressed:
			_pressing = true
			_double_press = button.double_click
			_dragging = false
			_press_at = button.position
			_press_offset = _camera.offset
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
	_camera.drag(_press_offset + point - _press_at, size)
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and _layout != null and not _pressing:
		_hover_cell = Vector2i(-1, -1)
		_hover_id = ""
		queue_redraw()


## 누른 자리. 엔티티를 먼저 보고, 없으면 출구·통로 칸, 그다음 빈 칸이다.
## 걷는 중에 자신을 누르면 그 자리에 선다(자기 칸 `move_to` 는 정지).
func _press(point: Vector2) -> void:
	var hit := entity_at(point)
	var me := _self_actor()
	if not hit.is_empty():
		if me.is_empty() or hit != Protocol.as_string(me.get("id")):
			(entity_activated if _double_press else entity_selected).emit(hit)
		elif _walker.destination != null:
			_walker.request(me.get("cell"))
		return
	var cell := IsoGrid.local_to_cell(_view_transform().affine_inverse() * point)
	if not IsoGrid.in_bounds(cell):
		return
	var direction := _layout.exit_at(cell)
	if not direction.is_empty():
		_walker.destination = cell
		exit_requested.emit(direction)
	elif _layout.is_passage(cell):
		passage_requested.emit()
	elif _layout.is_blocked(cell):
		refuse(cell)
	elif not me.is_empty():
		_walker.request(cell)
	set_process(true)
	queue_redraw()


## 화면 점에 있는 엔티티 id. 앞에 그린 것부터 본다. 없으면 빈 문자열.
func entity_at(point: Vector2) -> String:
	var xform := _view_transform()
	var pad := HIT_PAD / maxf(xform.get_scale().x, 0.01)
	var local := xform.affine_inverse() * point
	for i: int in range(_actors.size() - 1, -1, -1):
		var actor := _actors[i]
		var foot := _foot(actor)
		var box_size := RoomPainter.actor_size(actor.get("shape"))
		var box := Rect2(foot - Vector2(box_size.x * 0.5, box_size.y), box_size)
		if Protocol.as_string(actor.get("zone")) == EntityGroups.OBJECTS:
			box = RoomPainter.object_box(foot, actor.get("icon") != null)
		if box.grow(pad).has_point(local):
			return Protocol.as_string(actor.get("id"))
	return ""


func _update_hover(point: Vector2) -> void:
	var hover_id := entity_at(point)
	var cell := IsoGrid.local_to_cell(_view_transform().affine_inverse() * point)
	var clickable := not hover_id.is_empty() or (IsoGrid.in_bounds(cell) and not _layout.is_blocked(cell))
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if clickable else Control.CURSOR_ARROW
	if hover_id == _hover_id and cell == _hover_cell:
		return
	_hover_id = hover_id
	_hover_cell = cell
	queue_redraw()
