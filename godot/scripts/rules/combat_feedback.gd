class_name CombatFeedback
extends RefCounted

## 전투 피드백과 끝 판정(spec.client.combat-ui.design 6장, 8장, owner item 133 D4).
##
## 서버 전투 이벤트는 공격과 결과에 행위자·대상 참가자 id(`actor_id`, `target_id`)를 싣는다(D6,
## 서버 dec318d). 데미지 숫자와 "빗나감" 은 이벤트가 오는 즉시 그 `target_id` 위에 띄운다(`event_pop`).
## id 가 없는 경우(회복처럼 이벤트가 없는 HP 변화, 옛 서버)만 직전과 새 `combat_state` 의 HP 차이와
## 이름 추론으로 대신한다. 로그 줄은 서버 문구 그대로라 빗나감 줄의 공격자 표시는 바뀌지 않는다.
## 노드가 없어 단위 시험으로 검증한다.

const VICTORY := "victory"
const DEFEAT := "defeat"
const FLED := "fled"
const ENDED := "ended"
const HIT_KEYS: Array[String] = ["combat.hit", "combat.critical_hit"]

## 이 전투에서 받은 이벤트 키(끝 판정용)
var _events: Array[String] = []
## 아직 숫자로 띄우지 않은 명중(대상 id 가 없던 것) [{"damage", "critical"}]
var _hits: Array[Dictionary] = []
## 이벤트로 이미 숫자를 띄운 참가자. 다음 상태의 HP 차이에서 뺀다
var _covered: Array[String] = []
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


## 기록의 피해 문장 뒤에 붙일 까닭(item 307). 맞은 쪽의 방어가 줄인 양 `reduced` 가 온 명중에만 있고,
## 그 밖에는(옛 서버, 줄지 않은 피해) 빈 문자열이다.
static func reduced_text(message: Dictionary, translator: TranslatorService) -> String:
	if not HIT_KEYS.has(Protocol.as_string(message.get("key"))):
		return ""
	var reduced := Protocol.as_int(Protocol.as_dict(message.get("params")).get("reduced"))
	return translator.t("ui.combat.reduced", {"reduced": reduced}) if reduced > 0 else ""


## 새 `combat_state`. 다른 전투가 열리면 받은 이벤트를 비우고 참을 돌려준다. 같은 전투로 돌아온 것(재접속,
## 도주 뒤 합류)이면 거짓이다.
func begin(snapshot: Dictionary) -> bool:
	var combat_id := Protocol.as_string(snapshot.get("combat_id"))
	if combat_id.is_empty() or combat_id == _combat_id:
		return false
	_combat_id = combat_id
	_events.clear()
	clear_hits()
	return true


## 전투 이벤트 하나를 기록한다.
func note_event(key: String, params: Dictionary) -> void:
	_events.append(key)
	if HIT_KEYS.has(key):
		var target := Protocol.as_string(params.get("target_id"))
		if not target.is_empty():
			_covered.append(target)
		else:
			_hits.append({"damage": Protocol.as_int(params.get("damage")), "critical": key == "combat.critical_hit"})


## 이벤트를 받자마자 띄울 것. {"id", "kind"("damage"|"critical"|"miss"), "damage"}.
## `target_id` 가 없거나 띄울 이벤트가 아니면 빈 dict 다(HP 차이·추론으로 대신한다).
static func event_pop(key: String, params: Dictionary) -> Dictionary:
	var target := Protocol.as_string(params.get("target_id"))
	if target.is_empty():
		return {}
	match key:
		"combat.hit":
			return {"id": target, "kind": "damage", "damage": Protocol.as_int(params.get("damage"))}
		"combat.critical_hit":
			return {"id": target, "kind": "critical", "damage": Protocol.as_int(params.get("damage"))}
		"combat.miss", "combat.miss.self":
			return {"id": target, "kind": "miss"}
	return {}


## 이 참가자의 피해 숫자를 이미 이벤트로 띄웠는가.
func covered(combatant_id: String) -> bool:
	return _covered.has(combatant_id)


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


## 숫자로 바뀌지 못한 명중과 이벤트로 띄운 표시를 버린다. 새 상태를 다 반영한 뒤 부른다.
func clear_hits() -> void:
	_hits.clear()
	_covered.clear()


## 끝난 까닭. 패배 알림이 먼저, 그다음 승리, 마지막으로 보낸 행동이 도주면 도주다.
func outcome(last_verb: String) -> String:
	if _events.has("combat.defeat"):
		return DEFEAT
	for key: String in _events:
		if MonsterPacks.is_victory_key(key):
			return VICTORY
	if last_verb == CombatKeys.FLEE:
		return FLED
	return ENDED
