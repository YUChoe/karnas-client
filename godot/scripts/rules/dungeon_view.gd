class_name DungeonView
extends RefCounted

## 던전 인스턴스 표시 규칙(spec.server.instance-dungeon design 9장, R9.9). 서버 계약은
## `docs/protocol/server-to-client.md` "인스턴스 던전" 이다.
##
## "던전 인스턴스" 는 한 번의 입장으로 만든 던전 사본이다. 전투가 벌어지는
## "전투인스턴스"(`combat_<id>`)와 다르다. 던전 인스턴스 안의 전투도 전투인스턴스다.
##
## 서버가 더하는 필드(옛 서버는 보내지 않는다. 없으면 빈 dict 로 본다):
## - `room_info.room.instance`: 던전 인스턴스 방만. `{dungeon_id, name, instance_id, index,
##   total, state, local, expires_in}`. 이때 `room.x`·`room.y` 는 제단 방 좌표로 가려 온다
## - `player_state.player.dungeon`: 같은 요약에서 `local` 을 뺀 것 또는 null
## - `event` 키 `dungeon.*` 는 번역 파일(`dungeon.json`)만으로 로그 줄이 된다
##
## 던전 인스턴스 방은 지도 기억에 쓰지 않는다. 좌표가 제단 방으로 가려 오므로 쓰면 제단
## 방 칸을 던전 방으로 덮는다.

## 서버가 이름(`instance.name`)을 싣지 않았을 때 쓰는 던전 이름 번역 키 접두어
const NAME_PREFIX := "dungeon.name."
## 던전 인스턴스 방의 위치 표기
const POSITION_KEY := "dungeon.position"
## 나가기 동사와 확인을 묻는 거절 키. 나가기는 대상 없이 보내고, 클리어 전이면 서버가
## `dungeon.leave_confirm` 으로 거절한다. 그 문구로 확인 창을 띄운 뒤 `confirm: true` 로
## 다시 보낸다(design 6.1, `DungeonBar`)
const LEAVE_VERB := "dungeon_leave"
const LEAVE_CONFIRM_KEY := "dungeon.leave_confirm"
## 회차 획득물 표시(entities.md `run_loot`)
const RUN_LOOT_KEY := "ui.inventory.run_loot"
## 알림 키(계약 "인스턴스 던전" 알림 표)
const ENTERED_KEY := "dungeon.entered"
const TIER_PREFIX := "dungeon.tier."
const RESUMED_KEY := "dungeon.resumed"
const CLEARED_KEY := "dungeon.cleared"
const FAILED_KEY := "dungeon.failed"
const LEFT_KEY := "dungeon.left"
## 실패 사유별 문구(item 173 C4). 서버 `dungeon.failed` 는 사유와 상관없이 한 문장이라
## 아는 사유(`reason`)면 이 접두어의 키로 바꿔 그린다. 모르는 사유는 서버 문장 그대로다
const FAILED_REASON_PREFIX := "ui.dungeon.failed."
const FAILED_REASONS: Array[String] = [
	"abandon", "timeout", "death", "disconnect_timeout", "server_restart",
]
## 접속이 끊긴 동안 던전 인스턴스가 끝났다(유지 시간 초과·서버 재시작·끊긴 채 사망은 알림이 없다)
const LOST_KEY := "ui.dungeon.failed.lost"
## `room.instance.state`
const STATE_ACTIVE := "active"
const STATE_CLEARED := "cleared"
const STATE_FAILED := "failed"
## 보상 이름을 소지품에서 찾지 못했을 때의 이름 번역 키 접두어(실버·EoL)
const REWARD_NAME_PREFIX := "ui.dungeon.reward_name."


## 방의 던전 인스턴스 정보. 던전 인스턴스 방이 아니거나 옛 서버면 빈 dict.
static func instance_of(room: Dictionary) -> Dictionary:
	return Protocol.as_dict(room.get("instance"))


static func is_instance_room(room: Dictionary) -> bool:
	return not instance_of(room).is_empty()


## 진행 중인 던전 인스턴스 요약(`player.dungeon`). 없거나 null 이면 빈 dict.
static func active_of(player: Dictionary) -> Dictionary:
	return Protocol.as_dict(player.get("dungeon"))


## 요약(`room.instance`·`player.dungeon`)의 던전 이름. 언어별 dict 가 없으면 번역 키 메시지다.
static func name_of(summary: Dictionary) -> Dictionary:
	var name := Protocol.as_dict(summary.get("name"))
	if not name.is_empty():
		return name
	return {"key": NAME_PREFIX + Protocol.as_string(summary.get("dungeon_id")), "params": {}}


## 던전 인스턴스 방의 위치 표기 "코볼드 굴 · 방 2/5". 던전 인스턴스 방이 아니면 빈 dict.
static func position_value(room: Dictionary) -> Dictionary:
	var instance := instance_of(room)
	if instance.is_empty():
		return {}
	return {"key": POSITION_KEY, "params": {
		"name": name_of(instance),
		"index": Protocol.as_int(instance.get("index")),
		"total": Protocol.as_int(instance.get("total")),
	}}


## 요약의 남은 초. 없거나 음수면 0.
static func expires_in(summary: Dictionary) -> int:
	return maxi(0, Protocol.as_int(summary.get("expires_in")))


## 남은 시간 "분:초"(59:05). 최대 수명이 60분이라 시는 쓰지 않는다.
static func clock_text(seconds: int) -> String:
	var left := maxi(0, seconds)
	return "%d:%02d" % [left / 60, left % 60]


## 나가는 빛(새벽빛 기둥 `dawn_shaft`)인가. 엔티티 `dungeon_leave` 가 참이다.
static func is_leave_point(entity: Dictionary) -> bool:
	return Protocol.as_bool(entity.get("dungeon_leave"))


## 나가기 확인을 묻는 거절인가(`dungeon_leave` 의 `WRONG_STATE` `dungeon.leave_confirm`).
static func asks_leave_confirm(payload: Dictionary) -> bool:
	var message := Protocol.as_dict(payload.get("message"))
	return (Protocol.as_string(payload.get("verb")) == LEAVE_VERB
		and Protocol.as_string(message.get("key")) == LEAVE_CONFIRM_KEY)


## 던전 회차 획득물인가. 던전이 실패하면 사라지고 클리어하면 필드가 없어진다.
static func is_run_loot(item: Dictionary) -> bool:
	return Protocol.as_bool(item.get("run_loot"))


## 아이템 정보 줄에 붙일 "굴에서 얻은 것". 회차 획득물이 아니면 빈 문자열.
static func run_loot_text(item: Dictionary, translator: TranslatorService) -> String:
	return translator.t(RUN_LOOT_KEY) if is_run_loot(item) else ""


## 소지품의 회차 획득물 수(스택 수량 합).
static func run_loot_count(items: Array) -> int:
	var count := 0
	for item: Variant in items:
		var row := Protocol.as_dict(item)
		if is_run_loot(row):
			count += Items.stack_count(row)
	return count


## 남의 본인 전용 시체인가(`corpse_owner_id` 가 있고 내 id 가 아니다). 열기 버튼을 숨긴다.
## 내 id 를 모르면 숨기지 않는다. 서버가 `corpse.not_yours` 로 거절한다.
static func is_others_corpse(entity: Dictionary, self_id: String) -> bool:
	var owner := Protocol.as_string(entity.get("corpse_owner_id"))
	return not owner.is_empty() and not self_id.is_empty() and owner != self_id


## 요약의 상태(`active`·`cleared`·`failed`). 옛 서버처럼 없으면 `active` 로 본다.
static func state_of(summary: Dictionary) -> String:
	return Protocol.as_string(summary.get("state"), STATE_ACTIVE)


## 곧 제단 방으로 옮겨지는 상태인가(클리어 또는 실패). 남은 시간이 내보내기까지의 초다.
static func is_closing(summary: Dictionary) -> bool:
	return state_of(summary) in [STATE_CLEARED, STATE_FAILED]


static func message_key(entry: Dictionary) -> String:
	return Protocol.as_string(Protocol.as_dict(entry.get("message")).get("key"))


## 알림 메시지를 화면 문장으로 바꿀 것이 있으면 바꾼다. 아는 사유의 `dungeon.failed` 는
## 사유별 키(`ui.dungeon.failed.<reason>`)가 되고 params 는 그대로다. 그 밖은 받은 그대로다.
static func event_message(message: Dictionary) -> Dictionary:
	if Protocol.as_string(message.get("key")) != FAILED_KEY:
		return message
	var params := Protocol.as_dict(message.get("params"))
	var reason := Protocol.as_string(params.get("reason"))
	if not FAILED_REASONS.has(reason):
		return message
	return {"key": FAILED_REASON_PREFIX + reason, "params": params}


## 실패 알림인가(사유별 키로 바뀐 것도).
static func is_failed_key(key: String) -> bool:
	return key == FAILED_KEY or key.begins_with(FAILED_REASON_PREFIX)


## 클리어 보상 목록(`dungeon.cleared` 의 `rewards`). 수량이 1 이상이고 템플릿 id 가 있는 줄만,
## 받은 순서대로 `{template_id, quantity}` 다. 없으면 빈 배열이다.
static func rewards_of(params: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for value: Variant in Protocol.as_array(params.get("rewards")):
		var row := Protocol.as_dict(value)
		var template_id := Protocol.as_string(row.get("template_id"))
		var quantity := Protocol.as_int(row.get("quantity"))
		if not template_id.is_empty() and quantity > 0:
			out.append({"template_id": template_id, "quantity": quantity})
	return out


## 보상 한 줄을 그릴 아이템. 보상은 이미 소지품에 들어 있으므로(`inventory` 가 먼저 온다) 같은
## 템플릿의 소지품 행을 쓴다. 없으면 템플릿 id 로 그림 열쇠를 만들고 이름은 번역 키
## (`ui.dungeon.reward_name.<template_id>`), 그것도 없으면 템플릿 id 다.
static func reward_item(template_id: String, items: Array, translator: TranslatorService) -> Dictionary:
	for value: Variant in items:
		var item := Protocol.as_dict(value)
		if Protocol.as_string(item.get("template_id")) == template_id:
			return item
	var key := REWARD_NAME_PREFIX + template_id
	var name: Variant = template_id
	if translator != null and translator.has_key(key):
		name = {"key": key, "params": {}}
	return {"template_id": template_id, "name": name}
