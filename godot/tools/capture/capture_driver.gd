extends Node

## 화면 캡처 도구(`tools/capture/run.py`)의 장면 실행기.
##
## run.py 가 실행 동안만 `override.cfg` 로 autoload 에 넣는다. 평소 실행과 배포 빌드에는 들어가지 않는다
## (`tools/*` 는 내보내기에서 빠진다). 장면 파일의 `steps` 를 차례로 실행하고, 단계마다 서버 응답이
## 끝나고 상태가 잠잠해질 때까지(`settle` 초) 기다린 뒤 다음으로 넘어간다. 실패하면 화면을 `_fail-<n>.png`
## 로 남기고 종료 코드 2 로 끝난다. 단계 종류는 `tools/capture/README.md` 에 적었다.
## 표준 출력의 `CAP ` 줄이 실행 기록이다. run.py 가 모아 보여 준다.

const STEP_TIMEOUT := 30.0
const MOVE_TIMEOUT := 20.0
const TURN_GAP := 0.8
## `wait_for: baked` 가 굽기 대기열이 비어 있기를 바라는 연속 시간(초)
const BAKED_QUIET := 0.6
const KINDS: Array[String] = [
	"qa", "register", "login", "locale", "move", "talk", "attack", "equip", "unequip", "use", "action",
	"choose", "buy", "input", "end_dialogue", "fill", "press", "inventory", "select_slot", "status",
	"wait", "wait_for", "wait_event", "seek", "fight", "shot", "click", "list_click", "panel", "verb", "key", "reconnect", "spin",
	"descend", "advance", "step_on", "market", "trade", "fake", "point", "tap", "type", "wait_room", "fight_taps",
]

var _state: GameStateStore = null
var _translator: TranslatorService = null
var _out := ""
var _locale := ""
var _settle_default := 1.0
var _total_timeout := 300.0
var _steps: Array = []
var _index := 0
var _step: Dictionary = {}
var _kind := ""
## 0: 다음 단계, 1: 단계 진행 중, 2: 잠잠해지기를 기다림
var _phase := 0
var _sub := 0
var _elapsed := 0.0
var _quiet := 0.0
var _clock := 0.0
var _events: Array[String] = []
var _event_mark := 0
## 직전 단계가 시작될 때의 `_events` 길이. `wait_event` 는 직전 단계 동안 온 이벤트부터 본다
var _prev_mark := 0
var _room_key := ""
var _target_id := ""
var _path: Array = []
var _turn_wait := 0.0
var _combat_seen := false
## 연결이 READY 로 이어진 시간. 로그인 버튼은 연결 전에도 눌리므로 이것을 본다
var _connected_for := 0.0
## 이 단계에서 보낸 마지막 요청. 응답을 빠뜨리는 요청이 있어 응답 대신 상태 변화로도 정착을 판단한다
var _last_seq := 0
var _changed := false
var _baked_for := 0.0
## 입력 흉내·실행 기록 도우미(capture_input.gd)와 던전 걷기 도우미(capture_walk.gd). 이 스크립트 옆에서 읽는다
var _input: GDScript = null
var _walk: RefCounted = null


func _ready() -> void:
	var own: Resource = get_script()
	_input = load(own.resource_path.get_base_dir().path_join("capture_input.gd")) as GDScript
	_out = OS.get_environment("KARNAS_CAPTURE_OUT")
	_state = get_node_or_null("/root/GameState") as GameStateStore
	_translator = get_node_or_null("/root/Translator") as TranslatorService
	_walk = (load(own.resource_path.get_base_dir().path_join("capture_walk.gd")) as GDScript).new(_state, _send)
	var text := FileAccess.get_file_as_string(OS.get_environment("KARNAS_CAPTURE_SCENARIO"))
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary) or _state == null:
		_fail("장면 파일을 읽지 못했다")
		return
	var scenario: Dictionary = parsed
	_steps = Protocol.as_array(scenario.get("steps"))
	_locale = Protocol.as_string(scenario.get("locale", "ko"), "ko")
	_settle_default = Protocol.as_float(scenario.get("settle"), 1.0)
	_total_timeout = Protocol.as_float(scenario.get("timeout"), 300.0)
	var reset := func() -> void:
		_quiet = 0.0
		_changed = true
	for changed: Signal in [_state.inventory_changed, _state.dialogue_changed, _state.combat_changed, _state.room_changed]:
		changed.connect(reset)
	_state.event_received.connect(_on_event); _input.call("log_approach", _state, func() -> float: return _clock)
	add_child((load(own.resource_path.get_base_dir().path_join("capture_movie.gd")) as GDScript).new(_state, scenario))  # 녹화·그린 마우스
	print("CAP start %d steps" % _steps.size())


func _process(delta: float) -> void:
	if _state == null:
		return
	_clock += delta
	if _clock > _total_timeout:
		_fail("전체 시간 초과 %.0f초" % _total_timeout)
		return
	_elapsed += delta
	_quiet += delta
	if _state.connection_state == Connection.State.READY:
		_connected_for += delta
	else:
		_connected_for = 0.0
	if _phase == 0:
		_next()
	elif _phase == 1:
		if _elapsed > Protocol.as_float(_step.get("timeout"), STEP_TIMEOUT):
			_fail("단계 시간 초과")
		elif _poll(delta):
			_phase = 2
			_elapsed = 0.0
	elif _phase == 2:
		var settle := Protocol.as_float(_step.get("settle"), _settle_default)
		if _kind in ["wait", "shot", "locale", "wait_for", "wait_event"]:
			settle = 0.0
		var resolved := _last_seq == 0 or not _sender().is_pending(_last_seq)
		if _quiet >= settle and (resolved or _changed):
			_phase = 0


func _next() -> void:
	if _index >= _steps.size():
		print("CAP done %.1fs" % _clock)
		get_tree().quit(0)
		return
	_step = Protocol.as_dict(_steps[_index])
	_baked_for = 0.0
	_index += 1
	_kind = ""
	for kind: String in KINDS:
		if _step.has(kind):
			_kind = kind
			break
	if _kind.is_empty():
		_fail("모르는 단계 %s" % JSON.stringify(_step))
		return
	_phase = 1
	_sub = 0
	_elapsed = 0.0
	_quiet = 0.0
	_last_seq = 0
	_changed = false
	_prev_mark = _event_mark
	_event_mark = _events.size()
	print("CAP %.1f step %d %s" % [_clock, _index, JSON.stringify(_input.call("masked", _step))])
	_start()


## 한 번 보내고 끝나는 단계는 여기서 보낸다. 기다림이 있는 단계는 `_poll` 이 맡는다
func _start() -> void:
	var value: Variant = _step[_kind]
	match _kind:
		"locale":
			_locale = str(value)
			_translator.set_locale(_locale)
		"move":
			_room_key = _current_room()
			_send("move", "", {"direction": str(value)})
		"talk", "attack": _send(_kind, _entity_id(str(value)))
		"equip", "use":
			_send(_kind, _item_id(str(value), false))
		"unequip":
			_send(_kind, _item_id(str(value), true))
		"action":
			var target := Protocol.as_string(_step.get("target", ""))
			var resolved := _entity_id(target, false)
			if resolved.is_empty() and not target.is_empty():
				resolved = _item_id(target, Protocol.as_bool(_step.get("equipped")), false)
			_send(str(value), resolved if not resolved.is_empty() else target, Protocol.as_dict(_input.call("ints", _step.get("params"))))
		"choose": _send("dialogue_choice", "", {"choice": Protocol.as_int(value)})
		"buy":
			var choice := _buy_choice(str(value))
			if choice >= 0:
				_send("dialogue_choice", "", {"choice": choice})
		"end_dialogue": _send("dialogue_end")
		"fill":
			var edit := _visible(str(value)) as LineEdit
			if edit == null:
				_fail("입력칸 %s 이 보이지 않는다" % value)
				return
			edit.text = Protocol.as_string(_step.get("text", ""))
			edit.text_changed.emit(edit.text)
		"spin":
			var spin := _visible(str(value)) as SpinBox
			if spin == null: _fail("수량 상자 %s 이 보이지 않는다" % value)
			else: spin.value = Protocol.as_float(_step.get("value"))
		"inventory":
			var modal := _find(get_tree().root, func(n: Node) -> bool: return n is InventoryScreen) as InventoryScreen
			if Protocol.as_bool(value): modal.open()
			else: modal.close()
		"select_slot":
			var screen := _find(get_tree().root, func(n: Node) -> bool: return n is InventoryScreen) as InventoryScreen
			if _step.has("item"): screen._select_item(_item_id(str(_step.get("item")), false))
			else: (screen.get_node("%EquipmentPanel") as EquipmentPanel).cell(str(value)).pressed.emit()
		"status": _press("StatusButton" if Protocol.as_bool(value) else "StatusClose")
		"seek":
			_path = Protocol.as_array(_step.get("path")).duplicate()
			_room_key = ""
		"fight":
			_target_id = _entity_id(str(value))
			_combat_seen = false
			_turn_wait = 0.0
			# 이미 전투 중이면 내 차례에 `_poll_fight` 가 공격한다
			if _state.combat.is_empty() or Protocol.as_bool(_state.combat.get("is_over")):
				_send("attack", _target_id)
		"shot": _shot(str(value))
		"reconnect", "fake": _input.call("drop" if _kind == "reconnect" else "fake", get_tree().root, value)
		"key": _input.call("key", str(value))
		"click": _click(Protocol.as_string(_state.player.get("id")) if str(value) == "@me" else _entity_id(str(value)))
		"descend": _walk.call("reset", Protocol.as_bool(_step.get("continue")))
		"advance": _walk.call("start_advance", Protocol.as_int(value), Protocol.as_float(_step.get("calm"), 1.5), Protocol.as_bool(_step.get("until_combat")))
		"step_on": _walk.call("start_step_on", _entity_id(str(value)))
		"market", "trade": (load(_input.resource_path.get_base_dir().path_join("capture_%s.gd" % _kind)) as GDScript).call("run", get_tree().root, _translator, Protocol.as_dict(value), _fail)
		"list_click":
			var id := _entity_id(str(value))
			var row := _find(get_tree().root, func(n: Node) -> bool:
				return n is EntityButton and (n as EntityButton).entity_id == id and (n as Control).is_visible_in_tree()) as EntityButton
			if row == null:
				_fail("목록에 %s 이 없다" % value)
			elif Protocol.as_bool(_step.get("double")):
				row.activated.emit(id)
			else:
				row.pressed.emit()
		"panel": (_find(get_tree().root, func(n: Node) -> bool: return n is MainArea) as MainArea).set_panel_open(Protocol.as_bool(value))
		"verb":
			var label := _translator.t("ui.verb.%s" % value)
			var verb_button := _find(get_tree().root, func(n: Node) -> bool:
				return n is Button and (n as Button).text == label and n.get_parent().name == "VerbButtons") as Button
			if verb_button == null:
				_fail("팝오버에 %s 버튼이 없다" % label)
			else:
				verb_button.pressed.emit()


## 단계가 끝났으면 참
func _poll(delta: float) -> bool:
	if _phase != 1:
		return false
	var value: Variant = _step[_kind]
	match _kind:
		"register":
			return _poll_register(Protocol.as_dict(value))
		"login":
			return _poll_login(Protocol.as_dict(value))
		"move":
			return _current_room() != _room_key
		"press":
			var button := _visible(str(value)) as Button
			if button == null or button.disabled:
				return false
			button.pressed.emit()
			return true
		"input":
			var edit := _visible("DialogueInput") as LineEdit
			if edit == null or not edit.editable:
				return false
			edit.text = str(value)
			edit.text_submitted.emit(edit.text)
			return true
		"wait":
			return _elapsed >= Protocol.as_float(value)
		"wait_for":
			if str(value) == "baked":
				return _poll_baked(delta)
			return _condition(str(value))
		"wait_event":
			for i: int in range(_prev_mark, _events.size()):
				if _events[i].begins_with(str(value)):
					return true
			return false
		"seek":
			return _poll_seek(str(value))
		"fight":
			return _poll_fight(delta)
		"descend":
			return _walk.call("poll", _entity_id(str(value), false), _events.slice(_event_mark).has("dungeon.cleared"), delta,
				_sender().is_pending(_last_seq), _quiet) == true
		"point", "tap", "type", "wait_room", "fight_taps", "qa": return get_node("CaptureMovie").call("poll", _kind, _step, delta) == true
		"advance", "step_on":
			return _walk.call("poll_" + _kind, delta, _sender().is_pending(_last_seq), _quiet) == true
	return true


func _poll_register(form: Dictionary) -> bool:
	var login := _screen("Login")
	var register := _screen("Register")
	if _sub == 0:
		var open := _visible("RegisterButton", login) as Button
		if open == null or open.disabled or _connected_for < 1.0:
			return false
		open.pressed.emit()
		_sub = 1
	elif _sub == 1:
		var submit := _visible("SubmitButton", register) as Button
		if submit == null:
			return false
		var password := Protocol.as_string(form.get("password"))
		var fields := {
			"UsernameEdit": Protocol.as_string(form.get("username")), "PasswordEdit": password,
			"ConfirmEdit": password, "EmailEdit": Protocol.as_string(form.get("email", "")),
		}
		for name: String in fields:
			var edit := register.find_child(name, true, false) as LineEdit
			edit.text = str(fields[name])
			edit.text_changed.emit(edit.text)
		(register.find_child("AgeCheck", true, false) as CheckBox).button_pressed = true
		submit.pressed.emit()
		_sub = 2
	elif _sub == 2:
		return login.is_visible_in_tree()  # 가입이 끝나면 로그인 화면으로 돌아간다
	return false


func _poll_login(form: Dictionary) -> bool:
	if _sub == 0:
		var login := _screen("Login")
		var submit := _visible("SubmitButton", login) as Button
		if submit == null or submit.disabled or _connected_for < 1.0:
			return false
		for pair: Array in [["UsernameEdit", "username"], ["PasswordEdit", "password"]]:
			var edit := login.find_child(str(pair[0]), true, false) as LineEdit
			edit.text = Protocol.as_string(form.get(str(pair[1])))
			edit.text_changed.emit(edit.text)
		submit.pressed.emit()
		_sub = 1
	elif _sub == 1:
		if not _state.authenticated or _state.inventory.is_empty() or _state.room.is_empty():
			return false
		_translator.set_locale(_locale)
		_sub = 2
		_elapsed = 0.0
	elif _sub == 2:
		# 첫 화면이 그려질 시간. 뒤에 `wait_for: baked` 를 두는 장면은 `"show"` 로 줄인다
		return _elapsed >= Protocol.as_float(_step.get("show"), 2.0)
	return false


## 경로를 따라 한 칸씩 옮기며 이름이 맞는 엔티티가 방에 보이면 멈춘다. 경로가 끝나면 그 자리에서 기다린다
func _poll_seek(name: String) -> bool:
	if not _entity_id(name, false).is_empty():
		return true
	if _current_room() == _room_key or _path.is_empty():
		return false
	_room_key = _current_room()
	_send("move", "", {"direction": str(_path.pop_front())})
	return false


func _poll_fight(delta: float) -> bool:
	var in_combat := not _state.combat.is_empty() and not Protocol.as_bool(_state.combat.get("is_over"))
	if in_combat:
		_combat_seen = true
	elif _combat_seen and _quiet >= 2.0:  # 끝난 직후 다른 적이 덤비면(던전 우두머리 방) 이어 싸운다
		return true
	if not in_combat or not Protocol.as_bool(_state.combat.get("is_my_turn")) or _sender().is_pending(_last_seq):
		_turn_wait = 0.0
		return false
	_turn_wait += delta
	if _turn_wait >= TURN_GAP:
		_turn_wait = 0.0
		_send("attack", str(_walk.call("living_target", _target_id)))
	return false


## 화면의 모든 3D 외형 굽기(`Look3DSprites`)가 `BAKED_QUIET` 초 동안 잇달아 비어 있으면 참
func _poll_baked(delta: float) -> bool:
	var busy := _find(get_tree().root, func(n: Node) -> bool:
		return n is Look3DSprites and not (n as Look3DSprites).is_ready())
	_baked_for = 0.0 if busy != null else _baked_for + delta
	return _baked_for >= BAKED_QUIET


func _condition(name: String) -> bool:
	var in_combat := not _state.combat.is_empty() and not Protocol.as_bool(_state.combat.get("is_over"))
	match name:
		"dialogue": return not _state.dialogue.is_empty()
		"no_dialogue": return _state.dialogue.is_empty()
		"dialogue_input": return _visible("DialogueInput") != null
		"combat":
			return in_combat
		"combat_over":
			return not in_combat
		"my_turn":
			return in_combat and Protocol.as_bool(_state.combat.get("is_my_turn"))
		"login": return _connected_for >= 1.0 and _screen("Login").is_visible_in_tree()
	_fail("모르는 조건 %s" % name)
	return false


func _on_event(entry: Dictionary) -> void:
	var message := Protocol.as_dict(entry.get("message"))
	var key := Protocol.as_string(message.get("key"))
	_events.append(key)
	_quiet = 0.0
	_changed = true
	print("CAP %.1f event %s | %s" % [_clock, key, _translator.t(key, Protocol.as_dict(message.get("params")))])


func _send(verb: String, target: String = "", params: Dictionary = {}) -> void:
	if _phase == 3:
		return
	var sender := _sender()
	if not sender.request_rejected.is_connected(_on_rejected):
		sender.request_rejected.connect(_on_rejected)
	_last_seq = sender.send_action(verb, target, params)


func _on_rejected(seq: int, payload: Dictionary) -> void:
	_changed = true
	print("CAP %.1f rejected seq %d %s" % [_clock, seq, JSON.stringify(payload)])


func _sender() -> ActionSender:
	return get_tree().root.find_child("ActionSender", true, false) as ActionSender


func _current_room() -> String:
	return "%s,%s" % [_state.room.get("x"), _state.room.get("y")]


func _names(value: Variant) -> Array[String]:
	var names := Protocol.as_dict(value)
	return [str(names.get("ko", "")), str(names.get("en", ""))]


func _entity_id(name: String, required: bool = true) -> String:
	var found := str(_input.call("entity_id", _state.entities, name, _names))
	if not found.is_empty():
		return found
	if required:
		_fail("방에 %s 이 없다" % name)
	return ""


func _item_id(name: String, equipped: bool, required: bool = true) -> String:
	for value: Variant in Protocol.as_array(_state.inventory.get("items")):
		var item := Protocol.as_dict(value)
		if name in _names(item.get("name")) and Protocol.as_bool(item.get("is_equipped")) == equipped:
			return str(item.get("id"))
	if required:
		_fail("소지품에 %s(장착 %s) 이 없다" % [name, equipped])
	return ""


func _buy_choice(item: String) -> int:
	for value: Variant in Protocol.as_array(_state.dialogue.get("choices")):
		var choice := Protocol.as_dict(value)
		var params := Protocol.as_dict(Protocol.as_dict(choice.get("text")).get("params"))
		if item in _names(params.get("item")):
			return Protocol.as_int(choice.get("index"))
	_fail("대화 선택지에 %s 이 없다" % item)
	return -1


func _screen(name: String) -> Control:
	return get_tree().root.find_child(name, true, false) as Control


## 보이는 노드만 찾는다. 로그인·가입 화면처럼 같은 이름의 노드가 숨은 화면에도 있다
func _visible(name: String, under: Node = null) -> Control:
	var root: Node = under if under != null else get_tree().root
	return _find(root, func(n: Node) -> bool:
		return (n.name == name or (n is Button and (n as Button).text == name)) and n is Control and (n as Control).is_visible_in_tree()) as Control


func _find(node: Node, check: Callable) -> Node:
	if check.call(node):
		return node
	for child: Node in node.get_children():
		var hit := _find(child, check)
		if hit != null:
			return hit
	return null


func _press(name: String) -> void:
	var button := _visible(name) as Button
	if button == null: _fail("버튼 %s 이 보이지 않는다" % name)
	else: button.pressed.emit()


## 아이소 화면의 엔티티를 마우스로 누른다(`RoomView._gui_input` 그대로). `double`·`right` 를 받는다
func _click(id: String) -> void:
	var view := _find(get_tree().root, func(n: Node) -> bool: return n is RoomView) as RoomView
	var foot: Variant = view.actor_position(id)
	if not (foot is Vector2): _fail("아이소에 %s 이 그려지지 않았다" % id)
	else: _input.call("click", view, foot - Vector2(0, Protocol.as_float(_step.get("lift"))), Protocol.as_bool(_step.get("double")), Protocol.as_bool(_step.get("right")))


func _shot(name: String) -> void:
	var image := get_viewport().get_texture().get_image()
	var path := "%s/%s.png" % [_out, name]
	var status := image.save_png(path)
	print("CAP %.1f saved %s %s" % [_clock, path, "ok" if status == OK else "error %d" % status])


func _fail(reason: String) -> void:
	if _phase == 3:
		return
	_phase = 3
	print("CAP fail step %d %s: %s" % [_index, _kind, reason])
	if not _out.is_empty():
		_shot("_fail-%d" % _index)
	get_tree().quit(2)
