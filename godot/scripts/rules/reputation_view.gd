class_name ReputationView
extends RefCounted

## 세력별 개인 평판(`player_state.player.reputation`)을 화면 값으로 바꾼다.
##
## 단계 표는 서버(`FactionService`) 한 곳에만 있다. 클라이언트는 표를 복사하지 않고
## 서버가 보낸 지금 단계 구간(`stage_min`, `stage_max`) 안의 위치만 계산한다.
## 단계 이름은 몬스터 `standing` 과 같은 키(`reputation.stage.<standing>`)를 쓴다.

const STAGE_KEY_PREFIX := "reputation.stage."


## 평판 항목 목록. 필드가 없는 옛 서버면 빈 배열이다.
static func entries(player: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for value: Variant in Protocol.as_array(player.get("reputation")):
		var entry := Protocol.as_dict(value)
		if not entry.is_empty():
			out.append(entry)
	return out


## 단계 이름 번역 키. 단계가 없으면 빈 문자열이다.
static func stage_key(standing: Variant) -> String:
	var name := Protocol.as_string(standing)
	return "" if name.is_empty() else STAGE_KEY_PREFIX + name


## 단계 구간 안의 위치(0 ~ 1). 구간이 비었으면 0 이다.
static func ratio(entry: Dictionary) -> float:
	var low := Protocol.as_float(entry.get("stage_min"))
	var high := Protocol.as_float(entry.get("stage_max"))
	if high <= low:
		return 0.0
	return clampf((Protocol.as_float(entry.get("value")) - low) / (high - low), 0.0, 1.0)
