class_name RoomView
extends Control

## 방 안 9x9 아이소 화면(아이소 tasks 1.7, 2.12). `GameState` 만 읽는 표시 계층이다. `room_cells` 나 레이아웃이 없으면 숨는다.
## 엔티티를 누르면 목록 버튼과 같은 선택 신호를(더블클릭과 경매인은 기본 동작 `entity_activated`), 빈 칸은 `move_to`, 출구·통로 칸은
## `move`·`enter` 를 보낸다(`move` 는 2단계 서버에서 출구 칸까지 걸어간다). 걸음은 `entity_move` 를 `tick_ms` 동안 보간해
## 그린다. 방은 고정 배율이고 내 캐릭터를 늘 오른쪽 `right_inset` 을 뺀 영역의 가운데에 둔다(`RoomCamera`, 끌어 옮기지 않는다).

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
## 갈 수 없는 칸 표시가 남는 시간(초)
const REFUSED_SECONDS := 0.8
const NOTICE_UNREACHABLE := "ui.room.cell_unreachable"

var _state: GameStateStore = null
var _translator: TranslatorService = null
var _layout: RoomLayout = null
## 깊이 정렬에 넣을 덩어리 경계 벽·울타리·덤불(`RoomArt.sorted_walls`). 방마다 한 번 계산한다
var _walls: Array[Dictionary] = []
## 지금 그리는 방. 방 전환 효과가 다 덮기 전에는 옛 방을 그린다
var room_id := ""
## 그릴 엔티티. {id, cell: Vector2i, zone, name, resting, is_me, stack, sprite, texture}
var _actors: Array[Dictionary] = []
var _selected_id := ""
var _hover_cell := Vector2i(-1, -1)
var _hover_id := ""
## 로컬(IsoGrid) → 컨트롤 좌표
var _xform := Transform2D.IDENTITY
var _camera := RoomCamera.new()  # 내 캐릭터를 가운데에 두는 화면 위치
var right_inset := 0.0  # 가운데를 셈할 때 빼는 오른쪽 폭(지도 모서리). 그리기와 누름은 전체 폭이다
var _pressing := false
var _double_press := false
var _sender: ActionSender = null
var _walker := RoomWalker.new()
var _walks := WalkAnimator.new()
var _exits := ExitWalks.new()  # 출구로 드나드는 걸음
var _facing := RoomFacing.new()  # 들어온 나와 말을 거는 상대가 보는 쪽
## 갈 수 없다고 표시 중인 칸과 남은 시간
var _refused_cell := Vector2i(-1, -1)
var _refused_left := 0.0
## 거짓이면 방향키 이동을 받지 않는다(대화 모달이 열린 동안)
var keys_enabled := true
## 외형 인물: 3D 굽기 그림, 굽기 전·자산 없음이면 모습별로 구운 도형(웹 20명 성능)
var _looks := Look3DSprites.new()
var _dark := RoomDark.new()  # 어둠 막과 그 위의 이름표
var speech := RoomSpeech.new()  # 이름표 위에 잠시 뜨는 말과 표현
## 어두운 방에서 무엇이 보이는가. 탐험 화면의 목록과 패드도 이 판단을 쓴다
var sight := RoomSight.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS  # Kenney 그림은 줄여 그린다
	resized.connect(_on_resized)
	add_child(_looks)
	_looks.changed.connect(queue_redraw)
	add_child(_dark)
	_dark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dark.top.draw.connect(_draw_top)
	_dark.top.add_child(speech)
	set_process(false)


## sender 가 있으면 `move_to` 를 직접 보내고 그 거절을 받는다.
func bind(
	state: GameStateStore, translator: TranslatorService, sender: ActionSender = null
) -> void:
	_state = state
	_translator = translator
	_sender = sender
	sight.bind(state)
	speech.bind(state, translator)
	_state.entities_moved.connect(_on_entities_moved)
	_exits.connect_to(_state, _walks, func() -> RoomLayout: return _layout, _on_exit_walk)
	_facing.connect_to(_state, _walks, _on_exit_walk)
	# 걸음이 멈췄다(경로 포기·기력 부족). 목표와 미리보기 선을 지운다
	_state.self_walk_stopped.connect(_walker.clear)
	# 장비를 바꾸면 내 외형 도형의 가린 부위가 바뀐다
	_state.inventory_changed.connect(refresh_entities)
	_state.approach.changed.connect(refresh_entities)
	_state.time_of_day_changed.connect(set_process.bind(true))  # `advance` 가 밝기를 옮기고 다시 그린다
	_walker.requested.connect(_on_walker_requested)
	if _sender != null:
		_sender.request_rejected.connect(_on_request_rejected)


## 목표 등록 요청기. 테스트가 시각을 바꾼다.
func walker() -> RoomWalker:
	return _walker


## 걸음 보간을 진행한다. `_process` 가 부르고 테스트가 직접 부른다.
func advance(delta: float) -> void:
	# 이번 프레임에 걸음이 끝나도 끝 칸까지 바로 맞춘다
	var was_walking := _self_walking()
	_walks.advance(delta)
	_facing.advance(delta, _actors)
	if _exits.prune(_walks): refresh_entities()
	_aim_camera(was_walking)
	_camera.advance(delta)
	_walker.tick()
	_refused_left = maxf(0.0, _refused_left - delta)
	queue_redraw()
	var more := _walks.is_active() or _walker.has_pending() or _refused_left > 0.0 \
		or _camera.is_moving() or _exits.is_active() or _facing.is_waiting()
	sight.advance(delta, _actors, _foot, more)
	set_process(more or sight.is_fading())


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
	room_id = ""
	if RoomView.available(_state):
		_layout = RoomLayout.parse(_state.room.get("layout"))
		room_id = Protocol.as_string(_state.room.get("id"))
		RoomArt.warn_floor_blocks(_layout)
	_walls = RoomArt.sorted_walls(_layout) if _layout != null else ([] as Array[Dictionary])
	visible = _layout != null
	_hover_cell = Vector2i(-1, -1)
	_hover_id = ""
	_camera.reset()
	_facing.show_room(_layout)
	_exits.clear()  # 옛 방에서 나가던 엔티티
	_walker.clear()
	_refused_left = 0.0
	sight.reset(_layout)
	refresh_entities()


## 엔티티를 다시 읽는다. 아직 옛 방을 그리는 중이면 새 방 엔티티를 그리지 않는다.
func refresh_entities() -> void:
	_actors.clear()
	if _layout == null or room_id != Protocol.as_string(_state.room.get("id")):
		sight.hold()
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
	_exits.add_actors(_actors, _actor)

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
	_facing.update(_actors)
	_walker.arrive(self_cell)
	sight.update(_actors, _foot)
	_aim_camera()
	if _camera.is_moving() or _facing.is_waiting(): set_process(true)
	queue_redraw()


## 내 몸 가운데(없으면 방 가운데)를 카메라 목표로. 걷는 중이면 보간한 자리에 바로 맞춘다.
func _aim_camera(lock := false) -> void:
	var me := _self_actor()
	if me.is_empty():
		_camera.aim(IsoCamera.content_rect().get_center(), size - Vector2(right_inset, 0))
	else:
		_camera.aim(RoomCamera.body_of(_foot(me)), size - Vector2(right_inset, 0), lock or _self_walking())


func _self_walking() -> bool:
	var me := _self_actor()
	return not me.is_empty() and _walks.is_walking(Protocol.as_string(me.get("id")))


## 엔티티가 지금 그려지는 발 위치(로컬). 걷는 중이면 보간한 자리다.
func _foot(actor: Dictionary) -> Vector2:
	var cell: Vector2i = actor.get("cell")
	if Protocol.as_string(actor.get("zone")) == EntityGroups.OBJECTS:
		return RoomPainter.object_foot(cell, Protocol.as_int(actor.get("stack")))
	return RoomActors.posed_foot(actor, cell, _walks)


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
	refresh_entities()
	set_process(true)


func _on_exit_walk() -> void:
	_on_entities_moved([], 0)  # 걸음 없이 다시 읽고 보간을 돌린다


func _process(delta: float) -> void:
	advance(delta)


## 방향키·WASD 는 이웃 칸 `move_to` 다. 문자 입력 칸에 초점이 있으면 무시한다.
func _unhandled_key_input(event: InputEvent) -> void:
	var me := _self_actor()
	var step := RoomWalker.step_for(event)
	if _layout == null or me.is_empty() or step == Vector2i.ZERO or not keys_enabled 			or not is_visible_in_tree() or KeyBindings.is_typing(get_viewport()):
		return
	var cell: Vector2i = me.get("cell")
	step_to(cell + step)
	get_viewport().set_input_as_handled()


## 이웃 칸 한 걸음(키보드·패드 같은 길). 막힌 칸이면 표시만 한다.
func step_to(target: Vector2i) -> void:
	if _layout == null:
		return
	if _layout.is_blocked(target):
		refuse(target)
	elif IsoGrid.in_bounds(target):
		_walker.request(target)
	set_process(true)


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
	_camera.resized(size - Vector2(right_inset, 0))
	queue_redraw()


func _actor(entity: Dictionary, cell: Variant, zone: String, stack: int) -> Dictionary:
	return RoomActors.build(entity, cell, zone, stack, _translator, _layout)


func _view_transform() -> Transform2D:
	return IsoCamera.transform(_camera.offset)


func _draw() -> void:
	if _layout == null:
		return
	_xform = _view_transform()
	draw_set_transform_matrix(_xform)
	RoomPainter.draw_floor(self, _layout, _state.time_of_day == "night" and not sight.enabled(), _hover_cell)
	if _refused_left > 0.0 and IsoGrid.in_bounds(_refused_cell):
		RoomPainter.draw_refused(self, _refused_cell, _refused_left / REFUSED_SECONDS)
	_draw_path()
	RoomPainter.draw_back_walls(self, _layout)

	for actor: Dictionary in _actors:
		RoomActors.draw_rings(self, actor, _foot(actor), _selected_id, _state.approach.target)

	RoomActors.draw_all(self, _actors, _foot, _walls, _layout, _looks, _walks)
	RoomPainter.draw_front_walls(self, _layout)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	_dark.show_lights(sight.darkness, sight.lights(_actors, _foot) if sight.darkness > 0.0 else ([] as Array[Dictionary]), _xform)


## 어둠 막 위에 그리는 것: 어두운 방의 출구 테두리와 이름표
func _draw_top() -> void:
	if _layout == null:
		return
	if sight.darkness > 0.0:
		_dark.top.draw_set_transform_matrix(_xform)
		RoomPainter.draw_exit_edges(_dark.top, _layout, sight.darkness)
		_dark.top.draw_set_transform_matrix(Transform2D.IDENTITY)
	speech.place(RoomLabels.draw(_dark.top, _label_items(), _xform), right_inset)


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


## 이름표. 생물은 늘, 물건은 가리키거나 골랐을 때만.
func _label_items() -> Array[Dictionary]:
	var items: Array[Dictionary] = []
	for i: int in range(_actors.size() - 1, -1, -1):
		var actor := _actors[i]
		var id := Protocol.as_string(actor.get("id"))
		var is_object := Protocol.as_string(actor.get("zone")) == EntityGroups.OBJECTS
		if sight.is_unseen(id) or (is_object and id != _hover_id and id != _selected_id):
			continue
		var height := RoomActors.label_height(actor, _foot(actor), _looks)
		items.append({
			"id": id, "text": Protocol.as_string(actor.get("name")),
			"anchor": _foot(actor) - Vector2(0, height + _walks.bob_of(id)),
			"selected": id == _selected_id, "colour": actor.get("colour"), "mark": ChaseMark.in_room(_state, id),
		})
	return items


func _gui_input(event: InputEvent) -> void:
	if _layout == null:
		return
	if event is InputEventMouseMotion:
		var motion: InputEventMouseMotion = event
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
		elif _pressing:
			_pressing = false  # 누르고 떼면 누르기다(터치도 같다). 뗀 자리를 본다
			_press(button.position)
			_update_hover(button.position)
		accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and _layout != null and not _pressing:
		_hover_cell = Vector2i(-1, -1)
		_hover_id = ""
		queue_redraw()


## 누른 자리. 엔티티를 먼저 보고, 없으면 출구·통로 칸, 그다음 빈 칸이다.
## 걷는 중(서버 접근 포함)에 자신을 누르면 그 자리에 선다(자기 칸 `move_to` 는 정지·접근 취소).
func _press(point: Vector2) -> void:
	var hit := entity_at(point)
	var me := _self_actor()
	if not hit.is_empty():
		if me.is_empty() or hit != Protocol.as_string(me.get("id")):
			(entity_activated if _double_press or MarketRules.is_auctioneer(_state, hit) else entity_selected).emit(hit)
		elif _walker.destination != null or _state.approach.is_active():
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
## 그림 사물(`PropBounds`)은 다른 엔티티를 다 본 뒤에 본다. 키 큰 그림 뒤에 선 사람을 먼저 고른다.
## with_unseen: 어두워서 보이지 않는 것도 본다. 게임은 쓰지 않는다(포토 모드의 배치용)
func entity_at(point: Vector2, with_unseen: bool = false) -> String:
	var xform := _view_transform()
	var pad := HIT_PAD / maxf(xform.get_scale().x, 0.01)
	var local := xform.affine_inverse() * point
	for art_pass: bool in [false, true]:
		for i: int in range(_actors.size() - 1, -1, -1):
			var actor := _actors[i]
			if PropBounds.of_actor(actor).has_area() == art_pass and not Protocol.as_bool(actor.get("leaving")) \
					and (with_unseen or not sight.is_unseen(Protocol.as_string(actor.get("id")))) \
					and RoomActors.hit_box(actor, _foot(actor), pad).has_point(local):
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
