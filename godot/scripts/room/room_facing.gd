class_name RoomFacing
extends RefCounted

## 걸음 말고 보는 쪽을 정하는 것: 방에 막 들어온 나는 들어온 출구를 등지고, 선 NPC 는 말을 거는 나를 돌아본다.
##
## 돌아보기는 말을 걸러 다가갈 때(`approach`)나 대화가 열릴 때(`dialogue.speaker`) 시작하고, 대화가 끝나면 `HOLD` 초 뒤
## 원래 쪽으로 돌아간다. 다가가다 그만두면 바로 돌아간다. 걷는 동안은 걸음의 방향이 먼저다.
## 옆방 좌표는 서버가 도착 칸을 정할 때 쓰는 것과 같다. 이웃이 아니면(로그인, 통로) 어느 출구인지 몰라 기본 방향이다.

## 대화가 끝난 뒤 돌아보고 있는 시간(초)
const HOLD := 3.0
## 도착 뒤에는 대화가, 바뀐 뒤에는 새 접근이 이어서 온다. 그 밖의 까닭으로 끝나면 바로 돌아간다
const FOLLOWED: Array[String] = [ApproachState.ARRIVED, "replaced", "dialogue"]

## 참이면 돌아보기를 새로 시작하거나 거두지 않는다(포토 모드)
var frozen := false
var _state: GameStateStore = null
var _walks: WalkAnimator = null
var _room_id := ""
var _room_at: Variant = null
## 나를 돌아보는 NPC 와 그쪽의 걸음, 돌아가기까지 남은 시간(대화가 끝난 뒤에만 준다)
var _turned := ""
var _step := Vector2i.ZERO
var _left := 0.0
## 이 접근(seq) 동안 걷던 NPC 는 대화가 열릴 때까지 돌리지 않는다
var _walked_seq := 0


## changed: 보는 쪽이 바뀌었을 수 있다(화면 갱신)
func connect_to(state: GameStateStore, walks: WalkAnimator, changed: Callable) -> void:
	_state = state
	_walks = walks
	_state.dialogue_changed.connect(changed)
	_state.approach.ended.connect(func(_seq: int, reason: String, _message: Dictionary) -> void:
		if reason not in FOLLOWED and not _state.approach.is_active() and _state.dialogue.is_empty():
			release()
		changed.call())


## 방을 그리기 시작한다. 같은 방을 다시 받은 것이면 걸음만 멈추고 보던 쪽은 남긴다. 그릴 수 없으면 layout 이 null 이다
func show_room(layout: RoomLayout) -> void:
	var id := Protocol.as_string(_state.room.get("id")) if layout != null else ""
	if not id.is_empty() and id == _room_id:
		_walks.stop()
		return
	var from: Variant = _room_at
	_room_id = id
	_room_at = null
	if _state.room.has("x") and _state.room.has("y") and layout != null:
		_room_at = Vector2i(Protocol.as_int(_state.room.get("x")), Protocol.as_int(_state.room.get("y")))
	_turned = ""
	_walks.clear()
	_walks.face(Protocol.as_string(_state.player.get("id")), _screen(entered_step(from, _room_at, layout)))


## 옆방에서 출구로 들어온 걸음(들어온 출구를 등지는 쪽). 모르면 ZERO
static func entered_step(from: Variant, to: Variant, layout: RoomLayout) -> Vector2i:
	if from is Vector2i and to is Vector2i and layout != null:
		var here: Vector2i = to
		var before: Vector2i = from
		for name: String in NpcFacing.NAMES:
			if NpcFacing.NAMES[name] == before - here and layout.exits.has(name):
				return here - before
	return Vector2i.ZERO


## 상태에 맞춰 돌리거나 되돌린다. actors: 지금 그리는 항목(`RoomActors.build`)
func update(actors: Array[Dictionary]) -> void:
	if frozen:
		return
	var approach := _state.approach
	var talking := not _state.dialogue.is_empty()
	var target := ""
	if talking:
		target = Protocol.as_string(Protocol.as_dict(_state.dialogue.get("speaker")).get("id"))
	elif approach.is_active() and approach.verb == ActionRules.TALK:
		target = approach.target
	if target != _turned and (talking or approach.is_active()):
		release()
	if not _turned.is_empty() and _walks.is_walking(_turned):
		_turned = ""  # 걸음이 돌아본 것을 지웠다
	if target.is_empty():
		return

	var npc: Variant = null
	var me: Variant = null
	for actor: Dictionary in actors:
		if Protocol.as_bool(actor.get("is_me")):
			me = actor.get("cell")
		elif actor.get("id") == target and Protocol.as_bool(actor.get("sheet")) and not actor.has("pose"):
			npc = actor.get("cell")
	if not (npc is Vector2i and me is Vector2i) or npc == me:
		return
	if _walks.is_walking(target):
		_walked_seq = approach.seq
		return
	if not talking and _walked_seq == approach.seq:
		return
	var npc_cell: Vector2i = npc
	var my_cell: Vector2i = me
	_step = toward(my_cell - npc_cell, _step if _turned == target else Vector2i.ZERO)
	_turned = target
	_left = HOLD
	_walks.turn(target, _screen(_step))


## 돌아본 시간을 센다. 대화나 접근이 이어지는 동안은 줄지 않는다
func advance(delta: float, actors: Array[Dictionary]) -> void:
	update(actors)
	if is_waiting():
		_left -= delta
		if _left <= 0.0:
			release()


## 원래 쪽으로 돌아가기를 기다리는 중인가
func is_waiting() -> bool:
	return not frozen and not _turned.is_empty() and _state.dialogue.is_empty() and not _state.approach.is_active()


func release() -> void:
	_walks.turn(_turned, Vector2.ZERO)
	_turned = ""


## gap 쪽에 가장 가까운 한 칸 걸음. 꼭 대각선이면 지금 보는 쪽(now), 아니면 얼굴이 보이는 쪽을 고른다
static func toward(gap: Vector2i, now: Vector2i) -> Vector2i:
	var along_x := Vector2i(signi(gap.x), 0)
	var along_y := Vector2i(0, signi(gap.y))
	if absi(gap.x) != absi(gap.y):
		return along_x if absi(gap.x) > absi(gap.y) else along_y
	if now == along_x or now == along_y:
		return now
	return along_x if along_x in NpcFacing.FACES and along_y not in NpcFacing.FACES else along_y


static func _screen(step: Vector2i) -> Vector2:
	return IsoGrid.cell_to_local(step) - IsoGrid.cell_to_local(Vector2i.ZERO)
