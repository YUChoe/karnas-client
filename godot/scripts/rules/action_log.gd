class_name ActionLog
extends RefCounted

## 플레이어가 한 행동을 메인 로그에 한 줄로 남기는 규칙.
##
## 서버가 같은 뜻의 결과 줄(`event`)을 이미 보내는 동사는 남기지 않는다. 줍기
## (`obj.get.success`)·버리기·건네기·넣기·꺼내기·장착·해제·사용·휴식·일어서기·
## EoL 흡수·따라가기·감정 표현·이름 변경·도주·전투 중 공격이 그렇다. 둘 다 찍으면
## 한 행동이 두 줄이 된다.
##
## 남기는 동사는 성공해도 서버가 결과 줄을 보내지 않는 것들이다. 화면만 바뀌므로
## 로그에는 아무것도 남지 않았다.
##
## 이동(`move`, `enter`)은 보낼 때가 아니라 도착한 `room_info` 로 찍는다. 방 이름
## 컬럼이 없어 도착 위치를 지형과 좌표로 보이는데, 그 값은 도착해야 안다. 막히면
## 서버가 `movement.no_exit` 를 보내므로 행동 줄 없이 그 줄만 남는다.
##
## 거절되면 행동 줄 뒤에 거절 사유를 잇는다. 알림 줄은 다음 안내가 덮으므로 로그에
## 남지 않으면 행동 줄만 남아 성공한 것처럼 읽힌다.
##
## 대상 이름은 언어별 dict 그대로 params 에 담는다. 로그가 locale 이 바뀌면 다시
## 번역한다.

const KEY_PREFIX := "ui.action_log."
## 로그 채널. "전체" 탭에만 보인다
const CHANNEL := "action"

const VERB_MOVE := "move"
const VERB_ENTER := "enter"
const VERB_TALK := "talk"
const VERB_DIALOGUE_CHOICE := "dialogue_choice"
const VERB_DIALOGUE_END := "dialogue_end"
const VERB_ATTACK := "attack"
const VERB_END_TURN := "end_turn"
const VERB_OPEN := "open"
const VERB_READ := "read"

## 이름이 있는 대상을 찍는 동사 → 키 꼬리
const TARGET_VERBS := {
	VERB_TALK: "talk",
	VERB_ATTACK: "attack",
	VERB_OPEN: "open",
	VERB_READ: "read",
}

## 행동 줄을 남긴 요청. seq → true. 거절 사유를 이을지 정한다
var _logged: Dictionary = {}
## 도착을 기다리는 이동. seq → {"verb", "direction"}
var _moves: Dictionary = {}


## 보낸 행동. 바로 찍을 줄을 돌려준다. 찍을 것이 없으면 빈 dict 다.
func on_sent(
	seq: int, verb: String, target: String, params: Dictionary,
	state: GameStateStore
) -> Dictionary:
	if verb == VERB_MOVE or verb == VERB_ENTER:
		_moves[seq] = {
			"verb": verb,
			"direction": Protocol.as_string(params.get("direction")),
		}
		return {}

	var message := ActionLog.line_for(verb, target, params, state)
	if not message.is_empty():
		_logged[seq] = true
	return message


## 새 방 정보가 왔다. 기다리던 이동이 있으면 도착 줄을 돌려준다.
##
## 성공한 이동에는 seq 가 실려 오지 않는다. 이동 요청은 한 번에 하나만 보내므로
## (탐험 화면이 응답 전까지 출구를 끈다) 가장 먼저 보낸 것을 쓴다.
func on_room_changed(room: Dictionary) -> Dictionary:
	if _moves.is_empty() or room.is_empty():
		return {}
	var seqs: Array = _moves.keys()
	seqs.sort()
	var move: Dictionary = Protocol.as_dict(_moves[seqs[0]])
	_moves.clear()
	return ActionLog.arrival_line(
		Protocol.as_string(move.get("verb")),
		Protocol.as_string(move.get("direction")), room)


## 거절됐다. 행동 줄을 남긴 요청이면 거절 사유 줄을 돌려준다.
func on_rejected(seq: int, payload: Dictionary) -> Dictionary:
	_moves.erase(seq)
	if not _logged.has(seq):
		return {}
	_logged.erase(seq)
	return RejectionPolicy.notice_message(payload)


## 요청이 끝났다(거절 또는 무응답). 남은 기록을 지운다.
func forget(seq: int) -> void:
	_logged.erase(seq)
	_moves.erase(seq)


## 도착을 기다리던 이동을 모두 버린다. 걷다 멈춰 방이 바뀌지 않을 때 쓴다.
func forget_moves() -> void:
	_moves.clear()


## 동사와 대상으로 행동 줄을 만든다. 남기지 않는 동사면 빈 dict 다.
static func line_for(
	verb: String, target: String, params: Dictionary, state: GameStateStore
) -> Dictionary:
	match verb:
		VERB_DIALOGUE_CHOICE:
			return _choice_line(params, state)
		VERB_DIALOGUE_END:
			var speaker: Dictionary = Protocol.as_dict(state.dialogue.get("speaker"))
			return _named("dialogue_end", speaker.get("name"))
		VERB_END_TURN:
			return {"key": KEY_PREFIX + "end_turn", "params": {}}
		VERB_ATTACK:
			# 전투 중 공격은 서버가 `combat.attack_swing` 으로 알린다
			if _in_combat(state):
				return {}
		VERB_READ:
			# 쪽 넘김은 읽기 화면 안의 일이다
			if params.has("page"):
				return {}

	if not TARGET_VERBS.has(verb):
		return {}
	return _named(str(TARGET_VERBS[verb]), name_of(target, state))


## 도착 줄. 방향 이동은 방향별 키, 통로 진입은 `enter` 키다.
static func arrival_line(verb: String, direction: String, room: Dictionary) -> Dictionary:
	var key := KEY_PREFIX + "enter"
	if verb == VERB_MOVE:
		key = KEY_PREFIX + "move." + direction
	return {"key": key, "params": {"position": position_of(room)}}


## 위치 표기. 미니맵 위치 줄과 같다. 지형을 모르면 좌표만, 좌표가 없으면 그렇다고 쓴다.
static func position_of(room: Dictionary) -> Variant:
	if room.get("x") == null or room.get("y") == null:
		return {"key": "ui.map.no_position", "params": {}}
	var coords := "(%d, %d)" % [
		Protocol.as_int(room.get("x")), Protocol.as_int(room.get("y"))]
	var terrain := Terrain.normalize(room.get("room_type"))
	if terrain == Terrain.UNKNOWN:
		return coords
	return {"key": "ui.room.position", "params": {
		"terrain": {"key": Terrain.name_key(terrain), "params": {}},
		"coords": coords,
	}}


## 대상 이름. 방 엔티티, 소지품 순으로 찾는다. 없으면 null 이다.
static func name_of(target: String, state: GameStateStore) -> Variant:
	if target.is_empty():
		return null
	var entity: Dictionary = Protocol.as_dict(state.entities.get(target))
	if not entity.is_empty():
		return entity.get("name")
	for value: Variant in Protocol.as_array(state.inventory.get("items")):
		var item: Dictionary = Protocol.as_dict(value)
		if Protocol.as_string(item.get("id")) == target:
			return item.get("name")
	return null


static func _choice_line(params: Dictionary, state: GameStateStore) -> Dictionary:
	var index := Protocol.as_int(params.get("choice"), -1)
	for value: Variant in Protocol.as_array(state.dialogue.get("choices")):
		var choice: Dictionary = Protocol.as_dict(value)
		if Protocol.as_int(choice.get("index"), -2) == index:
			return {"key": KEY_PREFIX + "dialogue_choice",
				"params": {"text": choice.get("text")}}
	return {}


static func _named(tail: String, name: Variant) -> Dictionary:
	if name == null:
		return {}
	return {"key": KEY_PREFIX + tail, "params": {"name": name}}


static func _in_combat(state: GameStateStore) -> bool:
	return (not state.combat.is_empty()
		and not Protocol.as_bool(state.combat.get("is_over")))
