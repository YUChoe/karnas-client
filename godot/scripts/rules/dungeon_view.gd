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
