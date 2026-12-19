class_name EolRules
extends RefCounted

## 생명의 정수(EoL) 흡수 버튼 규칙.
##
## 서버 `player_state.player` 의 `base_stats`(기본 스탯), `stats`(장비·체형 보정 포함 효과
## 스탯), `eol{held, unlocked, cap, costs}` 와 마지막 `room_info.room.tags` 로
## 상태 화면의 스탯 행을 만든다. 서버가 같은 검사를 다시 하므로 여기 판정은
## 버튼을 미리 끄는 데만 쓴다. 옛 서버처럼 `base_stats` 나 `eol` 이 없으면
## 흡수 버튼을 두지 않고 효과 스탯만 보인다.

const TAG_SANCTUARY := "sanctuary"

## 버튼을 끈 이유. 화면이 안내 줄과 버튼 글자를 고른다
const OK := ""
const LOCKED := "locked"
const NEED_SANCTUARY := "need_sanctuary"
const MAXED := "maxed"
const NOT_ENOUGH := "not_enough"


## 서버가 EoL 요약을 보냈는가. 퀘스트 엔진이 꺼진 서버는 보내지 않는다.
static func has_eol(player: Dictionary) -> bool:
	return player.get("eol") is Dictionary and player.get("base_stats") is Dictionary


## 보유량.
static func held(player: Dictionary) -> int:
	return Protocol.as_int(Protocol.as_dict(player.get("eol")).get("held"))


## 기본값. `base_stats` 가 없으면 효과 스탯으로 떨어진다.
static func base_value(player: Dictionary, stat: String) -> int:
	var base: Variant = Protocol.as_dict(player.get("base_stats")).get(stat)
	if base == null:
		return Protocol.as_int(Protocol.as_dict(player.get("stats")).get(stat))
	return Protocol.as_int(base)


## 장비 보너스. 효과 스탯 - 기본값 - 체형 보정(`trait_bonuses`, item 178)이며 `base_stats` 가 없으면
## 0 이다. 체형 보정은 `BodyTraits.bonus` 로 따로 보인다.
static func bonus(player: Dictionary, stat: String) -> int:
	if not (player.get("base_stats") is Dictionary):
		return 0
	var effective := Protocol.as_int(Protocol.as_dict(player.get("stats")).get(stat))
	return effective - base_value(player, stat) - BodyTraits.bonus(player, stat)


## 다음 1 단계 비용. 상한이면 -1 이다(서버 `null`).
static func cost(player: Dictionary, stat: String) -> int:
	var costs: Dictionary = Protocol.as_dict(Protocol.as_dict(player.get("eol")).get("costs"))
	var value: Variant = costs.get(stat)
	return -1 if value == null else Protocol.as_int(value)


## 방이 성소인가.
static func in_sanctuary(room: Dictionary) -> bool:
	return Protocol.as_array(room.get("tags")).has(TAG_SANCTUARY)


## 화면 전체에 걸리는 이유. 해금 전과 성소 밖은 모든 버튼에 같다.
static func screen_block(player: Dictionary, room: Dictionary) -> String:
	if not Protocol.as_bool(Protocol.as_dict(player.get("eol")).get("unlocked")):
		return LOCKED
	if not in_sanctuary(room):
		return NEED_SANCTUARY
	return OK


## 스탯 하나의 버튼을 끄는 이유. 빈 문자열이면 누를 수 있다.
static func block_reason(player: Dictionary, room: Dictionary, stat: String) -> String:
	var screen := screen_block(player, room)
	if screen != OK:
		return screen
	var price := cost(player, stat)
	if price < 0:
		return MAXED
	if held(player) < price:
		return NOT_ENOUGH
	return OK


## 무기 숙련 흡수 버튼을 끄는 이유(서버 8 `skills[].eol_cost`). `cost` 가 음수면 전문이다.
static func skill_block_reason(player: Dictionary, room: Dictionary, cost: int) -> String:
	var screen := screen_block(player, room)
	if screen != OK:
		return screen
	if cost < 0:
		return MAXED
	if held(player) < cost:
		return NOT_ENOUGH
	return OK
