class_name ItemQuality
extends RefCounted

## 소지품 퀄리티 표시 규칙.
##
## 서버는 소지품(`inventory.items`)에만 `quality`(1~5)·`dice`·`defense` 를 싣는다.
## 등급 이름은 클라이언트 번역(`item.quality.<n>`)이다. 보통(3)은 이름에 붙이지
## 않는다. 상점 목록 줄은 서버 대사 키로 오며 이 규칙을 쓰지 않는다(가림).

const MIN := 1
const MAX := 5
## 퀄리티가 없는 개체(물약, 읽을거리, 옛 개체)도 서버가 3 으로 보낸다
const STANDARD := 3
const NAME_KEY := "item.quality.%d"
const NAMED_KEY := "item.quality_named.%d"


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


## 아이템 정보 줄. 무기는 등급과 피해 주사위, 방어구는 등급과 방어다. 둘 다
## 없고 보통이면 보일 것이 없어 빈 문자열이다.
static func detail_text(item: Dictionary, translator: TranslatorService) -> String:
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
