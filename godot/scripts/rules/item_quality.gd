class_name ItemQuality
extends RefCounted

## 소지품 퀄리티 표시 규칙.
##
## 서버는 소지품(`inventory.items`)에만 `quality`(1~5)·`dice`·`defense`·`stat_bonuses` 를 싣는다.
## 등급 이름은 클라이언트 번역(`item.quality.<n>`)이다. 보통(3)은 이름에 붙이지
## 않는다. 상점 목록 줄은 서버 대사 키로 오며 이 규칙을 쓰지 않는다(가림).

const MIN := 1
const MAX := 5
## 퀄리티가 없는 개체(물약, 읽을거리, 옛 개체)도 서버가 3 으로 보낸다
const STANDARD := 3
const NAME_KEY := "item.quality.%d"
const NAMED_KEY := "item.quality_named.%d"
## 장착 보너스로 보일 1차 능력치와 순서(상태 화면 `StatusScreen.STATS` 와 같다)
const BONUS_STATS: Array[String] = [
	"strength", "dexterity", "constitution", "intelligence", "wisdom", "charisma",
]


## 1~5 로 자른 퀄리티. 값이 없으면 보통이다.
static func of(item: Dictionary) -> int:
	return clampi(Protocol.as_int(item.get("quality"), STANDARD), MIN, MAX)


## 등급 이름 키(`item.quality.4`). 범위 밖이면 보통으로 본다.
static func grade_key(quality: int) -> String:
	return NAME_KEY % (quality if quality >= MIN and quality <= MAX else STANDARD)


## 이름 앞에 등급을 붙인 표시 이름. 보통은 이름 그대로다.
static func display_name(item: Dictionary, translator: TranslatorService) -> String:
	var name := translator.pick(item.get("name"))
	var quality := of(item)
	if quality == STANDARD:
		return name
	return translator.t(NAMED_KEY % quality, {"name": name})


## 아이템 정보 줄. 무기는 등급과 피해 주사위, 방어구는 등급과 방어이고, 장착하면
## 오르는 1차 능력치가 있으면 뒤에 붙인다(`bonus_text`). 모두 없고 보통이면 빈 문자열이다.
static func detail_text(item: Dictionary, translator: TranslatorService) -> String:
	var grade_part := _grade_text(item, translator)
	var bonus := bonus_text(item, translator)
	if grade_part.is_empty() or bonus.is_empty():
		return grade_part + bonus
	return grade_part + " · " + bonus


## 1차 능력치 보너스("체력 +1"). 서버 `stat_bonuses`(키는 `player_state.stats` 이름)를
## `BONUS_STATS` 순서로 잇는다. 모르는 키와 0 이하는 뺀다.
static func bonus_text(item: Dictionary, translator: TranslatorService) -> String:
	var bonuses := Protocol.as_dict(item.get("stat_bonuses"))
	var parts: PackedStringArray = []
	for stat: String in BONUS_STATS:
		var value := Protocol.as_int(bonuses.get(stat))
		if value > 0:
			parts.append(translator.t("ui.inventory.detail_bonus", {
				"stat": translator.t("ui.stat.%s" % stat), "value": value}))
	return " · ".join(parts)


static func _grade_text(item: Dictionary, translator: TranslatorService) -> String:
	var quality := of(item)
	var dice := Protocol.as_string(item.get("dice"))
	var defense: Variant = item.get("defense")
	var grade := translator.t(grade_key(quality))

	if not dice.is_empty():
		return translator.t("ui.inventory.detail_weapon", {"grade": grade, "dice": dice})
	if defense != null:
		return translator.t("ui.inventory.detail_armour", {
			"grade": grade, "defense": Protocol.as_int(defense)})
	if quality != STANDARD:
		return translator.t("ui.inventory.detail_grade", {"grade": grade})
	return ""
