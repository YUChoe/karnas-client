class_name Appearance
extends RefCounted

## 플레이어의 외형(스킨) 그리기 규칙(서버 wallet R5.7, R8.2, entities.md "player").
##
## `player.appearance` 는 슬롯 → 카탈로그 스킨 id 다. 값은 `store_catalog` 로 그린다:
## 이름 색·색조는 `#rrggbb`, 칭호는 언어별 문구, 입장·퇴장 문구는 `{arrive, leave}` 언어별
## 문구다. 모르는 id 는 무시한다. 스킨 숨기기(`hidden`)를 켜면 다른 플레이어의 것은 그리지 않는다.
## 판정에는 쓰지 않는다. 표시만 바꾼다.

## 카탈로그 스킨 id → 항목. `WalletStore.apply_catalog` 가 채운다
static var catalog: Dictionary = {}
## 설정의 "다른 플레이어 스킨 숨기기"
static var hidden := false


static func of(entity: Dictionary) -> Dictionary:
	if hidden and not Protocol.as_bool(entity.get("is_me")):
		return {}
	return Protocol.as_dict(entity.get("appearance"))


static func _value(appearance: Dictionary, slot: String) -> Variant:
	var skin := Protocol.as_dict(catalog.get(Protocol.as_string(appearance.get(slot))))
	if Protocol.as_string(skin.get("slot")) != slot:
		return null
	return skin.get("value")


## 이름 색. 없으면 null
static func name_colour(entity: Dictionary) -> Variant:
	var value := Protocol.as_string(_value(Appearance.of(entity), "name_color"))
	return Color.html(value) if Color.html_is_valid(value) else null


## 아이소 색조. 없으면 흰색(변화 없음). 원래 그림이 보이도록 반쯤만 섞는다
static func tint(entity: Dictionary) -> Color:
	var value := Protocol.as_string(_value(Appearance.of(entity), "tint"))
	if not Color.html_is_valid(value):
		return Color.WHITE
	return Color.WHITE.lerp(Color.html(value), 0.5)


## 색조 스킨의 원래 색. 없으면 null. 외형 도형은 옷 부위에만 섞는다(`LookLayers`)
static func tint_colour(entity: Dictionary) -> Variant:
	var value := Protocol.as_string(_value(Appearance.of(entity), "tint"))
	return Color.html(value) if Color.html_is_valid(value) else null


## 칭호 문구. 없으면 빈 문자열. 서식 문자는 걸러 낸다
static func title_text(entity: Dictionary, translator: TranslatorService) -> String:
	var value: Variant = _value(Appearance.of(entity), "title")
	if value == null or translator == null:
		return ""
	return Appearance.plain(translator.pick(value))


## 이름에 칭호를 붙인 표시. "이름, 칭호"
static func display_name(entity: Dictionary, name: String, translator: TranslatorService) -> String:
	var title := Appearance.title_text(entity, translator)
	return name if title.is_empty() else "%s, %s" % [name, title]


## 입장(which = "arrive")·퇴장("leave") 문구. 없으면 빈 문자열
static func room_change_text(entity: Dictionary, which: String, translator: TranslatorService) -> String:
	var value := Protocol.as_dict(_value(Appearance.of(entity), "arrive"))
	if value.is_empty() or translator == null:
		return ""
	return Appearance.plain(translator.pick(value.get(which)))


## 방 출입 로그 메시지. 입장·퇴장 문구 스킨이 있으면 그 문장, 없으면 기본 키
static func room_change_message(entity: Dictionary, key: String, which: String,
		translator: TranslatorService) -> Dictionary:
	var name := translator.pick(entity.get("name"))
	var text := Appearance.room_change_text(entity, which, translator)
	if text.is_empty():
		return {"key": key, "params": {"name": name}}
	return {"key": "ui.room.player_custom", "params": {"name": name, "text": text}}


## 서식·제어 문자를 지운 문구(카탈로그 문구는 서버도 검사하지만 한 번 더)
static func plain(text: String) -> String:
	var out := ""
	for ch: String in text:
		var code := ch.unicode_at(0)
		if code < 32 or code == 127 or "[]{}<>".contains(ch):
			continue
		out += ch
	return out


## RichTextLabel(BBCode)에 그대로 보일 문자열. 여는 대괄호를 `[lb]` 로 바꾼다
static func escape_bbcode(text: String) -> String:
	return text.replace("[", "[lb]")


## BBCode 로 색을 입힌 이름. 색이 없으면 이스케이프만
static func coloured_bbcode(text: String, colour: Variant) -> String:
	var safe := Appearance.escape_bbcode(text)
	if colour is Color:
		var c: Color = colour
		return "[color=#%s]%s[/color]" % [c.to_html(false), safe]
	return safe
