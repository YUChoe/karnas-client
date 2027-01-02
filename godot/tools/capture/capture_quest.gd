extends Node

## 의뢰를 처음부터 끝까지 화면 조작만으로 진행하는 녹화 단계(`{"qa": "<일>"}`)의 도우미. `capture_movie.gd` 가 자식으로 붙인다.
##
## 메시지를 바로 보내지 않는다. 모든 일은 그린 마우스의 누름과 키 입력이고, 조건(기력, HP, 모은 수)을 보고 되풀이한다.
## 일마다 코루틴 하나가 돌고 `poll` 이 끝났는지 알린다. 실행 기록에 `CAP qa <영상 초> (<방>) <한 일>` 줄을 남긴다.
## 방 사이 길은 장면의 `graph`({"x,y": {"north": [x, y]}})에서 찾는다. 단계 표는 `tools/capture/README.md` 에 있다.

const CHOICE := preload("capture_choice.gd")
const ROOM_PAUSE := 1.0
const CHOICE_PAUSE := 1.0
## 대사를 읽는 시간: 글자 수 / 10 초, 최소·최대
const READ_RATE := 10.0
const READ_MIN := 1.5
const READ_MAX := 6.0
const STEP_WAIT := 25.0

var _movie: Node = null
var _state: GameStateStore = null
var _graph: Dictionary = {}
## 방 길찾기(capture_route.gd)
var _route: GDScript = null
## 횃불과 어둠(capture_sight.gd)
var _sight: RefCounted = null
var _current: Dictionary = {}
var _done := false
var _rejected := ""
var _stopped := false
var _deaths := 0
var _events: Array[String] = []
var _gained := 0
var _gain_item := ""


func _init(movie: Node, state: GameStateStore, graph: Dictionary) -> void:
	_movie = movie
	_state = state
	_graph = graph
	var own: Resource = get_script()
	_route = load(own.resource_path.get_base_dir().path_join("capture_route.gd")) as GDScript
	_sight = (load(own.resource_path.get_base_dir().path_join("capture_sight.gd")) as GDScript).new(self, state)
	_state.self_walk_stopped.connect(func() -> void: _stopped = true)
	_state.event_received.connect(_on_event)


func _ready() -> void:
	var sender := get_tree().root.find_child("ActionSender", true, false) as ActionSender
	sender.request_rejected.connect(func(_seq: int, payload: Dictionary) -> void:
		_rejected = Protocol.as_string(payload.get("reason_code"), "UNKNOWN")
		_note("거절 %s" % JSON.stringify(payload)))
	sender.request_timed_out.connect(func(_seq: int, label: String) -> void:
		if label != "move": _note("무응답 %s" % label))  # 성공한 이동은 seq 응답이 없다


func poll(step: Dictionary) -> bool:
	if not is_same(step, _current):
		_current = step
		_done = false
		_run(step)
	return _done


func _run(step: Dictionary) -> void:
	match Protocol.as_string(step.get("qa")):
		"note": _note(Protocol.as_string(step.get("text")))
		"keys": await _keys(Protocol.as_string(step.get("text")), Protocol.as_float(step.get("cps"), 6.0))
		"goto": await _goto(_xy(step.get("to")), Protocol.as_array(step.get("avoid")))
		"talk": await _talk(Protocol.as_string(step.get("name")))
		"pick": await _pick(Protocol.as_string(step.get("choice")), Protocol.as_bool(step.get("optional")))
		"answer": await _answer(Protocol.as_string(step.get("text")))
		"bye":
			if _state.dialogue.is_empty(): _note("작별 대사로 대화가 끝났다")
			else: await _tap({"node": "DialogueEnd"})
			await _until(func() -> bool: return _state.dialogue.is_empty(), 10.0)
		"equip": await _equip(Protocol.as_string(step.get("template")))
		"hunt": await _hunt(step)
		"rest": await _rest(Protocol.as_float(step.get("hp"), 0.9), 0.0)
		_: _fail("모르는 qa 일 %s" % step)
	_done = true


func _note(text: String) -> void:
	print("CAP qa %.2f (%s) %s" % [Engine.get_process_frames() / Protocol.as_float(_movie.get("_fps"), 30.0), _key(_here()), text])


func _fail(reason: String) -> void:
	_note("실패 " + reason)
	_movie.get_parent().call("_fail", reason)


func _pause(seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		await get_tree().process_frame
		left -= get_process_delta_time()


## 조건이 찰 때까지. 시간이 다 되면 거짓
func _until(check: Callable, seconds: float) -> bool:
	var left := seconds
	while not check.call():
		if left <= 0.0:
			return false
		await get_tree().process_frame
		left -= get_process_delta_time()
	return true


## 마우스 단계 하나(`capture_movie.gd`)를 끝까지 돌린다
func _do(kind: String, step: Dictionary) -> void:
	while _movie.call("poll", kind, step, get_process_delta_time()) != true:
		await get_tree().process_frame


## 그곳이 보일 때까지 기다렸다가 누른다. 5초 안에 없으면 거짓(`required` 면 실패. 아니면 싸움이 열릴 때도 그만둔다)
func _tap(spec: Variant, required: bool = true) -> bool:
	var seen := func() -> bool: return _movie.call("_target", spec) is Vector2
	await _until(func() -> bool: return seen.call() or (not required and _in_combat()), 5.0)
	if not seen.call():
		if required: _fail("누를 곳 %s 이 보이지 않는다" % JSON.stringify(spec))
		return false
	await _do("tap", {"tap": spec})
	await _pause(0.15)
	return true


## 스크롤 칸 밖에 있는 단추면 휠로 굴려 보이게 한다
func _reveal(control: Control) -> void:
	var node: Node = control.get_parent()
	while node != null and not (node is ScrollContainer):
		node = node.get_parent()
	if node == null:
		return
	var area := (node as Control).get_global_rect()
	for _i: int in range(40):
		var at := control.get_global_rect().get_center().y
		if at > area.position.y + 8.0 and at < area.end.y - 8.0:
			return
		await _wheel(area.get_center(), at > area.end.y - 8.0)


func _shown(node_name: String) -> Control:
	var found: Variant = _movie.call("_visible_named", node_name)
	if found is Control:
		var control: Control = found
		return control
	return null


func _wheel(at: Vector2, down: bool) -> void:
	var cursor: Control = _movie.get("_cursor")
	if cursor.position.distance_to(at) > 4.0:
		await _do("point", {"point": {"xy": [at.x, at.y]}})
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_WHEEL_DOWN if down else MOUSE_BUTTON_WHEEL_UP
		event.pressed = pressed
		event.factor = 1.0
		event.position = at
		event.global_position = at
		Input.parse_input_event(event)
	await _pause(0.15)


## 초점이 있는 입력칸에 글자를 키 입력으로 하나씩 친다
func _keys(text: String, cps: float) -> void:
	for i: int in range(text.length()):
		for pressed: bool in [true, false]:
			var event := InputEventKey.new()
			event.unicode = text.unicode_at(i)
			event.pressed = pressed
			Input.parse_input_event(event)
		await _pause(1.0 / cps)


func _on_event(entry: Dictionary) -> void:
	var message := Protocol.as_dict(entry.get("message"))
	var key := Protocol.as_string(message.get("key"))
	_events.append(key)
	if key == "death.respawned": _deaths += 1
	if key == "obj.get.success" and not _gain_item.is_empty() and JSON.stringify(message.get("params")).contains(_gain_item):
		_gained += 1
	if key.begins_with("system.quest") or key.begins_with("death.") or key.begins_with("monster.holds_back") or key.begins_with("light.") or key == "combat.victory" or key == "combat.defeat":
		_note((get_node("/root/Translator") as TranslatorService).render(message))


func _in_combat() -> bool:
	return not _state.combat.is_empty() and not Protocol.as_bool(_state.combat.get("is_over"))


func _here() -> Vector2i:
	return Vector2i(Protocol.as_int(_state.room.get("x")), Protocol.as_int(_state.room.get("y")))


static func _xy(value: Variant) -> Vector2i:
	var pair := Protocol.as_array(value)
	return Vector2i(Protocol.as_int(pair[0]), Protocol.as_int(pair[1]))


static func _key(at: Vector2i) -> String:
	return "%d,%d" % [at.x, at.y]


func _ratio(stat: String) -> float:
	return Protocol.as_float(_state.player.get(stat)) / maxf(Protocol.as_float(_state.player.get("max_" + stat)), 1.0)


func _count(template: String) -> int:
	var total := 0
	for value: Variant in Protocol.as_array(_state.inventory.get("items")):
		var item := Protocol.as_dict(value)
		if Protocol.as_string(item.get("template_id")) == template:
			total += maxi(Protocol.as_int(item.get("stack_count"), 1), 1)
	return total


## 이 방에 살아 있는 그 이름의 몬스터·NPC id. 어두워서 보이지 않는 것은 뺀다. 여럿이면 화면에서 나와 가장 가까운 것
func _entity(name: String) -> String:
	if _state.entities.has(name):
		return name
	var best := ""
	var nearest := INF
	for value: Variant in _state.entities.values():
		var entity := Protocol.as_dict(value)
		var names := Protocol.as_dict(entity.get("name"))
		if not name in [names.get("ko"), names.get("en")] or not Protocol.as_bool(entity.get("is_alive"), true) \
				or _sight.call("sees", Protocol.as_string(entity.get("id"))) != true:
			continue
		var cell: Variant = IsoGrid.parse_cell(entity.get("cell"))
		var mine: Variant = _state.self_cell
		var far := 99.0
		if cell is Vector2i and mine is Vector2i:
			var a: Vector2i = cell
			var b: Vector2i = mine
			far = Vector2(a - b).length()
		if far < nearest:
			nearest = far
			best = Protocol.as_string(entity.get("id"))
	return best


## 그 이름이 방에 있는데 어두워서 보이지 않으면 걸어 다니며 찾는다. 보이면 참
func _look_for(name: String) -> bool:
	await _sight.call("light_up")
	if not _entity(name).is_empty():
		return true
	var there := func() -> bool: return _state.entities.values().any(func(e: Dictionary) -> bool:
		return name in Protocol.as_dict(e.get("name")).values() and Protocol.as_bool(e.get("is_alive"), true))
	if there.call() != true:
		return false
	return await _sight.call("search", func() -> bool: return not _entity(name).is_empty(), there)


func _find_route(goal: Vector2i, avoid: Array) -> Array[String]:
	return _route.call("find", _graph, _key(_here()), _key(goal), avoid.map(func(at: Variant) -> String: return _key(_xy(at))))


func _goto(goal: Vector2i, avoid: Array = []) -> void:
	for _i: int in range(150):
		if _in_combat():
			await _fight("걷다가 만난 싸움")
			if _ratio("hp") < 0.4: await _rest(0.7, 0.0)
		await _sight.call("light_up")
		if _here() == goal:
			return
		var steps := _find_route(goal, avoid)
		if steps.is_empty():
			steps = _find_route(goal, [])
		if steps.is_empty():
			_fail("%s 로 가는 길이 없다" % goal)
			return
		await _step(steps[0])
	_fail("%s 로 가지 못했다" % goal)


## 방 하나. 출구 단추를 누르고 방이 바뀌거나 싸움이 나거나 걷기가 멈출 때까지 기다린다
func _step(direction: String) -> void:
	var from := Protocol.as_string(_state.room.get("id"))
	_rejected = ""
	_stopped = false
	var spec := {"node": direction.capitalize() + "Button"}
	if not await _tap(spec, false):
		_note("출구 단추 %s 이 5초 동안 눌리지 않는다" % direction)
		return
	var answered := await _until(func() -> bool:
		return Protocol.as_string(_state.room.get("id")) != from or _in_combat() or _stopped or not _rejected.is_empty(), STEP_WAIT)
	if Protocol.as_string(_state.room.get("id")) != from:
		_note("방 이동 %s" % direction)
		await _pause(ROOM_PAUSE)
	elif _in_combat():
		return
	elif not answered:
		_note("%s 쪽으로 %d초 동안 가지 못했다" % [direction, int(STEP_WAIT)])
	else:
		_note("%s 쪽 걷기가 멈췄다(기력 %s)" % [direction, _state.player.get("stamina")])
		if Protocol.as_float(_state.player.get("stamina")) < 1.0:
			await _rest(0.0, 0.8)
		else:
			await _pause(2.0)


## [쉬기] 를 눌러 HP·기력이 그 비율이 될 때까지 쉰다. 싸움이 나면 싸우고 다시 쉰다
func _rest(hp: float, stamina: float) -> void:
	var enough := func() -> bool: return _ratio("hp") >= hp and _ratio("stamina") >= stamina
	while not enough.call():
		_note("쉬기 시작 HP %s/%s 기력 %s/%s" % [_state.player.get("hp"), _state.player.get("max_hp"),
			_state.player.get("stamina"), _state.player.get("max_stamina")])
		if not Protocol.as_bool(_state.player.get("resting")):
			if (_shown("RestButton") as Button).disabled:
				_fail("쉬기 단추가 꺼져 있다")
				return
			await _tap({"node": "RestButton"})
		var rested := await _until(func() -> bool: return enough.call() or _in_combat(), 400.0)
		if _in_combat():
			await _fight("쉬다가 만난 싸움")
			continue
		_note("쉬기 끝 HP %s/%s 기력 %s/%s" % [_state.player.get("hp"), _state.player.get("max_hp"),
			_state.player.get("stamina"), _state.player.get("max_stamina")])
		if Protocol.as_bool(_state.player.get("resting")): await _tap({"node": "RestButton"})
		if not rested: return


## 엔티티를 눌러 동작 상자를 연다. 가려서 눌리지 않으면 목록에서 고른다
func _select(name: String) -> bool:
	for attempt: int in range(4):
		var id := _entity(name)
		if id.is_empty() or _in_combat(): return false
		var popover := get_tree().root.find_child("ActionPopover", true, false) as ActionPopover
		var shown := func() -> bool: return popover.is_visible_in_tree() and popover.target_id() == id
		if shown.call(): return true
		if attempt < 2:
			await _tap(id if attempt == 0 else {"entity": id, "lift": 6}, false)
		else:
			_note("%s 이 화면에서 눌리지 않아 목록에서 고른다" % name)
			await _tap({"node": "ListHandle"}, false)
			await _pause(0.5)
			await _tap({"entity_row": id}, false)
		if await _until(shown, 1.0):
			return true
	return false


func _talk(name: String) -> void:
	await _look_for(name)
	if not await _select(name):
		_fail("%s 를 고르지 못했다" % name)
		return
	await _pause(0.4)
	await _tap({"text": "말 걸기"})
	if not await _until(func() -> bool: return not _state.dialogue.is_empty(), 20.0):
		_fail("%s 와 대화가 열리지 않는다" % name)
		return
	_note("대화 시작 %s" % name)
	await _read()


## 새로 온 대사를 읽을 만큼 멈춘다. 아래에 글이 더 있으면 굴려 마저 읽는다
func _read() -> void:
	await _pause(0.3)
	var count := 0
	var keys: Array[String] = []
	var translator := get_node("/root/Translator") as TranslatorService
	var speaker: Variant = Protocol.as_dict(_state.dialogue.get("speaker")).get("name")
	for line: Variant in Protocol.as_array(_state.dialogue.get("lines")):
		var said := DialogueModal.line_text({"who": DialogueTranscript.WHO_NPC, "text": line}, speaker, translator)
		count += said.length()
		print("CAP say %s" % said.replace("\n", " / "))
		keys.append(Protocol.as_string(Protocol.as_dict(line).get("key")))
	_note("대사 %d자 %s" % [count, " ".join(keys)])
	await _pause(clampf(count / READ_RATE, READ_MIN, READ_MAX))
	for _i: int in range(12):
		var more := _shown("MoreBelow")
		if more == null:
			break
		var lines := _shown("DialogueLines")
		for _turn: int in range(3):
			await _wheel(lines.get_global_rect().get_center(), true)
		await _pause(2.0)
	if not Protocol.as_array(_state.dialogue.get("choices")).is_empty():
		await _pause(CHOICE_PAUSE)


## 글 키가 정규식과 맞는 선택지를 누르고 다음 대사를 읽는다
func _pick(pattern: String, optional: bool = false) -> void:
	var regex := RegEx.create_from_string(pattern)
	var choices := Protocol.as_array(_state.dialogue.get("choices"))
	for i: int in range(choices.size()):
		var text := Protocol.as_dict(Protocol.as_dict(choices[i]).get("text"))
		if regex.search(Protocol.as_string(text.get("key"))) == null:
			continue
		var spec: Dictionary = await CHOICE.reach(self, choices, i)
		var before := _state.dialogue
		_rejected = ""
		_note("선택 %d %s" % [i + 1, (get_node("/root/Translator") as TranslatorService).render(text)])
		await _tap(spec)
		await _next_lines(before)
		return
	if not optional: _fail("선택지 %s 이 없다: %s" % [pattern, JSON.stringify(choices)])


func _next_lines(before: Dictionary) -> void:
	if not await _until(func() -> bool: return not is_same(before, _state.dialogue) or not _rejected.is_empty(), 12.0):
		_fail("다음 대사가 오지 않는다")
	elif not _state.dialogue.is_empty():
		await _read()


func _answer(text: String) -> void:
	await _tap({"node": "DialogueInput"})
	await _keys(text, 3.0)
	await _pause(0.6)
	var before := _state.dialogue
	_rejected = ""
	await _tap({"node": "DialogueSubmit"})
	await _next_lines(before)


## 그 접두어의 물건을 소지품 창에서 하나씩 골라 [장착] 한다
func _equip(prefix: String) -> void:
	await _tap({"text": "인벤토리"})
	await _pause(1.0)
	var worn := 0
	for _i: int in range(8):
		var id := ""
		for value: Variant in Protocol.as_array(_state.inventory.get("items")):
			var item := Protocol.as_dict(value)
			if Protocol.as_string(item.get("template_id")).begins_with(prefix) and not Protocol.as_bool(item.get("is_equipped")):
				id = Protocol.as_string(item.get("id"))
				break
		if id.is_empty():
			break
		await _tap({"meta": "item:" + id})
		await _pause(0.8)
		var before := _events.size()
		await _tap({"text": "장착"})
		if not await _until(func() -> bool: return _events.slice(before).has("obj.equip.success"), 6.0):
			_note("장착이 6초 안에 되지 않는다")
		worn += 1
		await _pause(0.8)
	_note("%s 장착 %d개" % [prefix, worn])
	if worn == 0: _fail("장착할 %s 이 없다" % prefix)
	await _tap({"text": "닫기"})


## first: 먼저 칠 이름, last: 다른 적이 남아 있으면 치지 않을 이름
func _fight(why: String, first: String = "", last: String = "") -> void:
	_note("싸움 시작: %s, HP %s" % [why, _state.player.get("hp")])
	await _do("fight_taps", {"fight_taps": first, "last": last})
	_note("싸움 끝, HP %s" % _state.player.get("hp"))


## 이름이나 id 로 고른 적을 [공격] 해 끝까지 싸운다. 눌리지 않았으면 그대로 돌아온다
func _attack(name: String, first: String = "", last: String = "") -> void:
	if not await _select(name):
		return
	await _pause(0.3)
	_rejected = ""
	var before := _events.size()
	if not await _tap({"text": "공격"}, false):
		return
	var popover := _shown("ActionPopover")
	if popover != null and not await _until(func() -> bool:
			return not popover.is_visible_in_tree() or _state.approach.is_active() or _in_combat(), 1.5):
		_note("동작 상자가 움직이는 적을 따라가 [공격] 이 빗나갔다")
		return
	# 한 번에 쓰러지면 싸움 상태가 보이기 전에 끝난다
	if not await _until(func() -> bool: return _in_combat() or not _rejected.is_empty() or _events.slice(before).has("combat.victory"), 12.0):
		_note("공격을 눌렀지만 12초 동안 싸움이 열리지 않는다")
	elif _in_combat():
		await _fight(name if not _state.entities.has(name) else "고른 적", first, last)


## `name` 을 잡아 `item`(템플릿)을 `count` 개 모은다. 방에 없으면 `rooms` 를 차례로 돈다
func _hunt(step: Dictionary) -> void:
	var name := Protocol.as_string(step.get("name"))
	var template := Protocol.as_string(step.get("item"))
	var need := Protocol.as_int(step.get("count"))
	var rooms := Protocol.as_array(step.get("rooms"))
	var turn := 0
	var had := _count(template)
	_gain_item = Protocol.as_string(step.get("label"))
	_gained = 0
	var seen := had
	while had + _gained < need:
		if _in_combat():
			await _fight("선공")
			continue
		if _ratio("hp") < 0.7:
			await _rest(0.9, 0.0)
			continue
		if not await _look_for(name):
			await _goto(_xy(rooms[turn % rooms.size()]))
			turn += 1
			continue
		await _attack(name)
		if had + _gained != seen:
			seen = had + _gained
			_note("%s %d/%d" % [_gain_item, seen, need])
	_gain_item = ""
