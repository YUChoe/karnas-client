class_name ApproachEntry
extends RefCounted

## 서버 접근(`approach`)의 표시와 취소(combat-range design 7.3). boot 가 만든다.
##
## 칸 반경을 켠 서버는 곁에 없는 대상의 동작을 받으면 곁 칸까지 걷게 한 뒤 원래 동작을 한다.
## 이것은 그동안 대상과 목표 칸을 보이고, 끝난 까닭의 알림을 남기고, Esc 로 멈춘다.
## 아이소 화면의 대상 고리와 자기 캐릭터 누르기 취소는 `RoomView` 가 상태를 읽어 한다.
## 규칙을 끈 서버는 `approach` 를 보내지 않으므로 아무것도 하지 않는다.

var _state: GameStateStore = null
var _sender: ActionSender = null
var _view: RoomView = null
var _zones: Array[EntityZone] = []
## 마지막으로 걸어 둔 목표 칸. 접근이 끝나면 아직 그 칸이 목표일 때만 지운다
var _goal: Variant = null


## report: 알림을 떠 있는 화면의 로그에 남기는 함수(key, params). 거절 알림과 같은 곳이다
static func build(
	main: MainScreen, state: GameStateStore, sender: ActionSender, report: Callable
) -> ApproachEntry:
	var entry := ApproachEntry.new()
	entry._state = state
	entry._sender = sender
	entry._view = main.get_node("%RoomView") as RoomView
	for path: String in ["%CreatureZone", "%ObjectsZone"]:
		entry._zones.append(main.get_node(path) as EntityZone)
	state.approach.changed.connect(entry._on_changed)
	state.approach.ended.connect(func(_seq: int, _reason: String, message: Dictionary) -> void:
		var key := Protocol.as_string(message.get("key"))
		if not key.is_empty():
			report.call(key, Protocol.as_dict(message.get("params"))))
	return entry


## Esc. 접근 중이면 자기 칸으로 `move_to` 를 보내 멈추고 참이다. 창·메뉴가 먼저 닫힌 뒤에 불린다.
func handle_escape() -> bool:
	var cell: Variant = _state.self_cell
	if not _state.approach.is_active() or not (cell is Vector2i):
		return false
	var at: Vector2i = cell
	_sender.send_action(RoomWalker.VERB_MOVE_TO, "", {"cell": [at.x, at.y]})
	return true


func _on_changed() -> void:
	var approach := _state.approach
	for zone: EntityZone in _zones:
		zone.set_approaching(approach.target)
	var walker := _view.walker()
	if approach.is_active():
		# 걷는 목표 표시는 빈 칸 `move_to` 와 같다. 닿으면 `RoomWalker.arrive` 가 지운다
		_goal = approach.goal
		if _goal is Vector2i:
			walker.destination = _goal
	elif _goal != null and walker.destination == _goal:
		walker.clear()
		_goal = null
	_view.queue_redraw()
