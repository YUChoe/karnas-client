extends RefCounted

## 캡처 드라이버(`capture_driver.gd`)가 쓰는 입력 흉내와 실행 기록 도우미. 드라이버가 자기 경로 옆에서 읽는다
## (다른 체크아웃의 프로젝트에 파일 경로로 붙여도 같이 읽히게 class_name 을 두지 않는다).


## 키를 한 번 눌렀다 뗀다. 이름은 `OS.find_keycode_from_string` 이 읽는 것(1, Enter, Escape, Down, L).
## `WheelDown`·`WheelUp` 은 대화 대사 칸 위의 마우스 휠, `DragUp`·`DragDown` 은 그 위의 터치 끌기(손가락 방향)다
## `Pad:A`(a, b, x, y, lb, rb, back, start, up, down, left, right)는 패드 버튼, `Stick:x,y:ms` 는 왼쪽 스틱을
## 화면 좌표(아래가 +y)로 ms 동안 기울였다가 놓는다. 스틱 단계는 바로 넘어가므로 뒤에 `wait` 를 둔다
## `Pad:lt`·`Pad:rt` 는 트리거를 끝까지 당겼다 놓고, `RStick:y:ms` 는 오른쪽 스틱을 위아래로 ms 동안 민다
static func key(name: String) -> void:
	if name.begins_with("Wheel") or name.begins_with("Drag"):
		_pointer(name)
		return
	if name.begins_with("Pad:"):
		pad(name.trim_prefix("Pad:"))
		return
	if name.begins_with("Hold:"):  # Hold:start:1200 — 버튼을 ms 동안 누르고 있다가 뗀다. lt·rt 는 트리거
		var held := name.split(":")
		var tree := Engine.get_main_loop() as SceneTree
		if held[1] in ["lt", "rt"]:
			var trigger := JOY_AXIS_TRIGGER_LEFT if held[1] == "lt" else JOY_AXIS_TRIGGER_RIGHT
			_axis(trigger, 1.0)
			tree.create_timer(held[2].to_float() / 1000.0).timeout.connect(func() -> void: _axis(trigger, 0.0))
			return
		_button(held[1], true)
		tree.create_timer(held[2].to_float() / 1000.0).timeout.connect(
			func() -> void: _button(held[1], false))
		return
	if name == "LT+B":  # LT 를 누른 채 B
		_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
		Input.flush_buffered_events()
		pad("b")
		Input.flush_buffered_events()
		_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
		return
	if name.begins_with("PadFocus:"):  # 열린 소지품 창에서 그 이름의 아이템 칸에 포커스(자리 잡기용)
		var root := (Engine.get_main_loop() as SceneTree).root
		var state := root.get_node("GameState") as GameStateStore
		for keeper_node: Node in root.find_children("FocusKeeper", "", true, false):
			var keeper := keeper_node as FocusKeeper
			if not keeper.window().is_visible_in_tree():
				continue
			for value: Variant in Protocol.as_array(state.inventory.get("items")):
				var item := Protocol.as_dict(value)
				var names := Protocol.as_dict(item.get("name"))
				if name.trim_prefix("PadFocus:") in [names.get("en"), names.get("ko")]:
					var cell := keeper.find_key("item:" + Protocol.as_string(item.get("id")))
					if cell != null:
						keeper.focus_to(cell)
						return
			var named := keeper.window().find_child(name.trim_prefix("PadFocus:"), true, false) as Control
			if named != null and named.is_visible_in_tree():  # 이름이 그것인 컨트롤(설정의 LogoutButton 등)
				keeper.focus_to(named)
				return
		# 그 글자인 보이는 단추(방 화면의 동작 목록 [경매장 열기], 경매장의 [올리기] 등). FocusKeeper 창 밖이면 그냥 잡는다
		for found: Node in root.find_children("*", "Button", true, false):
			var button: Button = found
			if button.text == name.trim_prefix("PadFocus:") and button.is_visible_in_tree():
				if button.focus_mode == Control.FOCUS_NONE:
					button.focus_mode = Control.FOCUS_ALL
				button.grab_focus()
				return
		return
	if name.begins_with("PadTarget:"):  # 그 이름의 엔티티가 고른 대상이 될 때까지 RB 를 누른다
		_pad_target(name.trim_prefix("PadTarget:"))
		return
	if name.begins_with("PadFight:"):  # 전투가 끝날 때까지(최대 초) 내 차례마다 X·A 를 누른다
		_pad_fight(name.trim_prefix("PadFight:").to_float())
		return
	if name.begins_with("RStick:"):  # RStick:0.8:600 — 오른쪽 스틱 위아래(아래가 +)
		var right := name.split(":")
		_axis(JOY_AXIS_RIGHT_Y, right[1].to_float())
		(Engine.get_main_loop() as SceneTree).create_timer(right[2].to_float() / 1000.0).timeout.connect(
			func() -> void: _axis(JOY_AXIS_RIGHT_Y, 0.0))
		return
	if name.begins_with("Stick:"):
		var parts := name.trim_prefix("Stick:").split(":")
		var xy := parts[0].split(",")
		stick([xy[0].to_float(), xy[1].to_float()])
		var ms := parts[1].to_float() if parts.size() > 1 else 900.0
		(Engine.get_main_loop() as SceneTree).create_timer(ms / 1000.0).timeout.connect(func() -> void: stick([]))
		return
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = OS.find_keycode_from_string(name)
		event.physical_keycode = event.keycode
		event.pressed = pressed
		Input.parse_input_event(event)


static func _pointer(name: String) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var lines := tree.root.find_child("DialogueLines", true, false) as Control
	var at := lines.get_global_rect().get_center()
	if name.begins_with("Wheel"):
		for pressed: bool in [true, false]:
			var wheel := InputEventMouseButton.new()
			wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN if name == "WheelDown" else MOUSE_BUTTON_WHEEL_UP
			wheel.pressed = pressed
			wheel.factor = 1.0
			wheel.position = at
			wheel.global_position = at
			Input.parse_input_event(wheel)
		return
	var drag := InputEventScreenDrag.new()
	drag.position = at
	drag.relative = Vector2(0, -60 if name == "DragUp" else 60)
	Input.parse_input_event(drag)


## 아이소 화면의 발 위치를 마우스로 누른다(`RoomView._gui_input` 그대로)
static func click(view: RoomView, foot: Vector2, double: bool, right: bool) -> void:
	for turn: int in range(2 if double else 1):
		for pressed: bool in [true, false]:
			var event := InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_RIGHT if right else MOUSE_BUTTON_LEFT
			event.pressed = pressed
			event.double_click = pressed and turn == 1
			event.position = foot - Vector2(0, 14)
			view._gui_input(event)


## 네트워크가 끊긴 것처럼 소켓만 닫는다. 연결이 스스로 다시 붙고 로그인 화면이 뜬다(`reconnect` 단계)
static func drop(root: Node, _value: Variant = null) -> void:
	(root.find_child("Connection", true, false) as Connection)._socket.close()


## 서버가 보낸 것처럼 프레임 하나를 디스패처에 넣는다(`fake` 단계). 아직 서버가 보내지 않는 메시지의 화면을
## 찍을 때 쓴다. `target` 이 방 엔티티 이름(영어·한국어)이면 그 id 로 바꾼다. 프레임 안 어디든 `"@me"` 는 내 id,
## `"@Small Rat"`·`"@Small Rat#2"` 는 그 이름의 방 엔티티 가운데 id 순으로 첫째·둘째의 id 다(가짜 `combat_state` 용)
static func fake(root: Node, value: Variant) -> void:
	var frame := Protocol.as_dict(value).duplicate(true)
	var state := root.get_node("GameState") as GameStateStore
	for entity: Variant in state.entities.values():
		var name := Protocol.as_dict(Protocol.as_dict(entity).get("name"))
		if frame.get("target") in [name.get("en"), name.get("ko")]:
			frame["target"] = Protocol.as_string(Protocol.as_dict(entity).get("id"))
	frame = Protocol.as_dict(_resolve_ids(frame, state))
	(root.find_child("Connection", true, false) as Connection).dispatcher.handle_frame(JSON.stringify(frame))


static func _resolve_ids(value: Variant, state: GameStateStore) -> Variant:
	if value is Array:
		var list: Array = value
		return list.map(func(item: Variant) -> Variant: return _resolve_ids(item, state))
	if value is Dictionary:
		var dict: Dictionary = value
		var out := {}
		for key: Variant in dict:
			out[key] = _resolve_ids(dict[key], state)
		return out
	if not (value is String) or not Protocol.as_string(value).begins_with("@"):
		return value
	var text := Protocol.as_string(value).substr(1)
	if text == "me":
		return Protocol.as_string(state.player.get("id"))
	var parts := text.split("#")
	var nth := int(parts[1]) if parts.size() > 1 else 1
	var ids: Array[String] = []
	for entity: Variant in state.entities.values():
		var name := Protocol.as_dict(Protocol.as_dict(entity).get("name"))
		if parts[0] in [name.get("en"), name.get("ko")]:
			ids.append(Protocol.as_string(Protocol.as_dict(entity).get("id")))
	ids.sort()
	return ids[nth - 1] if nth >= 1 and nth <= ids.size() else text


## 서버 접근(`approach`)의 시작·끝을 실행 기록에 남긴다. clock: 드라이버의 경과 초
static func log_approach(state: GameStateStore, clock: Callable) -> void:
	state.approach.changed.connect(func() -> void:
		print("CAP %.1f approach seq %d %s" % [clock.call(), state.approach.seq, state.approach.goal]))
	state.approach.ended.connect(func(seq: int, reason: String, _m: Dictionary) -> void:
		print("CAP %.1f approach ended %d %s" % [clock.call(), seq, reason]))
	# 패드 걷기 간격을 잰다(`move_to` 를 보낸 시각과 서버가 알린 내 걸음 시각, ms)
	var root := (Engine.get_main_loop() as SceneTree).root
	var sender := root.find_child("ActionSender", true, false) as ActionSender
	if sender != null:
		sender.action_sent.connect(func(_seq: int, verb: String, _t: String, params: Dictionary) -> void:
			if verb == "move_to" or verb == "move":
				print("CAP pad %d sent %s %s" % [Time.get_ticks_msec(), verb, params]))
	state.entities_moved.connect(func(moves: Array, _tick_ms: int) -> void:
		var me := Protocol.as_string(state.player.get("id"))
		for move: Variant in moves:
			if Protocol.as_string(Protocol.as_dict(move).get("entity_id")) == me:
				print("CAP pad %d step %s" % [Time.get_ticks_msec(), Protocol.as_dict(move).get("to")]))
	state.room_changed.connect(func() -> void:
		print("CAP pad %d room %s self %s exits %s blocked %s" % [Time.get_ticks_msec(), state.room.get("id"), state.self_cell, Protocol.as_dict(state.room.get("layout")).get("exits"), Protocol.as_dict(state.room.get("layout")).get("blocked")]))


## 패드 버튼을 한 번 눌렀다 뗀다. a, b, x, y, lb, rb, back, start, up, down, left, right
static func pad(value: Variant) -> void:
	if str(value).to_lower() in ["lt", "rt"]:
		var trigger := JOY_AXIS_TRIGGER_LEFT if str(value).to_lower() == "lt" else JOY_AXIS_TRIGGER_RIGHT
		_axis(trigger, 1.0)
		Input.flush_buffered_events()
		_axis(trigger, 0.0)
		return
	_button(str(value), true)
	_button(str(value), false)


static func _button(name: String, pressed: bool) -> void:
	var buttons := {"a": JOY_BUTTON_A, "b": JOY_BUTTON_B, "x": JOY_BUTTON_X, "y": JOY_BUTTON_Y,
		"lb": JOY_BUTTON_LEFT_SHOULDER, "rb": JOY_BUTTON_RIGHT_SHOULDER, "back": JOY_BUTTON_BACK,
		"start": JOY_BUTTON_START, "up": JOY_BUTTON_DPAD_UP, "down": JOY_BUTTON_DPAD_DOWN,
		"left": JOY_BUTTON_DPAD_LEFT, "right": JOY_BUTTON_DPAD_RIGHT}
	var event := InputEventJoypadButton.new()
	event.button_index = buttons.get(name.to_lower(), JOY_BUTTON_A)
	event.pressed = pressed
	Input.parse_input_event(event)


static func _axis(axis: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	Input.parse_input_event(event)


static func _pad_target(entity_name: String) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var pad_node := tree.root.find_child("MainPad", true, false) as MainPad
	var state := tree.root.get_node("GameState") as GameStateStore
	var left := [24]
	var names_of := func(value: Variant) -> Array:
		var names := Protocol.as_dict(value)
		return [str(names.get("ko", "")), str(names.get("en", ""))]
	# "이름#2" 도 받는다(`entity_id`)
	var wanted := entity_id(state.entities, entity_name, names_of)
	var step := func(again: Callable) -> void:
		if pad_node.target() == wanted or left[0] <= 0:
			return
		left[0] -= 1
		pad("rb")
		tree.create_timer(0.15).timeout.connect(again.bind(again))
	step.call(step)


static func _pad_fight(seconds: float) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var combat := tree.root.find_children("*", "CombatScreen", true, false)
	if combat.is_empty():
		return
	var screen := combat[0] as CombatScreen
	var end_ms := Time.get_ticks_msec() + int(seconds * 1000.0)
	var step := func(again: Callable) -> void:
		if Time.get_ticks_msec() > end_ms or not screen.is_visible_in_tree():
			return
		match screen.flow().stage:
			CombatFlow.Stage.COMMAND: pad("x")
			CombatFlow.Stage.TARGET: pad("a")
		tree.create_timer(0.7).timeout.connect(again.bind(again))
	tree.create_timer(0.7).timeout.connect(step.bind(step))


## 왼쪽 스틱을 기울인다. value 는 [x, y], 화면 좌표(아래가 +y). 빈 배열이면 놓는다
static func stick(value: Variant) -> void:
	var pair := Protocol.as_array(value)
	var at := Vector2.ZERO if pair.size() != 2 else Vector2(Protocol.as_float(pair[0]), Protocol.as_float(pair[1]))
	for axis: JoyAxis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
		var event := InputEventJoypadMotion.new()
		event.axis = axis
		event.axis_value = at.x if axis == JOY_AXIS_LEFT_X else at.y
		Input.parse_input_event(event)



## JSON 이 소수로 읽은 정수(칸 `[2.0, 2.0]` 등)를 정수로 되돌린다. 서버는 `move_to` 칸에 정수만 받는다
static func ints(value: Variant) -> Variant:
	if value is float and is_equal_approx(value, roundf(value)):
		return int(value)
	if value is Array:
		var list: Array = value
		return list.map(ints)
	if value is Dictionary:
		var dict: Dictionary = value
		var out := {}
		for key: Variant in dict:
			out[key] = ints(dict[key])
		return out
	return value


## 실행 기록에 남길 단계. 로그인·가입의 비밀번호는 가린다
static func masked(step: Dictionary) -> Dictionary:
	var out := step.duplicate(true)
	for kind: String in ["login", "register"]:
		var form := Protocol.as_dict(out.get(kind))
		if form.has("password"):
			form["password"] = "***"
			out[kind] = form
	return out


## 장면의 엔티티 이름 → id. "A|B" 는 방에 있는 첫 이름, "이름#2" 는 그 이름 엔티티 가운데 id 순 둘째다
## (같은 이름이 여럿일 때). 이름은 한국어·영어 이름이나 id 다. 없으면 빈 문자열
static func entity_id(entities: Dictionary, name: String, names_of: Callable) -> String:
	for alt: String in name.split("|"):
		var nth := 1
		var base := alt
		var mark := alt.rfind("#")
		if mark > 0 and alt.substr(mark + 1).is_valid_int():
			nth = alt.substr(mark + 1).to_int()
			base = alt.substr(0, mark)
		var ids: Array[String] = []
		for value: Variant in entities.values():
			var entity := Protocol.as_dict(value)
			var names: Array = names_of.call(entity.get("name"))
			if base in names or str(entity.get("id")) == base:
				ids.append(str(entity.get("id")))
		ids.sort()
		if nth >= 1 and ids.size() >= nth:
			return ids[nth - 1]
	return ""
