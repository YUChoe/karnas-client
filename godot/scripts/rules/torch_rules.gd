class_name TorchRules
extends RefCounted

## 들고 다니는 광원의 표시 규칙. 켜기는 왼손에 장착하는 것이고 끄기는 해제다(새 동사가 없다).
##
## 서버는 광원인 소지품에 `light {radius, left, total}` 을, 켠 사람의 `player_state.player` 에 `light {…, left}` 를 싣는다.
## `left` 는 보낸 때의 남은 초라 켠 것은 받은 뒤 지난 시간만큼 여기서 줄여 보인다.

const LOW := "light.low"
const LOW_LAST := "light.low.last"
const OUT := "light.out"
const OUT_MORE := "light.out.more"
const EVENT_PREFIX := "light."


static func is_light(item: Dictionary) -> bool:
	return item.get("light") is Dictionary


## 타다 남은 광원인가
static func is_used(item: Dictionary) -> bool:
	var light := Protocol.as_dict(item.get("light"))
	return Protocol.as_int(light.get("left")) < Protocol.as_int(light.get("total"))


## 지금 켜 둔 광원의 id. 없으면 빈 문자열
static func lit_id(state: GameStateStore) -> String:
	if not (state.player.get("light") is Dictionary):
		return ""
	for value: Variant in Protocol.as_array(state.inventory.get("items")):
		var item := Protocol.as_dict(value)
		if is_light(item) and Protocol.as_bool(item.get("is_equipped")):
			return Protocol.as_string(item.get("id"))
	return ""


## 켤 광원의 id. 타다 남은 것부터 쓴다. 없으면 빈 문자열
static func spare_id(state: GameStateStore) -> String:
	var best := ""
	var least := 0
	for value: Variant in Protocol.as_array(state.inventory.get("items")):
		var item := Protocol.as_dict(value)
		if not is_light(item) or Protocol.as_bool(item.get("is_equipped")) \
				or Protocol.as_string(item.get("equipment_slot")).is_empty():
			continue
		var left := Protocol.as_int(Protocol.as_dict(item.get("light")).get("left"))
		if best.is_empty() or left < least:
			best = Protocol.as_string(item.get("id"))
			least = left
	return best


## 남은 초. 켠 것은 지금까지 탄 만큼 뺀다. now_ms: `Time.get_ticks_msec`
static func seconds_left(item: Dictionary, state: GameStateStore, now_ms: int) -> int:
	if Protocol.as_string(item.get("id")) != lit_id(state):
		return Protocol.as_int(Protocol.as_dict(item.get("light")).get("left"))
	var left := Protocol.as_int(Protocol.as_dict(state.player.get("light")).get("left"))
	return maxi(0, left - floori((now_ms - state.player_received_ms) / 1000.0))


## 남은 시간 한 줄. 분은 올림이고 1분이 안 되면 그렇다고 쓴다
static func left_text(seconds: int, translator: TranslatorService) -> String:
	if seconds < 60:
		return translator.t("ui.light.left_last")
	return translator.t("ui.light.left", {"minutes": ceili(seconds / 60.0)})


## 소지품 창 동작 버튼의 글. 광원은 장착·해제 대신 켜기·끄기다
static func verb_key(item: Dictionary, verb: String) -> String:
	if is_light(item):
		match verb:
			ActionRules.EQUIP:
				return "ui.light.on"
			ActionRules.UNEQUIP:
				return "ui.light.off"
	return "ui.verb.%s" % verb


## 광원 알림을 화면 문장의 키로 바꾼다: 1분 남음, 가방에 더 있음. 영어 이름은 문장 안에서 소문자다
static func event_message(message: Dictionary) -> Dictionary:
	var key := Protocol.as_string(message.get("key"))
	if not key.begins_with(EVENT_PREFIX):
		return message
	var params := Protocol.as_dict(message.get("params")).duplicate()
	if params.get("name") is Dictionary:
		var name := Protocol.as_dict(params.get("name")).duplicate()
		name["en"] = Protocol.as_string(name.get("en")).to_lower()
		params["name"] = name
	if key == LOW and Protocol.as_int(params.get("minutes")) <= 1:
		key = LOW_LAST
	elif key == OUT and Protocol.as_int(params.get("count")) > 0:
		key = OUT_MORE
	return {"key": key, "params": params}
