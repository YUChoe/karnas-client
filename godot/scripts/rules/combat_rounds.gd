class_name CombatRounds
extends RefCounted

## 전투 라운드와 참가자 이름(spec.client.combat-ui.design 3장, 5장).
##
## 서버는 D6(dec318d)부터 `combat_state.round` 에 실제 라운드를, `turn_number` 에 행동 일련번호를
## 싣는다. `turn_number` 가 있으면 서버 `round` 를 쓴다(`server_round`). 그 전 서버의 `round` 는
## 행동 수라(두 번 행동하면 "라운드 3") 그때만 클라이언트가 센다(`update`). 전투가 바뀌면 1 에서
## 시작하고, 지금 차례의 `turn_order` 위치가 직전 차례보다 앞이면(한 바퀴 돌아 되감기면) 1 올린다.
## 같은 차례가 다시 오면 그대로다.

## 같은 이름에 붙이는 글자. 다 쓰면 숫자를 붙인다
const LETTERS := "ABCDEFGHIJKLMNOPQRSTUVWXYZ"

var value := 1
var _combat_id := ""
var _last_turn := ""
var _last_index := -1


## 새 `combat_state` 를 반영하고 라운드를 돌려준다.
func update(snapshot: Dictionary) -> int:
	var combat_id := Protocol.as_string(snapshot.get("combat_id"))
	var turn := Protocol.as_string(snapshot.get("current_turn"))
	var index := Protocol.as_array(snapshot.get("turn_order")).find(turn)
	if combat_id != _combat_id:
		_combat_id = combat_id
		value = 1
	elif turn != _last_turn and index >= 0 and _last_index >= 0 and index <= _last_index:
		value += 1
	_last_turn = turn
	_last_index = index
	return value


## 서버가 센 실제 라운드. 옛 서버(`turn_number` 없음)면 0 이다.
static func server_round(snapshot: Dictionary) -> int:
	if not snapshot.has("turn_number"):
		return 0
	return Protocol.as_int(snapshot.get("round"))


## 이름 목록에 같은 이름이 둘 이상이면 순서대로 " A", " B" 를 붙인다. 하나뿐인 이름은 그대로다.
static func suffixed(names: Array[String]) -> Array[String]:
	var counts: Dictionary = {}
	for name: String in names:
		counts[name] = Protocol.as_int(counts.get(name)) + 1
	var seen: Dictionary = {}
	var out: Array[String] = []
	for name: String in names:
		if Protocol.as_int(counts.get(name)) < 2:
			out.append(name)
			continue
		var n := Protocol.as_int(seen.get(name))
		seen[name] = n + 1
		var mark := LETTERS[n] if n < LETTERS.length() else str(n + 1)
		out.append("%s %s" % [name, mark])
	return out


## 참가자 id → 보이는 이름. 적과 우리 편을 따로 센다.
static func display_names(snapshot: Dictionary, translator: TranslatorService) -> Dictionary:
	var out: Dictionary = {}
	for side: String in ["enemies", "allies"]:
		var ids: Array[String] = []
		var names: Array[String] = []
		for entry: Variant in Protocol.as_array(snapshot.get(side)):
			var combatant: Dictionary = Protocol.as_dict(entry)
			ids.append(Protocol.as_string(combatant.get("id")))
			names.append(translator.pick(combatant.get("name")) if translator != null else "")
		var shown := suffixed(names)
		for i: int in ids.size():
			out[ids[i]] = shown[i]
	return out


## 끝 상태(`is_over`)의 보이는 모습. 떠나는 사람(나)은 참가자 목록에서 빠져 오므로 직전 상태(`previous`)의
## 참가자로 채우고, 차례는 비운다. "전투 종료" 알림 동안 무대가 비지 않게 한다.
static func ended_view(snapshot: Dictionary, previous: Dictionary) -> Dictionary:
	var view := snapshot.duplicate(true)
	view["current_turn"] = ""
	if Protocol.as_string(previous.get("combat_id")) != Protocol.as_string(snapshot.get("combat_id")):
		return view
	for side: String in ["enemies", "allies"]:
		var listed: Array = Protocol.as_array(view.get(side)).duplicate()
		var ids: Array[String] = []
		for value: Variant in listed:
			ids.append(Protocol.as_string(Protocol.as_dict(value).get("id")))
		for value: Variant in Protocol.as_array(previous.get(side)):
			if not ids.has(Protocol.as_string(Protocol.as_dict(value).get("id"))):
				listed.append(value)
		view[side] = listed
	return view
