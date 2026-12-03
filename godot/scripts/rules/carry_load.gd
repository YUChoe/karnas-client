class_name CarryLoad
extends RefCounted

## 소지 무게 초과 표시 규칙.
##
## 서버는 `player_state.player.overweight` 에 기력 소모 배율(1.0, 1.5, 2.0, 3.0)을
## 싣는다. 1.0 이면 초과가 아니다. 초과에 들어가거나 풀릴 때 `player.overweight`
## 이벤트를 한 번씩 보내며 풀릴 때는 `multiplier` 가 1.0 이다. 키가 하나라 풀림
## 문장은 클라이언트가 `player.overweight.cleared` 로 바꿔 보인다.

const EVENT_KEY := "player.overweight"
const CLEARED_KEY := "player.overweight.cleared"


## 상태의 배율. 값이 없으면 초과가 아닌 것으로 본다.
static func multiplier(player: Dictionary) -> float:
	return maxf(1.0, Protocol.as_float(player.get("overweight"), 1.0))


static func is_over(player: Dictionary) -> bool:
	return multiplier(player) > 1.0


## 로그에 그릴 메시지. 풀림 이벤트만 풀림 키로 바꾸고 나머지는 그대로 둔다.
static func event_message(message: Dictionary) -> Dictionary:
	if Protocol.as_string(message.get("key")) != EVENT_KEY:
		return message
	var params: Dictionary = Protocol.as_dict(message.get("params"))
	if Protocol.as_float(params.get("multiplier"), 1.0) > 1.0:
		return message
	return {"key": CLEARED_KEY, "params": params}
