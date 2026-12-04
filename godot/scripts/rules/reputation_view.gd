class_name ReputationView
extends RefCounted

## 세력별 개인 평판(`player_state.player.reputation`)과 세력 이름을 화면 값으로 바꾼다.
##
## 단계 표(구간)는 서버(`FactionService`) 한 곳에만 있다. 화면은 단계 이름만 보인다
## (owner item 81: 값과 막대는 보이지 않는다). 단계 이름은 몬스터 `standing` 과 같은
## 키(`reputation.stage.<standing>`)이고 문구는 위키 평판 design 2절의 단계 이름이다.
##
## 세력 이름은 번역 키 `faction.<id>` 다(서버 `factions.name_en/name_ko` 와 같은 문구).
## 키가 없는 새 세력은 서버가 보낸 이름, 그것도 없으면 id 로 떨어진다.

const STAGE_KEY_PREFIX := TranslatorService.STAGE_KEY_PREFIX
const FACTION_KEY_PREFIX := "faction."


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


## 세력 이름. `fallback` 은 서버가 보낸 이름(언어별 dict 나 문자열)이다.
static func faction_name(translator: TranslatorService, faction_id: String,
		fallback: Variant = null) -> String:
	var key := FACTION_KEY_PREFIX + faction_id
	if translator.has_key(key):
		return translator.t(key)
	var text := translator.pick(fallback)
	return faction_id if text.is_empty() else text
