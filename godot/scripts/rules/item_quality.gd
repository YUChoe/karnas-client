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
const REVEALED_KEY := "shop.quality_revealed"
const REVEALED_ENCH_KEY := "shop.quality_revealed.ench"
## 장착 보너스로 보일 1차 능력치와 순서(상태 화면 `StatusScreen.STATS` 와 같다)
const BONUS_STATS: Array[String] = [
	"strength", "dexterity", "constitution", "intelligence", "wisdom", "charisma",
]


## 서버가 조립한 표시 이름(언어별 dict)이 있는가. 있으면 수량도 이름에 들어 있다.
static func has_assembled(item: Dictionary) -> bool:
	var assembled: Variant = item.get("display_name")
	return assembled is Dictionary and Protocol.as_dict(assembled).has(TranslatorService.FALLBACK_LOCALE)


## 1~5 로 자른 퀄리티. 값이 없으면 보통이다.
static func of(item: Dictionary) -> int:
	return clampi(Protocol.as_int(item.get("quality"), STANDARD), MIN, MAX)


## 등급 이름 키(`item.quality.4`). 범위 밖이면 보통으로 본다.
static func grade_key(quality: int) -> String:
	return NAME_KEY % (quality if quality >= MIN and quality <= MAX else STANDARD)


## 표시 이름. 서버 8 은 개체마다 `display_name`(수량·독·강화값·등급·이름·개인 이름·상태
## 괄호를 조립한 {en, ko})을 보내며 그대로 쓴다(nethack-items design 4.1). 등급 접두를
## 서버가 붙였으므로 여기서 다시 붙이지 않는다.
##
## `display_name` 이 언어별 dict 가 아니면(옛 서버, 몬스터, 플레이어의 표시 이름 문자열)
## `name` 앞에 클라이언트가 등급을 붙인다(`item.quality_named.<n>`). 보통은 이름 그대로다.
static func display_name(item: Dictionary, translator: TranslatorService) -> String:
	if has_assembled(item):
		return translator.pick(item.get("display_name"))
	var name := translator.pick(item.get("name"))
	var quality := of(item)
	if quality == STANDARD:
		return name
	return translator.t(NAMED_KEY % quality, {"name": name})


## 아이템 정보 줄. 무기는 등급과 피해 주사위, 방어구는 등급과 방어이고, 그 뒤에
## 강화값(`ench_text`)과 장착하면 오르는 1차 능력치(`bonus_text`)를 붙인다. 던전 회차
## 획득물이면 "굴에서 얻은 것" 을 끝에 붙인다. 모두 없고 보통이면 빈 문자열이다.
static func detail_text(item: Dictionary, translator: TranslatorService) -> String:
	var parts: PackedStringArray = []
	for part: String in [_grade_text(item, translator), ench_text(item, translator),
			bonus_text(item, translator), DungeonView.run_loot_text(item, translator)]:
		if not part.is_empty():
			parts.append(part)
	return " · ".join(parts)


## 무기·방어구의 강화값("강화 +1"). 서버 `ench` 가 null 이면 수치를 모르는 것이고
## "강화 모름" 이다. `ench` 필드가 없는 옛 서버와 무기·방어구가 아닌 개체는 빈 문자열이다.
## 등급 주사위·방어(`dice`·`defense`)에는 강화값이 들어 있지 않다.
static func ench_text(item: Dictionary, translator: TranslatorService) -> String:
	if not item.has("ench") or not _is_gear(item):
		return ""
	var ench: Variant = item.get("ench")
	if ench == null:
		return translator.t("ui.inventory.detail_ench_unknown")
	return translator.t("ui.inventory.detail_ench", {"ench": signed(Protocol.as_int(ench))})


## 부호 붙은 정수("+1", "-2", "+0")
static func signed(value: int) -> String:
	return ("+%d" if value >= 0 else "%d") % value


static func _is_gear(item: Dictionary) -> bool:
	return not Protocol.as_string(item.get("dice")).is_empty() or item.get("defense") != null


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


## 상점 구매 뒤 등급 공개(`shop.quality_revealed`). 서버 8 은 강화값 `ench` 를 함께 싣는다.
## 0 이 아니면 강화값을 말하는 문장(`shop.quality_revealed.ench`)으로 바꾸고 값에 부호를 붙인다.
static func revealed_message(message: Dictionary) -> Dictionary:
	if Protocol.as_string(message.get("key")) != REVEALED_KEY:
		return message
	var params: Dictionary = Protocol.as_dict(message.get("params")).duplicate()
	var ench: Variant = params.get("ench")
	if ench == null or Protocol.as_int(ench) == 0:
		return message
	params["ench"] = signed(Protocol.as_int(ench))
	return {"key": REVEALED_ENCH_KEY, "params": params}
