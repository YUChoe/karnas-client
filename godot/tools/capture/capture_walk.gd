extends RefCounted

## 캡처 드라이버(`capture_driver.gd`)의 던전 걷기(`descend`)와 전투 대상 고르기 도우미(item 173 C4).
## 드라이버가 자기 경로 옆에서 읽는다(class_name 을 두지 않는 까닭은 capture_input.gd 와 같다).
##
## `descend` 는 우두머리 방까지 걷고 우두머리와 덤비는 적을 모두 쓰러뜨려 클리어 알림을 받을 때까지다.
## 던전 인스턴스 경로는 재물 시드로 정해져 미리 알 수 없다. 방마다 온 길이 아닌 출구로 나가면
## 경로 상자의 다음 방이다(경로 방의 출구는 앞뒤 둘뿐이다). 던전 인스턴스 방은 좌표가 제단 방으로
## 가려 오므로 방이 바뀐 것은 `room.id` 로 본다. 길을 막는 전투는 내 차례마다 살아 있는 적을 친다.
##
## `advance`(C5)는 같은 걷기로 n 방만 더 가서 멈춘다(방마다 찍을 때). 고른 출구는 단계 사이에 이어진다.
## `step_on`(C5)은 이 방의 그 사물 칸으로 걸어 들어갔다가(올무가 발동한다) 처음 칸으로 돌아온다.

const OPPOSITE := {"north": "south", "south": "north", "east": "west", "west": "east", "up": "down", "down": "up"}
## 이동이 거절되거나 응답이 없을 때 같은 방향으로 다시 보내기까지(초)
const RETRY := 2.0
const TURN_GAP := 0.8

var _state: GameStateStore = null
## 드라이버의 `_send(verb, target, params)`
var _send := Callable()
var _room := ""
var _dir := ""
var _wait := 0.0
var _turn := 0.0
var _rooms_left := 0
## advance 가 끝나기 전에 전투 없이 잠잠해야 하는 초. 방에 든 뒤 선공 틱이 늦게 올 수 있다
var _calm := 1.5
## advance 가 전투가 열리는 순간 멈추는가(방에 들어서자마자 열린 전투를 찍을 때)
var _until_combat := false
## step_on: 0 사물 칸으로 가는 중, 1 처음 칸으로 돌아가는 중
var _stage := 0
var _goal: Variant = null
var _home: Variant = null


func _init(state: GameStateStore, send: Callable) -> void:
	_state = state
	_send = send


## keep: 앞 단계(`advance`)에서 고른 방·출구를 이어 쓴다
func reset(keep: bool = false) -> void:
	if not keep:
		_room = ""
		_dir = ""
	_wait = 0.0
	_turn = 0.0


func in_combat() -> bool:
	return not _state.combat.is_empty() and not Protocol.as_bool(_state.combat.get("is_over"))


## 살아 있는 적 가운데 `preferred` 가 있으면 그것, 없으면 첫 적. 적이 없으면 `preferred`.
func living_target(preferred: String) -> String:
	var first := ""
	for value: Variant in Protocol.as_array(_state.combat.get("enemies")):
		var enemy := Protocol.as_dict(value)
		var id := Protocol.as_string(enemy.get("id"))
		if Protocol.as_int(enemy.get("hp"), 1) <= 0 or id.is_empty():
			continue
		if id == preferred:
			return id
		if first.is_empty():
			first = id
	return first if not first.is_empty() else preferred


## 우두머리(`boss_id`, 방에 없으면 빈 문자열)가 있는 방까지 걷고 쓰러뜨린다. 클리어 알림을 받았고
## 전투 없이 `quiet` 초가 잠잠하면 참이다. `pending` 은 드라이버가 보낸 마지막 요청이 답을 기다리는가다.
func poll(boss_id: String, cleared: bool, delta: float, pending: bool, quiet: float) -> bool:
	if _fight(delta, pending):
		return false
	if cleared:
		return quiet >= 2.0
	if not boss_id.is_empty():
		_wait += delta
		if _wait >= RETRY and not pending:
			_wait = 0.0
			_send.call("attack", boss_id, {})
		return false
	if not _entered():
		_wait += delta
		if _wait < RETRY or pending:
			return false
	_wait = 0.0
	if not _dir.is_empty():
		_send.call("move", "", {"direction": _dir})
	return false


func start_advance(rooms: int, calm: float, until_combat: bool = false) -> void:
	_rooms_left = rooms
	_calm = calm
	_until_combat = until_combat
	_wait = 0.0


## n 방을 더 들어가 전투 없이 `_calm` 초 잠잠하면 참. `until_combat` 이면 전투가 열리는 순간 참(싸우지 않는다)
func poll_advance(delta: float, pending: bool, quiet: float) -> bool:
	if _until_combat and in_combat():
		return true
	if _fight(delta, pending):
		return false
	var first := _room.is_empty()
	if _entered() and not first:
		_rooms_left -= 1
	if _rooms_left <= 0:
		return quiet >= _calm
	_wait += delta
	if _wait >= RETRY and not pending and not _dir.is_empty():
		_wait = 0.0
		_send.call("move", "", {"direction": _dir})
	return false


func start_step_on(id: String) -> void:
	_stage = 0
	_goal = IsoGrid.parse_cell(Protocol.as_dict(_state.entities.get(id)).get("cell"))
	_home = _state.self_cell
	_wait = RETRY


## 사물 칸에 섰다가 처음 칸으로 돌아와 1초 잠잠하면 참
func poll_step_on(delta: float, pending: bool, quiet: float) -> bool:
	if _fight(delta, pending) or _goal == null:
		return false
	if _stage == 0 and _state.self_cell == _goal:
		_stage = 1
		_wait = RETRY
	var target: Variant = _goal if _stage == 0 else _home
	if _stage == 1 and _state.self_cell == _home:
		return quiet >= 1.0
	_wait += delta
	if _wait >= RETRY and not pending and target is Vector2i:
		_wait = 0.0
		var cell: Vector2i = target
		_send.call(RoomWalker.VERB_MOVE_TO, "", {"cell": [cell.x, cell.y]})
	return false


## 전투 중이면 내 차례마다 살아 있는 적을 치고 참
func _fight(delta: float, pending: bool) -> bool:
	if not in_combat():
		return false
	var ready := Protocol.as_bool(_state.combat.get("is_my_turn")) and not pending
	_turn = _turn + delta if ready else 0.0
	if _turn >= TURN_GAP:
		_turn = 0.0
		_send.call("attack", living_target(""), {})
	_wait = 0.0
	return true


## 방이 바뀌었으면 온 길이 아닌 출구를 고르고 참
func _entered() -> bool:
	var room := Protocol.as_string(_state.room.get("id"))
	if room == _room:
		return false
	var back := Protocol.as_string(OPPOSITE.get(_dir, ""))
	_dir = ""
	for exit: Variant in Protocol.as_array(_state.room.get("exits")):
		if _dir.is_empty() and str(exit) != back:
			_dir = str(exit)
	_room = room
	return true
