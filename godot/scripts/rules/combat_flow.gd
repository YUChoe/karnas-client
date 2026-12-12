class_name CombatFlow
extends RefCounted

## 전투 명령 상태 기계(spec.client.combat-ui.design 4.1, owner item 133 D2).
##
## 행동을 먼저 고르고, 아이템이면 하위 메뉴에서 고른 뒤, 대상을 고르면 보낸다. 대상
## 고르기가 확정을 겸한다. 보낸 뒤에는 응답(새 `combat_state`, 거절, 시간 초과)이 올
## 때까지 잠근다. 노드가 없어 단위 시험으로 검증한다.
##
## 입력 함수는 결과를 Dictionary 로 돌려준다. `{"send": [verb, target]}` 은 보낼 행동,
## `{"notice": key}` 는 안내, 빈 dict 는 할 일 없음이다.
##
## 고른 적은 그 전투 안에서만 쓴다. 전투가 끝나거나(사망·부활 포함) 다른 전투가 열리면
## 비운다. 예전에는 비우지 않아 다음 전투에서 옛 대상으로 `attack` 을 보냈고, `NOT_FOUND`
## 거절마다 방 재동기화가 붙어 attack·look 이 번갈아 나갔다(운영 12-03). 서버가 찾지
## 못한다고 답한 적(`forget`)은 그 전투에서 다시 고를 수 없다.

enum Stage { WAIT, COMMAND, ITEMS, TARGET, LOCKED }

const NO_TARGET := "ui.combat.no_target"
const NO_ITEM := "ui.combat.no_item"

var stage := Stage.WAIT
## 고른 행동. TARGET·ITEMS 에서 의미가 있다
var verb := ""
var command_index := 0
var item_index := 0
var target_index := 0

var _combat_id := ""
var _my_turn := false
var _me := ""
## 칠 수 있는 적 id(목록 순서)
var _enemies: Array[String] = []
## 전투에서 쓸 수 있는 아이템 id
var _items: Array[String] = []
## TARGET 에서 고를 수 있는 대상 id
var _targets: Array[String] = []
var _item_id := ""
## 직전에 공격한 적. 다음 공격의 기본 대상이다
var _last_target := ""
## 이 전투에서 서버가 `NOT_FOUND` 로 거절한 적
var _rejected: Array[String] = []
## 살아 있는 적(거절 여부 무관)
var _alive: Array[String] = []


## 새 `combat_state`. 잠금은 여기서 풀린다(서버가 행동 뒤 상태를 다시 보낸다).
func apply_state(snapshot: Dictionary, my_id: String) -> void:
	_me = my_id
	var combat_id := Protocol.as_string(snapshot.get("combat_id"))
	var over := snapshot.is_empty() or Protocol.as_bool(snapshot.get("is_over"))
	if over or combat_id != _combat_id:
		_last_target = ""
		_rejected.clear()
		_combat_id = "" if over else combat_id

	_alive.clear()
	for value: Variant in Protocol.as_array(snapshot.get("enemies")):
		var enemy: Dictionary = Protocol.as_dict(value)
		if Protocol.as_bool(enemy.get("is_alive"), true):
			_alive.append(Protocol.as_string(enemy.get("id")))
	_refresh_enemies()

	_my_turn = not over and Protocol.as_bool(snapshot.get("is_my_turn"))
	if not _my_turn:
		_enter(Stage.WAIT)
	elif stage == Stage.WAIT or stage == Stage.LOCKED:
		_enter(Stage.COMMAND)
	elif stage == Stage.TARGET:
		_retarget()


## 전투에서 쓸 수 있는 아이템이 바뀌었다. 잠금은 풀지 않는다.
func set_items(item_ids: Array[String]) -> void:
	var current: String = _items[item_index] if item_index < _items.size() else ""
	_items = item_ids.duplicate()
	item_index = maxi(0, _items.find(current))
	if stage == Stage.ITEMS and _items.is_empty():
		_enter(Stage.COMMAND)


## 거절·시간 초과. 내 차례가 남아 있으면 명령 고르기로 돌아간다.
func release() -> void:
	if stage == Stage.LOCKED:
		_enter(Stage.COMMAND if _my_turn else Stage.WAIT)


## 서버가 대상을 찾지 못했다(`NOT_FOUND`). 이 전투에서 다시 고르지 않는다.
func forget(target_id: String) -> void:
	if target_id.is_empty():
		return
	if not _rejected.has(target_id):
		_rejected.append(target_id)
	_refresh_enemies()
	if stage == Stage.TARGET:
		_retarget()


## 행동 고르기(명령 목록 클릭, 숫자 단축키). TARGET 에서 같은 행동을 한 번 더 고르면 확정이다.
func choose(chosen: String) -> Dictionary:
	if not _accepts_input():
		return {}
	if stage == Stage.TARGET and chosen == verb:
		return confirm()
	var index := CombatKeys.ORDER.find(chosen)
	if index < 0:
		return {}
	command_index = index
	match chosen:
		CombatKeys.ATTACK:
			if _enemies.is_empty():
				_enter(Stage.COMMAND)
				return {"notice": NO_TARGET}
			verb = chosen
			_targets = _enemies.duplicate()
			target_index = maxi(0, _targets.find(_last_target))
			stage = Stage.TARGET
		CombatKeys.USE_ITEM:
			if _items.is_empty():
				_enter(Stage.COMMAND)
				return {"notice": NO_ITEM}
			verb = chosen
			stage = Stage.ITEMS
		_:
			return _send(chosen, "")
	return {}


## Enter·Space.
func confirm() -> Dictionary:
	match stage:
		Stage.COMMAND:
			return choose(CombatKeys.ORDER[command_index])
		Stage.ITEMS:
			if _items.is_empty():
				return {}
			_item_id = _items[item_index]
			# 지금 서버는 아이템을 쓰는 사람 자신에게만 쓴다
			_targets = [_me]
			target_index = 0
			stage = Stage.TARGET
		Stage.TARGET:
			var target := current_target()
			if target.is_empty():
				return {}
			if verb == CombatKeys.USE_ITEM:
				return _send(verb, _item_id)
			_last_target = target
			return _send(verb, target)
	return {}


## Esc·오른쪽 클릭. 한 단계 뒤로 갔으면 참이다.
func back() -> bool:
	match stage:
		Stage.TARGET:
			stage = Stage.ITEMS if verb == CombatKeys.USE_ITEM else Stage.COMMAND
			return true
		Stage.ITEMS:
			_enter(Stage.COMMAND)
			return true
	return false


## ↑↓←→. 지금 단계의 목록에서 커서를 옮긴다.
func move(step: int) -> void:
	match stage:
		Stage.COMMAND:
			command_index = posmod(command_index + step, CombatKeys.ORDER.size())
		Stage.ITEMS:
			if not _items.is_empty():
				item_index = posmod(item_index + step, _items.size())
		Stage.TARGET:
			if not _targets.is_empty():
				target_index = posmod(target_index + step, _targets.size())


## 명령 목록 항목 클릭.
func pick_command(index: int) -> Dictionary:
	if index < 0 or index >= CombatKeys.ORDER.size():
		return {}
	return choose(CombatKeys.ORDER[index])


## 아이템 목록 항목 클릭.
func pick_item(index: int) -> Dictionary:
	if stage != Stage.ITEMS or index < 0 or index >= _items.size():
		return {}
	item_index = index
	return confirm()


## 무대·목록의 참가자 클릭. TARGET 에서 고를 수 있는 대상일 때만 확정한다(D2).
func pick_target(target_id: String) -> Dictionary:
	if not hover_target(target_id):
		return {}
	return confirm()


## 참가자 위에 마우스를 올렸다. TARGET 에서 고를 수 있는 대상이면 커서를 옮기고 참이다.
func hover_target(target_id: String) -> bool:
	if stage != Stage.TARGET or not _targets.has(target_id):
		return false
	target_index = _targets.find(target_id)
	return true


## 커서가 가리키는 대상. TARGET 이 아니면 빈 문자열이다.
func current_target() -> String:
	if stage != Stage.TARGET or target_index >= _targets.size():
		return ""
	return _targets[target_index]


## 지금 고를 수 있는 대상.
func targets() -> Array[String]:
	var out: Array[String] = []
	if stage == Stage.TARGET:
		out.assign(_targets)
	return out


## 아이템 하위 메뉴에서 커서가 가리키는 아이템.
func current_item() -> String:
	return _items[item_index] if item_index < _items.size() else ""


func has_items() -> bool:
	return not _items.is_empty()


## 직전에 공격한 적. 전투가 바뀌거나 끝나면 비어 있다.
func last_target() -> String:
	return _last_target


func _accepts_input() -> bool:
	return stage != Stage.WAIT and stage != Stage.LOCKED


func _send(chosen: String, target: String) -> Dictionary:
	verb = chosen
	stage = Stage.LOCKED
	return {"send": [chosen, target]}


func _enter(next: Stage) -> void:
	stage = next
	if next == Stage.COMMAND or next == Stage.WAIT:
		verb = ""
		_targets.clear()


func _refresh_enemies() -> void:
	_enemies.clear()
	for id: String in _alive:
		if not _rejected.has(id):
			_enemies.append(id)
	if not _enemies.has(_last_target):
		_last_target = ""


## 대상 목록을 다시 만든다. 공격할 적이 모두 없어지면 명령 고르기로 돌아간다.
func _retarget() -> void:
	if verb != CombatKeys.ATTACK:
		return
	var current := current_target()
	_targets = _enemies.duplicate()
	if _targets.is_empty():
		_enter(Stage.COMMAND)
		return
	target_index = maxi(0, _targets.find(current))
