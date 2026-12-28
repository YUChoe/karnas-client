class_name TargetDetails
extends RefCounted

## 살펴보기(owner item 128)가 팝오버 안에 펼치는 줄의 내용 규칙.
##
## 서버가 보낸 사본의 필드만 말로 바꾼다. 판정(숨은 것 찾기, 간파)은 하지 않는다.
## 줄은 세력·평판, 다친 정도, 설명, 사물 성질 순이다. 빈 줄은 빈 문자열이다.

## 다친 정도의 문턱(남은 HP 비율). 위에서부터 처음 넘는 단계다
const CONDITION_STEPS: Array = [
	[1.0, "ui.target.condition.unhurt"],
	[0.66, "ui.target.condition.light"],
	[0.33, "ui.target.condition.wounded"],
	[0.0, "ui.target.condition.badly"],
]


## 세력 이름과 평판 단계(또는 관계)를 한 줄에 담는다. 스택 수량은 이름에 붙는다.
static func meta_text(entity: Dictionary, translator: TranslatorService) -> String:
	var parts: Array[String] = []

	var faction := Protocol.as_string(entity.get("faction_id"))
	if not faction.is_empty():
		parts.append(ReputationView.faction_name(translator, faction))

	# 평판 단계가 오면 그것을, 없으면(옛 서버) 관계 묶음을 보인다
	var stage := ReputationView.stage_key(entity.get("standing"))
	var disposition := Protocol.as_string(entity.get("disposition"))
	if not stage.is_empty():
		parts.append(translator.t(stage))
	elif not disposition.is_empty():
		parts.append(translator.t("ui.disposition.%s" % disposition))

	return "  ".join(parts)


## 다친 정도의 번역 키. 최대 HP 가 없는 대상(사물, 다른 플레이어)은 빈 문자열이다.
## 수치는 보이지 않는다. 숫자 HP 는 전투 화면의 몫이다.
static func condition_key(entity: Dictionary) -> String:
	var max_hp := Protocol.as_int(entity.get("max_hp"), 0)
	if max_hp <= 0:
		return ""
	var ratio := float(Protocol.as_int(entity.get("hp"), max_hp)) / float(max_hp)
	for step: Array in CONDITION_STEPS:
		if ratio >= float(step[0]):
			return str(step[1])
	return str(CONDITION_STEPS[-1][1])


## 설명. 비었으면 "더 볼 것이 없습니다." 다.
static func description_text(entity: Dictionary, translator: TranslatorService) -> String:
	var description := translator.pick(entity.get("description"))
	return description if not description.is_empty() else translator.t("ui.target.no_description")


## 사물 성질 줄(읽을 수 있다, 열 수 있다, 옮길 수 없다). 사물이 아니면 빈 문자열이다.
static func traits_text(entity: Dictionary, translator: TranslatorService) -> String:
	if Protocol.as_string(entity.get("kind")) != ActionRules.KIND_OBJECT:
		return ""
	var parts: Array[String] = []
	if Protocol.as_bool(entity.get("is_readable")):
		parts.append(translator.t("ui.target.trait.readable"))
	if Protocol.as_bool(entity.get("is_container")):
		parts.append(translator.t("ui.target.trait.container"))
	if Protocol.as_bool(entity.get("is_fixed")):
		parts.append(translator.t("ui.target.trait.fixed"))
	return " ".join(parts)


## 팝오버 머리줄의 이름. 스택이면 목록 버튼처럼 "×n" 을 붙인다.
static func name_text(entity: Dictionary, translator: TranslatorService) -> String:
	# 서버 8 개체는 조립 이름(`display_name`)에 등급·강화값·수량이 들어 있다
	if ItemQuality.has_assembled(entity):
		return ItemQuality.display_name(entity, translator)
	var label := MonsterPacks.suffixed(translator.pick(entity.get("name")), entity)
	var stack := Protocol.as_int(entity.get("stack_count"), 1)
	return "%s ×%d" % [label, stack] if stack > 1 else label
