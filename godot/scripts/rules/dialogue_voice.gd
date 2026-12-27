class_name DialogueVoice
extends RefCounted

## 대사에 끼어드는 능력치·스킬의 목소리 줄(server-to-client.md "목소리 줄(lines[].voice)").
##
## `login.features` 에 `dialogue_voice` 를 선언한 세션에만 `dialogue.lines[]` 에 `voice: {kind, id}` 가
## 실린다. 그 줄은 NPC 의 말이 아니므로 NPC 이름과 따옴표 없이 `[능력치 이름] 문장` 으로 보이고
## 종류마다 다른 색을 입힌다. 색만으로 가르지 않도록 이름은 늘 붙인다. 번역할 수 없는 id 는
## 이름 없이 문장만 `UNKNOWN_COLOUR` 로 그린다.
##
## 색은 대화 창 바탕(테마 `panel_bg`, `BACKGROUND`)에 대해 글자 대비 4.5:1 이상이다
## (`test_dialogue_voice.gd` 가 잰다). 대사 기본 색(테마 RichTextLabel `default_color`)과 금색
## 강조(0.83, 0.66, 0.29)와 겹치지 않게 색상을 고르게 나눴다. 몸 쪽 능력치는 붉은 쪽, 머리 쪽은
## 푸른 쪽, 스킬은 그 사이다.

const KIND_STAT := "stat"
const KIND_SKILL := "skill"
const STAT_KEY := "ui.stat.%s"
const SKILL_KEY := "ui.skill.%s"
const LINE_KEY := "ui.dialogue.voice_line"

## 대화 창 바탕. 대비를 잴 때만 쓴다
const BACKGROUND := Color(0.169, 0.141, 0.114)
## 종류 → id → 글자 색
const COLOURS := {
	KIND_STAT: {
		"strength": Color("ff7a70"),
		"constitution": Color("ffa04d"),
		"dexterity": Color("e6dc50"),
		"intelligence": Color("7ea6ff"),
		"wisdom": Color("b399ff"),
		"charisma": Color("ff86b4"),
	},
	KIND_SKILL: {
		"intuition": Color("86d96a"),
		"conversation": Color("4fd1bd"),
		"endurance": Color("e083f0"),
	},
}
## 번역할 수 없는 id 의 줄
const UNKNOWN_COLOUR := Color("9e998f")


## 서버 대사 한 줄의 `voice`. 없거나 형식이 틀리면 빈 dict
static func of(line: Variant) -> Dictionary:
	if not line is Dictionary:
		return {}
	var source: Dictionary = line
	var voice := Protocol.as_dict(source.get("voice"))
	if Protocol.as_string(voice.get("kind")).is_empty():
		return {}
	return voice


## 이 클라이언트가 아는 종류·id 인가
static func known(voice: Dictionary) -> bool:
	var ids := Protocol.as_dict(COLOURS.get(Protocol.as_string(voice.get("kind"))))
	return ids.has(Protocol.as_string(voice.get("id")))


static func colour_of(voice: Dictionary) -> Color:
	if not known(voice):
		return UNKNOWN_COLOUR
	var ids: Dictionary = COLOURS[Protocol.as_string(voice.get("kind"))]
	return ids[Protocol.as_string(voice.get("id"))]


## 능력치·스킬 이름. 모르는 id 거나 번역이 없으면 빈 문자열
static func name_of(voice: Dictionary, translator: TranslatorService) -> String:
	if not known(voice):
		return ""
	var pattern := STAT_KEY if Protocol.as_string(voice.get("kind")) == KIND_STAT else SKILL_KEY
	var key := pattern % Protocol.as_string(voice.get("id"))
	return translator.t(key) if translator.has_key(key) else ""


## 목소리 줄 한 줄. 이름이 없으면 문장만
static func line_text(voice: Dictionary, text: String, translator: TranslatorService) -> String:
	var name := name_of(voice, translator)
	if name.is_empty():
		return text
	return translator.t(LINE_KEY, {"name": name, "text": text})
