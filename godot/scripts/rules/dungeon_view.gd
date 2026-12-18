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
