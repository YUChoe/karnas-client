class_name CombatFeedback
extends RefCounted

## 전투 피드백과 끝 판정(spec.client.combat-ui.design 6장, 8장, owner item 133 D4).
##
## 서버 전투 이벤트에는 행위자·대상 id 가 없다(D6 묶음 전). 그래서 데미지 숫자는 직전과 새
## `combat_state` 의 HP 차이(id 기준)로 정하고, 치명타 여부만 이벤트(`combat.critical_hit`)의
## 피해량과 맞춰 본다. "빗나감" 은 대상을 알 수 있을 때만 띄운다. 로그 줄은 서버 문구 그대로라
## 빗나감 줄의 공격자 표시는 바뀌지 않는다. 노드가 없어 단위 시험으로 검증한다.

const VICTORY := "victory"
const DEFEAT := "defeat"
const FLED := "fled"
const ENDED := "ended"

## 이 전투에서 받은 이벤트 키(끝 판정용)
var _events: Array[String] = []
## 아직 숫자로 띄우지 않은 명중 [{"damage", "critical"}]
var _hits: Array[Dictionary] = []
var _combat_id := ""


## 직전과 새 상태의 참가자 HP 차이. 같은 전투일 때만 [{"id", "amount", "dead"}] 이고 amount 가
## 음수면 피해, 양수면 회복이다. `dead` 는 새 HP 가 0 이하인가. 차이가 없는 참가자는 빠진다.
static func hp_changes(before: Dictionary, after: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if before.is_empty() or after.is_empty():
		return out
	if Protocol.as_string(before.get("combat_id")) != Protocol.as_string(after.get("combat_id")):
		return out
	var old_hp := _hp_by_id(before)
	for side: String in ["enemies", "allies"]:
		for value: Variant in Protocol.as_array(after.get(side)):
			var combatant: Dictionary = Protocol.as_dict(value)
			var id := Protocol.as_string(combatant.get("id"))
			if not old_hp.has(id):
				continue
			var amount := Protocol.as_int(combatant.get("hp")) - Protocol.as_int(old_hp[id])
			if amount != 0:
				out.append({"id": id, "amount": amount, "dead": Protocol.as_int(combatant.get("hp")) <= 0})
	return out


static func _hp_by_id(snapshot: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for side: String in ["enemies", "allies"]:
		for value: Variant in Protocol.as_array(snapshot.get(side)):
			var combatant: Dictionary = Protocol.as_dict(value)
			out[Protocol.as_string(combatant.get("id"))] = Protocol.as_int(combatant.get("hp"))
	return out


## 빗나간 공격의 대상. 모르면 빈 문자열이다.
##
## 내 공격(`combat.miss.self`)이면 내가 고른 대상, 고른 적이 없으면(전투 밖 첫 공격) 살아 있는
## 적이 하나일 때 그 적이다. 남의 공격이면 공격자 이름으로 편을 찾고, 반대편에 살아 있는
## 참가자가 하나일 때 그 참가자다. `pick` 은 이름 값을 지금 언어의 문자열로 바꾼다.
static func miss_target(snapshot: Dictionary, actor_name: String, is_self: bool, my_target: String,
		pick: Callable) -> String:
	if is_self:
		return my_target if not my_target.is_empty() else _sole_alive(snapshot, "enemies")
	for side: String in ["enemies", "allies"]:
		for value: Variant in Protocol.as_array(snapshot.get(side)):
			var combatant: Dictionary = Protocol.as_dict(value)
			var name: String = pick.call(combatant.get("name"))
			if name == actor_name:
				return _sole_alive(snapshot, "allies" if side == "enemies" else "enemies")
	return ""


static func _sole_alive(snapshot: Dictionary, side: String) -> String:
	var alive: Array[String] = []
	for value: Variant in Protocol.as_array(snapshot.get(side)):
		var combatant: Dictionary = Protocol.as_dict(value)
		if Protocol.as_bool(combatant.get("is_alive"), true):
			alive.append(Protocol.as_string(combatant.get("id")))
	return alive[0] if alive.size() == 1 else ""


## 새 `combat_state`. 다른 전투가 열리면 받은 이벤트를 비운다.
func begin(snapshot: Dictionary) -> void:
	var combat_id := Protocol.as_string(snapshot.get("combat_id"))
	if combat_id.is_empty() or combat_id == _combat_id:
		return
	_combat_id = combat_id
	_events.clear()
	_hits.clear()


## 전투 이벤트 하나를 기록한다.
func note_event(key: String, params: Dictionary) -> void:
	_events.append(key)
	if key == "combat.hit" or key == "combat.critical_hit":
		_hits.append({"damage": Protocol.as_int(params.get("damage")), "critical": key == "combat.critical_hit"})


## HP 가 `lost` 만큼 준 참가자에 띄울 피해. {"damage", "critical"}.
##
## 같은 피해량의 명중 이벤트가 있으면 그것을 쓴다. 쓰러졌으면(`dead`) 남은 HP 보다 큰 피해가
## 들어왔을 수 있으므로 더 큰 명중을 쓴다(남은 2 에 4 를 맞으면 4). 없으면 HP 차이 그대로다.
func take_hit(lost: int, dead: bool) -> Dictionary:
	var index := -1
	for i: int in _hits.size():
		var damage := Protocol.as_int(_hits[i].get("damage"))
		if damage == lost or (dead and damage > lost and index < 0):
			index = i
			if damage == lost:
				break
	if index < 0:
		return {"damage": lost, "critical": false}
	var hit: Dictionary = _hits[index]
	_hits.remove_at(index)
	return hit


## 숫자로 바뀌지 못한 명중을 버린다. 새 상태를 다 반영한 뒤 부른다.
func clear_hits() -> void:
	_hits.clear()


## 끝난 까닭. 패배 알림이 먼저, 그다음 승리, 마지막으로 보낸 행동이 도주면 도주다.
func outcome(last_verb: String) -> String:
	if _events.has("combat.defeat"):
		return DEFEAT
	if _events.has("combat.victory"):
		return VICTORY
	if last_verb == CombatKeys.FLEE:
		return FLED
	return ENDED
