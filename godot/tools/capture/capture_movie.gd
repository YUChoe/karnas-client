extends Node

## 캡처 드라이버(`capture_driver.gd`)의 녹화 도우미. 드라이버가 자기 경로 옆에서 읽어 자식(`CaptureMovie`)으로 붙이고
## `point`·`tap`·`type`·`wait_room`·`fight_taps` 단계를 `poll` 로 넘긴다.
##
## - 녹화 속도: `--write-movie` 는 프레임마다 고정된 시간(1/fps)을 흘리지만 서버는 실제 시계로 움직인다.
##   `KARNAS_CAPTURE_REALTIME=1` 이면 프레임마다 실제 시계가 그 프레임 시각에 닿을 때까지 기다려
##   영상 속 걷기·전투가 실제 속도로 찍히게 한다. 그리는 쪽이 늦으면 기다리지 못하고 `CAP movie behind` 를 남긴다
## - 마우스: 장면의 `"cursor": true` 면 화살표를 그리고, `point`·`tap` 단계가 그것을 사람처럼 움직여 진짜 마우스
##   입력(`Input.parse_input_event`)으로 누른다. 운영체제 커서는 영상에 찍히지 않는다
## - `type`: 입력칸에 글자를 하나씩 넣는다. `wait_room`: 방이 그 좌표가 될 때까지 기다린다

const ARROW: PackedVector2Array = [Vector2(0, 0), Vector2(0, 17), Vector2(4, 13), Vector2(7, 20),
	Vector2(10, 19), Vector2(7, 12), Vector2(12, 12)]

var _state: GameStateStore = null
var _fps := 30.0
var _realtime := false
var _frames := 0
var _start_usec := 0
var _behind_logged := 0.0
var _rate_usec := 0
var _rate_frames := 0
var _layer: CanvasLayer = null
var _cursor: Control = null
var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _bend := 0.0
var _glide := 0.0
var _t := 0.0
var _sub := 0
var _text := ""
var _typed := 0
var _input: GDScript = null
## 가리키는 곳. 엔티티면 움직이는 동안 매 프레임 다시 찾는다(쥐는 돌아다닌다)
var _spec: Variant = null
## fight_taps: 누르는 중인 단추(-1 쉼, 0 명령, 1 대상), 전투를 보았는가, 끝난 뒤 흐른 초, 내 차례가 된 뒤 흐른 초,
## 누른 뒤 차례가 넘어가기를 기다리는 중
var _part := -1
var _seen := false
var _after := 0.0
var _turn := 0.0
var _waiting := false
var _view: RoomView = null
## 지금 단계(드라이버의 `_step`). 바뀌면 새 단계다
var _current: Dictionary = {}
## 의뢰 진행 단계(`{"qa": ...}`) 도우미(capture_quest.gd). 처음 쓸 때 만든다
var _quest: Node = null
var _graph: Dictionary = {}


func _init(state: GameStateStore, scenario: Dictionary) -> void:
	name = "CaptureMovie"
	_state = state
	var own: Resource = get_script()
	_input = load(own.resource_path.get_base_dir().path_join("capture_input.gd")) as GDScript
	_fps = maxf(OS.get_environment("KARNAS_CAPTURE_FPS").to_float(), 1.0) if OS.has_environment("KARNAS_CAPTURE_FPS") else 30.0
	_realtime = OS.get_environment("KARNAS_CAPTURE_REALTIME") == "1"
	_graph = Protocol.as_dict(scenario.get("graph"))
	_log_timing()
	if not Protocol.as_bool(scenario.get("cursor")):
		return
	_layer = CanvasLayer.new()
	_layer.layer = 128
	add_child(_layer)
	_cursor = Control.new()
	_cursor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cursor.draw.connect(func() -> void:
		_cursor.draw_colored_polygon(ARROW, Color.WHITE)
		var outline := ARROW.duplicate()
		outline.append(ARROW[0])
		_cursor.draw_polyline(outline, Color(0, 0, 0, 0.9), 1.2, true))
	_layer.add_child(_cursor)
	var start: Array = Protocol.as_array(scenario.get("cursor_start", [900, 520]))
	_cursor.position = Vector2(Protocol.as_float(start[0]), Protocol.as_float(start[1]))


## 내 걸음과 공격 알림을 영상 시각(프레임/fps)과 실제 시각 둘로 남긴다. 둘의 간격이 같으면 영상 속도가 맞다
func _log_timing() -> void:
	var video := func() -> float: return Engine.get_process_frames() / _fps
	_state.entities_moved.connect(func(moves: Array, _tick: int) -> void:
		for move: Variant in moves:
			if Protocol.as_string(Protocol.as_dict(move).get("entity_id")) == Protocol.as_string(_state.player.get("id")):
				print("CAP movie step video %.3f real %.3f" % [video.call(), Time.get_ticks_msec() / 1000.0]))
	_state.event_received.connect(func(entry: Dictionary) -> void:
		var key := Protocol.as_string(Protocol.as_dict(entry.get("message")).get("key"))
		if key == "combat.attack_swing":
			print("CAP movie swing video %.3f real %.3f" % [video.call(), Time.get_ticks_msec() / 1000.0]))


## 실제 시계가 이 프레임의 영상 시각에 닿을 때까지 기다린다
func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	if now - _rate_usec >= 5000000:  # 5초마다 실제 초당 프레임
		if _rate_usec > 0:
			print("CAP movie rate %.1f fps" % ((Engine.get_process_frames() - _rate_frames) * 1000000.0 / (now - _rate_usec)))
		_rate_usec = now
		_rate_frames = Engine.get_process_frames()
	if not _realtime:
		return
	if _frames == 0:
		_start_usec = now
	var target := _start_usec + int(_frames * 1000000.0 / _fps)
	_frames += 1
	if now < target:
		OS.delay_usec(target - now)
	elif now - target > 500000:
		# 크게 밀렸다(로그인·굽기). 따라잡으려 하지 않고 지금부터 다시 맞춘다. 작게 밀린 것은 다음 프레임들이 따라잡는다
		if _frames / _fps - _behind_logged >= 5.0:
			_behind_logged = _frames / _fps
			print("CAP movie behind %.2fs at frame %d" % [(now - target) / 1000000.0, _frames])
		_start_usec = now - int((_frames - 1) * 1000000.0 / _fps)


func _start(kind: String, step: Dictionary) -> bool:
	_sub = 0
	_t = 0.0
	match kind:
		"type":
			_text = Protocol.as_string(step.get("type"))
			_typed = 0
			return true
		"wait_room":
			return true
		"fight_taps":
			_part = -1
			_seen = false
			_after = 0.0
			_turn = 0.0
			return _cursor != null
	return _cursor != null and _begin(step.get(kind), step)


## 커서를 spec 쪽으로 옮기기 시작한다. 가리킬 곳이 없으면 거짓
func _begin(spec: Variant, step: Dictionary) -> bool:
	_sub = 0
	_t = 0.0
	var at: Variant = _target(spec)
	if not (at is Vector2):
		return false
	var goal: Vector2 = at
	_spec = spec
	_from = _cursor.position
	_to = goal
	var distance := _from.distance_to(_to)
	_glide = Protocol.as_float(step.get("seconds"), 0.35 + distance / 1300.0)
	_bend = clampf(distance * 0.08, 0.0, 40.0) * (1.0 if int(goal.x + goal.y) % 2 == 0 else -1.0)
	return true


## 단계가 끝났으면 참. 새 단계를 처음 받으면 시작한다
func poll(kind: String, step: Dictionary, delta: float) -> bool:
	if kind == "qa":
		if _quest == null:
			var own: Resource = get_script()
			_quest = (load(own.resource_path.get_base_dir().path_join("capture_den.gd")) as GDScript).new(self, _state, _graph)
			add_child(_quest)
		return _quest.call("poll", step) == true
	if not is_same(step, _current):
		_current = step
		if not _start(kind, step):
			get_parent().call("_fail", "가리킬 곳 %s 이 없다(장면에 cursor 가 있는가)" % JSON.stringify(step.get(kind)))
		return false
	_t += delta
	match kind:
		"type": return _poll_type(step)
		"wait_room":
			var xy := Protocol.as_array(step.get("wait_room"))
			return Protocol.as_int(_state.room.get("x")) == Protocol.as_int(xy[0]) \
				and Protocol.as_int(_state.room.get("y")) == Protocol.as_int(xy[1])
		"fight_taps": return _poll_fight(step, delta)
	return _poll_glide(kind, step)


## 전투가 끝날 때까지 내 차례마다 명령 단추(`command`, 기본 "공격")와 대상을 마우스로 누른다. 이름이 비면 살아 있는 첫 적
func _poll_fight(step: Dictionary, delta: float) -> bool:
	var in_combat := not _state.combat.is_empty() and not Protocol.as_bool(_state.combat.get("is_over"))
	var mine := in_combat and Protocol.as_bool(_state.combat.get("is_my_turn"))
	if _part >= 0:
		if _poll_glide("tap", step):
			_part += 1
			if _part == 1 and _begin({"combatant": step.get("fight_taps"), "last": step.get("last", "")}, step):
				return false
			_part = -1
			_waiting = true
			_turn = 0.0
		return false
	if in_combat:
		_seen = true
		_after = 0.0
	elif _seen:
		_after += delta
		return _after >= 2.0
	if not mine:
		_waiting = false
		_turn = 0.0
		return false
	_turn += delta
	# 상대가 곧바로 마쳐 누르는 사이에 내 차례가 돌아왔으면 차례가 바뀐 것을 못 보므로, 2초 뒤에도 내 차례면 다시 누른다
	if (not _waiting or _turn >= 2.0) and _turn >= Protocol.as_float(step.get("think"), 0.6) \
			and _begin({"text": Protocol.as_string(step.get("command"), "공격")}, step):
		_part = 0
	return false


func _poll_glide(kind: String, step: Dictionary) -> bool:
	if _sub < 2:  # 움직이는 대상(걷는 적, 그것을 따라가는 동작 상자)은 누를 때까지 좇는다
		var now: Variant = _target(_spec)
		if now is Vector2:
			_to = now
	if _sub == 0:
		var k := clampf(_t / _glide, 0.0, 1.0)
		var e := k * k * (3.0 - 2.0 * k)
		var normal := (_to - _from).orthogonal().normalized()
		_move(_from.lerp(_to, e) + normal * _bend * sin(PI * e))
		if k < 1.0:
			return false
		_sub = 1
		_t = 0.0
		return kind == "point"
	# 멈칫한 뒤 누른다(사람은 닿자마자 누르지 않는다)
	if _sub == 1 and _t >= Protocol.as_float(step.get("hover"), 0.18):
		_move(_to)
		var times := 2 if Protocol.as_bool(step.get("double")) else 1
		for turn: int in range(times):
			for pressed: bool in [true, false]:
				var event := InputEventMouseButton.new()
				event.button_index = MOUSE_BUTTON_RIGHT if Protocol.as_bool(step.get("right")) else MOUSE_BUTTON_LEFT
				event.pressed = pressed
				event.double_click = pressed and turn == 1
				event.position = _to
				event.global_position = _to
				Input.parse_input_event(event)
		_cursor.scale = Vector2(0.85, 0.85)
		_sub = 2
		_t = 0.0
	elif _sub == 2 and _t >= 0.12:
		_cursor.scale = Vector2.ONE
		return true
	return false


func _poll_type(step: Dictionary) -> bool:
	var edit := _visible_named(Protocol.as_string(step.get("into"), "DialogueInput")) as LineEdit
	if edit == null or not edit.editable:
		return false
	var gap := 1.0 / Protocol.as_float(step.get("cps"), 4.0)
	if _t < gap:
		return false
	_t = 0.0
	if _typed >= _text.length():
		return true
	_typed += 1
	edit.text = _text.substr(0, _typed)
	edit.caret_column = _typed
	edit.text_changed.emit(edit.text)
	return false


func _move(point: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.relative = point - _cursor.position
	motion.position = point
	motion.global_position = point
	Input.parse_input_event(motion)
	_cursor.position = point


## 화면 좌표. 엔티티 이름(문자열), `{"cell": [x, y]}`, `{"exit": "west"}`, `{"text": "글자"}`(단추나 그 안의 글자),
## `{"choice": n}`(대화 선택지 화면 순번), `{"node": "노드 이름"}`, `{"xy": [x, y]}`. `lift` 는 엔티티 발에서 위로 올릴 px
func _target(value: Variant) -> Variant:
	if not (is_instance_valid(_view) and _view.is_visible_in_tree()):
		_view = _first(func(n: Node) -> bool: return n is RoomView and (n as Control).is_visible_in_tree()) as RoomView
	var view := _view if is_instance_valid(_view) and _view.is_visible_in_tree() else null
	if value is String:
		if view == null:
			return null
		var id := str(_input.call("entity_id", _state.entities, str(value), _names))
		var at: Variant = view.actor_position(id) if not id.is_empty() else null
		if not (at is Vector2):
			return null
		var foot: Vector2 = at
		return view.get_global_transform_with_canvas() * (foot - Vector2(0, 26))
	var spec := Protocol.as_dict(value)
	if spec.has("entity"):  # 엔티티 id. `lift` 만큼 발 위를 가리킨다(눕거나 낮은 것)
		var spot: Variant = view.actor_position(Protocol.as_string(spec.get("entity"))) if view != null else null
		if not (spot is Vector2):
			return null
		var low: Vector2 = spot
		return view.get_global_transform_with_canvas() * (low - Vector2(0, Protocol.as_float(spec.get("lift"))))
	var xy := Protocol.as_array(spec.get("xy"))
	if xy.size() == 2:
		return Vector2(Protocol.as_float(xy[0]), Protocol.as_float(xy[1]))
	var cell: Variant = null
	if spec.has("cell"):
		cell = IsoGrid.parse_cell(spec.get("cell"))
	elif spec.has("exit"):
		cell = IsoGrid.parse_cell(Protocol.as_dict(Protocol.as_dict(_state.room.get("layout")).get("exits")).get(spec.get("exit")))
	if cell is Vector2i and view != null:
		return view.get_global_transform_with_canvas() * (view._view_transform() * IsoGrid.cell_to_local(cell))
	if spec.has("combatant"):  # 전투 무대의 참가자(전투 상태의 enemies·allies 이름)
		return _combatant_at(Protocol.as_string(spec.get("combatant")), Protocol.as_string(spec.get("last")))
	var control: Control = null
	if spec.has("choice"):  # 대화 선택지 n 번째(화면 순번)
		var box := _visible_named("ChoiceButtons")
		var n := Protocol.as_int(spec.get("choice")) - 1
		control = box.get_child(n) as Control if box != null and n < box.get_child_count() else null
	elif spec.has("meta"):  # 소지품 칸(`item:<id>`)
		control = _first(func(n: Node) -> bool: return n is Control and n.get_meta("pad_key", "") == spec.get("meta") and (n as Control).is_visible_in_tree()) as Control
	elif spec.has("entity_row"):  # 목록 패널의 그 엔티티 줄
		control = _first(func(n: Node) -> bool: return n is EntityButton and (n as EntityButton).entity_id == spec.get("entity_row") and (n as Control).is_visible_in_tree()) as Control
	elif spec.has("node"):
		control = _visible_named(Protocol.as_string(spec.get("node")))
	elif spec.has("text"):
		control = _button_with(Protocol.as_string(spec.get("text")))
	return control.get_global_rect().get_center() if control != null else null


## last: 다른 적이 살아 있으면 고르지 않을 이름(우두머리). 참가자가 없으면 null
func _combatant_at(name: String, last: String = "") -> Variant:
	var stage := _first(func(n: Node) -> bool: return n is CombatStage and (n as Control).is_visible_in_tree()) as CombatStage
	if stage == null:
		return null
	for side: String in ["enemies", "allies"]:
		for value: Variant in Protocol.as_array(_state.combat.get(side)):
			var combatant := Protocol.as_dict(value)
			var label: Variant = combatant.get("name")
			if side == "enemies" and Protocol.as_int(combatant.get("hp"), 1) <= 0:
				continue
			var called := _names(label) if label is Dictionary else ([str(label)] as Array[String])
			if (name.is_empty() and (last.is_empty() or not last in called)) or (not name.is_empty() and name in called):
				var at: Variant = stage.actor_position(Protocol.as_string(combatant.get("id")))
				if at is Vector2:
					var local: Vector2 = at
					return stage.get_global_transform_with_canvas() * (local - Vector2(0, 18))
	if not name.is_empty():
		return _combatant_at("", last)  # 고른 적이 쓰러졌으면 남은 적
	return null if last.is_empty() else _combatant_at("")


func _names(value: Variant) -> Array[String]:
	var names := Protocol.as_dict(value)
	return [str(names.get("ko", "")), str(names.get("en", ""))]


## 보이는 단추 가운데 글자(자신이나 안의 Label)가 그것과 같은 것, 없으면 그것을 담은 것
func _button_with(text: String) -> Control:
	for exact: bool in [true, false]:
		var hit := _first(func(n: Node) -> bool:
			if not (n is BaseButton) or not (n as Control).is_visible_in_tree() or (n as BaseButton).disabled:
				return false
			var texts: Array[String] = [(n as Button).text if n is Button else ""]
			for label: Node in n.find_children("*", "Label", true, false):
				texts.append((label as Label).text)
			for own: String in texts:
				if own == text or (not exact and own.contains(text)):
					return true
			return false)
		if hit != null:
			return hit as Control
	return null


func _visible_named(name: String) -> Control:
	return _first(func(n: Node) -> bool: return n.name == name and n is Control and (n as Control).is_visible_in_tree()) as Control


func _first(check: Callable, node: Node = null) -> Node:
	var at: Node = node if node != null else get_tree().root
	if check.call(at):
		return at
	for child: Node in at.get_children():
		var hit := _first(check, child)
		if hit != null:
			return hit
	return null
