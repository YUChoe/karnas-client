class_name WeaponSkills
extends RefCounted

## 무기 숙련 표시 규칙(서버 8 `player_state.player.skills`, spec.server.nethack-items R14).
##
## 항목은 `{id, tier, practice, next}` 이고 `id` 순이다. `id` 는 `weapon:<무기 template_id>`,
## 맨손은 `weapon:bare`. `tier` 0 미숙, 1 기초, 2 숙련, 3 전문. `next` 는 다음 단계 문턱이며
## 전문이면 null 이다. 연습한 적 없는 숙련은 목록에 없다.
##
## 서버는 숙련 이름을 보내지 않는다. 소지품에 그 종류 무기가 있으면 그 이름을 쓰고, 없으면
## template_id 를 그대로 보인다. 맨손은 `ui.skill.bare` 다.

const PREFIX := "weapon:"
const BARE := "weapon:bare"
const BARE_KEY := "ui.skill.bare"
const TIER_KEY := "ui.skill.tier.%d"
const MAX_TIER := 3
## 숙련 id 를 params 로 싣는 이벤트 키 접두어(`skill.tier_up`, `skill.absorb.success`)
const EVENT_PREFIX := "skill."
const PARAM_SKILL := "skill"


## 서버가 숙련 목록을 보냈는가. 옛 서버(7 이하)와 숙련 서비스가 없는 서버는 보내지 않는다.
static func has_skills(player: Dictionary) -> bool:
	return player.get("skills") is Array


## 숙련 항목. 형식이 틀린 항목은 뺀다.
static func entries(player: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for value: Variant in Protocol.as_array(player.get("skills")):
		var entry := Protocol.as_dict(value)
		if not Protocol.as_string(entry.get("id")).begins_with(PREFIX):
			continue
		out.append(entry)
	return out


## 단계 이름 키. 범위 밖은 자른다.
static func tier_key(tier: int) -> String:
	return TIER_KEY % clampi(tier, 0, MAX_TIER)


## 숙련 이름 값. 맨손은 번역 메시지, 소지품에 같은 종류가 있으면 그 이름(언어별 dict),
## 없으면 template_id 문자열이다. 번역기의 `pick`/`text_of` 가 그대로 받는다.
##
## 이름은 진짜 이름이어야 하므로 강화값을 아는(0 이 아닌) 개체와 개인 이름이 있는 개체는
## 건너뛴다. 그런 개체의 `name` 은 강화값·개인 이름이 붙은 호환 이름이다(entities.md).
static func name_value(skill_id: String, items: Array) -> Variant:
	if skill_id == BARE:
		return {"key": BARE_KEY}
	var template_id := skill_id.trim_prefix(PREFIX)
	for value: Variant in items:
		var item := Protocol.as_dict(value)
		if Protocol.as_string(item.get("template_id")) != template_id:
			continue
		if item.get("pname") != null or Protocol.as_int(item.get("ench")) != 0:
			continue
		var name: Variant = item.get("name")
		if name is Dictionary:
			return name
	return template_id


## 숙련 이벤트의 `params.skill`(id)을 이름 값으로 바꾼 메시지. 해당 없으면 그대로 돌려준다.
static func named_message(message: Dictionary, items: Array) -> Dictionary:
	if not Protocol.as_string(message.get("key")).begins_with(EVENT_PREFIX):
		return message
	var params := Protocol.as_dict(message.get("params"))
	var skill_id := Protocol.as_string(params.get(PARAM_SKILL))
	if not skill_id.begins_with(PREFIX):
		return message
	var shown := params.duplicate()
	shown[PARAM_SKILL] = name_value(skill_id, items)
	var out := message.duplicate()
	out["params"] = shown
	return out
