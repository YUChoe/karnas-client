class_name ApproachState
extends RefCounted

## 지금 접근(`approach`, server-to-client.md). 곁에 없는 대상의 동작을 보내면 칸 반경을 켠 서버가
## 곁 칸까지 걷게 한 뒤 원래 동작을 한다. 한 번에 하나다. 규칙을 끈 서버는 보내지 않으므로 늘 비어 있다.
##
## 길 찾기와 거리 판단은 하지 않는다. 서버가 알린 것만 담는다.

## 접근이 시작되거나 지워졌다. 화면이 표시를 다시 그린다
signal changed()
## 접근이 끝났다(`approach(ended)`). `message` 는 알릴 까닭(`target_lost`·`blocked`·`timeout`)에만 있다
signal ended(seq: int, reason: String, message: Dictionary)

const STARTED := "started"
const ENDED := "ended"
const ARRIVED := "arrived"

## 접근을 일으킨 action 의 seq. 0 이면 접근 중이 아니다
var seq := 0
var verb := ""
## 대상 uuid
var target := ""
## 서버가 고른 곁 칸(Vector2i). 대상이 움직여 서버가 바꿔도 다시 오지 않는다
var goal: Variant = null


func is_active() -> bool:
	return seq != 0


func apply(payload: Dictionary) -> void:
	var at := Protocol.as_int(payload.get("seq"))
	match Protocol.as_string(payload.get("state")):
		STARTED:
			if at == 0:
				return
			seq = at
			verb = Protocol.as_string(payload.get("verb"))
			target = Protocol.as_string(payload.get("target"))
			goal = IsoGrid.parse_cell(payload.get("goal"))
			changed.emit()
		ENDED:
			# 앞 접근의 늦은 끝이면 지금 접근은 그대로 둔다
			if at == seq:
				clear()
			ended.emit(at, Protocol.as_string(payload.get("reason")), Protocol.as_dict(payload.get("message")))


## 접근 상태를 지운다. 방이 바뀌거나 세션이 끝나면 부른다(서버의 `ended` 가 늦거나 빠져도 남지 않게).
func clear() -> void:
	if seq == 0:
		return
	seq = 0
	verb = ""
	target = ""
	goal = null
	changed.emit()
