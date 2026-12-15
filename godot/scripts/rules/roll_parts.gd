class_name RollParts
extends RefCounted

## 공격 굴림 보너스의 항목별 내역(서버 8 `combat.roll_info`·`combat.roll_info_dice` 의
## `params.parts`, spec.server.nethack-items R10.4).
##
## 항목: `base`(플레이어 2, 몬스터는 템플릿 명중), `ability`(힘), `skill`(숙련 단계),
## `weapon`(무기 명중 보정), `ench`(무기 강화값), `situation`(짐 단계 감점, 방어 중인 대상).
## 합이 `bonus` 다. 로그의 굴림 줄 아래 둘째 줄로 보인다. 기본 말고는 0 인 항목을 뺀다.

const ROLL_KEYS: Array[String] = ["combat.roll_info", "combat.roll_info_dice"]
const PARTS: Array[String] = ["base", "ability", "skill", "weapon", "ench", "situation"]
const PART_KEY := "ui.combat.roll_part.%s"
const LINE_KEY := "ui.combat.roll_parts"


## 내역 줄. 굴림 메시지가 아니거나 `parts` 가 없으면(옛 서버) 빈 문자열이다.
static func text(message: Dictionary, translator: TranslatorService) -> String:
	if not ROLL_KEYS.has(Protocol.as_string(message.get("key"))):
		return ""
	var parts := Protocol.as_dict(Protocol.as_dict(message.get("params")).get("parts"))
	var shown: PackedStringArray = []
	for name: String in PARTS:
		if not parts.has(name):
			continue
		var value := Protocol.as_int(parts.get(name))
		if value == 0 and name != "base":
			continue
		shown.append(translator.t(PART_KEY % name, {"value": ItemQuality.signed(value)}))
	if shown.is_empty():
		return ""
	return translator.t(LINE_KEY, {"parts": " · ".join(shown)})
