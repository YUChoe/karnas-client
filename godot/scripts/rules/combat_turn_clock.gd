class_name CombatTurnClock
extends RefCounted

## 플레이어 차례의 남은 시간(item 170).
##
## 서버는 `combat_state` 에 `turn_time_left`(그 메시지를 만든 시각의 남은 초, 올림)를 싣는다.
## 몬스터 차례면 null 이고 옛 서버는 필드가 없다. 둘 다 표시하지 않는다. 받은 값으로 끝 시각을
## 잡고 클라이언트 시계로 줄인다. 새 `combat_state` 가 오면 다시 맞춘다. 시각은 밀리초이며
## 호출하는 쪽이 넘긴다(시험이 시계를 정한다).

const URGENT_SECONDS := 10

## 끝 시각(ms). 음수면 표시하지 않는다
var _deadline_ms := -1


## 새 `combat_state` 로 맞춘다. 차례가 없거나 끝난 전투도 표시하지 않는다.
func sync(snapshot: Dictionary, now_ms: int) -> void:
	var left: Variant = snapshot.get("turn_time_left")
	var shown := ((left is int or left is float)
		and not Protocol.as_string(snapshot.get("current_turn")).is_empty()
		and not Protocol.as_bool(snapshot.get("is_over")))
	_deadline_ms = now_ms + int(roundf(maxf(float(left), 0.0) * 1000.0)) if shown else -1


## 남은 초(올림, 0 이상). 표시하지 않으면 -1 이다.
func seconds_left(now_ms: int) -> int:
	if _deadline_ms < 0:
		return -1
	return maxi(0, ceili((_deadline_ms - now_ms) / 1000.0))


## 남은 시간이 적어 눈에 띄게 그릴지.
static func is_urgent(seconds: int) -> bool:
	return seconds >= 0 and seconds <= URGENT_SECONDS
