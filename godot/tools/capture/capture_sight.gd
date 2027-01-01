extends RefCounted

## 의뢰 진행 단계(`capture_quest.gd`)의 어둠 도우미: 횃불 켜기, 보이는 것만 고르기, 어두운 방을 걸어 찾아보기.
##
## 어두워서 보이지 않는 엔티티는 화면에서 눌리지 않는다. 사람처럼 횃불을 켜고 걸어가 본 뒤에 고른다.
## 몹이 걸어오거나 물러선 때와 낮밤이 바뀐 때를 실행 기록에 남긴다.

## 찾아볼 자리(방 안 칸). 횃불 둘레 두 칸이 방을 거의 덮는다
const SPOTS: Array[Vector2i] = [Vector2i(2, 2), Vector2i(5, 2), Vector2i(5, 5), Vector2i(2, 5)]
const LIGHT_WAIT := 6.0
const WALK_WAIT := 8.0

var _quest: Node = null
var _state: GameStateStore = null
var _view: RoomView = null
var _chasing: Dictionary = {}
var _night := ""
var _warned := false


func _init(quest: Node, state: GameStateStore) -> void:
	_quest = quest
	_state = state
	_state.entities_changed.connect(_note_chase)
	_state.time_of_day_changed.connect(_note_time)
	_state.room_changed.connect(_note_time)


func _note(text: String) -> void:
	_quest.call("_note", text)


func _note_chase() -> void:
	var now: Dictionary = {}
	for id: Variant in _state.entities:
		if ChaseMark.in_room(_state, str(id)) != ChaseMark.ME:
			continue
		now[id] = true
		if not _chasing.has(id):
			_note("몹이 걸어온다 %s" % Protocol.as_dict(Protocol.as_dict(_state.entities[id]).get("name")).get("ko"))
	_chasing = now


func _note_time() -> void:
	if _state.time_of_day != _night and _state.room.has("id"):
		_night = _state.time_of_day
		_note("지금은 %s" % ("밤" if _night == "night" else "낮"))


func _room_view() -> RoomView:
	if not (is_instance_valid(_view) and _view.is_visible_in_tree()):
		for node: Node in _quest.get_tree().root.find_children("*", "Control", true, false):
			if node is RoomView and (node as RoomView).is_visible_in_tree():
				_view = node
				return _view
		return null
	return _view


## 화면에 보이는 엔티티인가. 방 화면이 없으면 참
func sees(id: String) -> bool:
	var view := _room_view()
	return view == null or not view.sight.is_unseen(id)


## 어두운 방이고 켠 횃불이 없으면 켠다. 새 횃불은 소지품 창에서, 쓰던 것은 방 화면의 단추로 켠다
func light_up() -> void:
	if _quest.call("_in_combat") == true or not RoomSight.is_dark_room(_state) or not TorchRules.lit_id(_state).is_empty():
		return
	var id := TorchRules.spare_id(_state)
	if id.is_empty():
		if not _warned:
			_note("어두운데 횃불이 없다")
		_warned = true
		return
	var item: Dictionary = {}
	for value: Variant in Protocol.as_array(_state.inventory.get("items")):
		if Protocol.as_dict(value).get("id") == id:
			item = Protocol.as_dict(value)
	var fresh := not TorchRules.is_used(item)
	_note("어두워서 횃불을 켠다(%s)" % ("소지품 창" if fresh else "방 화면의 단추"))
	if fresh:
		await _quest.call("_pause", 1.5)
		await _quest.call("_tap", {"text": "인벤토리"})
		await _quest.call("_pause", 1.0)
		await _quest.call("_tap", {"meta": "item:" + id})
		await _quest.call("_pause", 1.5)
		await _quest.call("_tap", {"text": "켜기"})
	else:
		await _quest.call("_tap", {"node": "TorchButton"}, false)
	var lit: bool = await _quest.call("_until", func() -> bool: return not TorchRules.lit_id(_state).is_empty(), LIGHT_WAIT)
	_note("횃불이 켜졌다" if lit else "횃불이 %d초 안에 켜지지 않는다" % int(LIGHT_WAIT))
	await _quest.call("_pause", 0.8)
	if fresh:
		await _quest.call("_tap", {"text": "닫기"})
	await _quest.call("_pause", 1.0)


## 어두운 방에서 `found` 가 참이 될 때까지 바닥을 눌러 걸어 다닌다. 찾으면 참. `there` 가 거짓이면(방을 떠났다) 그만둔다
func search(found: Callable, there: Callable) -> bool:
	if found.call() == true:
		return true
	if not RoomSight.is_dark_room(_state) or not (_state.self_cell is Vector2i):
		return false
	_note("어두워서 걸어 다니며 찾는다")
	var layout := RoomLayout.parse(_state.room.get("layout"))
	var room := Protocol.as_string(_state.room.get("id"))
	var left := SPOTS.duplicate()
	while not left.is_empty() and there.call() == true and Protocol.as_string(_state.room.get("id")) == room:
		var me: Vector2i = _state.self_cell
		left.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return _gap(a, me) < _gap(b, me))
		var spot: Vector2i = left.pop_front()
		if _gap(spot, me) <= 1:
			continue
		var cell := _open_cell(layout, spot)
		if cell.x < 0:
			continue
		_quest.set("_stopped", false)
		if await _quest.call("_tap", {"cell": [cell.x, cell.y]}, false) != true:
			continue
		await _quest.call("_until", func() -> bool: return _state.self_cell == cell or _quest.get("_stopped") == true \
			or _quest.call("_in_combat") == true or found.call() == true, WALK_WAIT)
		if _quest.call("_in_combat") == true:
			return false
		await _quest.call("_pause", 0.4)
		if found.call() == true:
			return true
	return false


static func _gap(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


## 그 자리나 바로 곁의 설 수 있는 칸. 출구·통로와 보이는 엔티티가 선 칸은 뺀다. 없으면 (-1, -1)
func _open_cell(layout: RoomLayout, spot: Vector2i) -> Vector2i:
	var taken: Dictionary = {}
	for id: Variant in _state.entities:
		var at: Variant = IsoGrid.parse_cell(Protocol.as_dict(_state.entities[id]).get("cell"))
		if at is Vector2i and sees(str(id)):
			taken[at] = true
	for step: Vector2i in [Vector2i.ZERO, Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 1), Vector2i(-1, -1)]:
		var cell := spot + step
		if layout != null and layout.is_room_cell(cell) and not layout.is_blocked(cell) and not taken.has(cell) \
				and layout.exit_at(cell).is_empty() and not layout.is_passage(cell):
			return cell
	return Vector2i(-1, -1)
