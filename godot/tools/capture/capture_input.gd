extends RefCounted

## 캡처 드라이버(`capture_driver.gd`)가 쓰는 입력 흉내와 실행 기록 도우미. 드라이버가 자기 경로 옆에서 읽는다
## (다른 체크아웃의 프로젝트에 파일 경로로 붙여도 같이 읽히게 class_name 을 두지 않는다).


## 키를 한 번 눌렀다 뗀다. 이름은 `OS.find_keycode_from_string` 이 읽는 것(1, Enter, Escape, Down, L).
## `WheelDown`·`WheelUp` 은 대화 대사 칸 위의 마우스 휠, `DragUp`·`DragDown` 은 그 위의 터치 끌기(손가락 방향)다
static func key(name: String) -> void:
	if name.begins_with("Wheel") or name.begins_with("Drag"):
		_pointer(name)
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
