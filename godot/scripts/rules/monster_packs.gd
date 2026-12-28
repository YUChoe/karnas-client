class_name MonsterPacks
extends RefCounted

## 몹 무리(서버 docs/protocol/entities.md `pack_id`·`pack_leader`·`pack_size`)의 "×N" 과 승리 줄.
##
## 이름 옆 수는 클라이언트가 센다. 서버의 `pack_size` 는 `room_info` 에만 실려 한 마리가 쓰러지거나 방을
## 나가거나 들어온 뒤(`entity_leave`·`entity_enter`·`entity_update`)에는 맞지 않는다. 그래서 방 사본에서
## 같은 `pack_id` 의 살아 있는 몬스터를 세어, 둘 이상이면 한 마리에만 `COUNT_KEY` 를 단다. 다는 몹은
## 살아 있는 우두머리(`pack_leader`), 우두머리가 없으면(쓰러졌거나 다른 방) 방 사본 순서로 첫 구성원이다
## (서버가 `pack_size` 를 다는 몹과 같다).
## 방 화면 이름표, 목록 창 버튼, 대상 팝오버가 같은 값(`suffixed`)을 쓴다.

## 방 사본 엔티티에 클라이언트가 다는 무리 수(서버 필드가 아니다)
const COUNT_KEY := "pack_count"
const VICTORY := "combat.victory"
## 쓰러뜨린 몹이 여럿이고 이름이 섞였을 때(`{monster}` 첫째, `{count}` 나머지 수)
const VICTORY_MANY := "combat.victory.many"
## 쓰러뜨린 몹이 모두 같은 이름일 때(`{count}` 전체 수)
const VICTORY_PACK := "combat.victory.pack"


## 방 사본(id → 엔티티)의 무리 수를 다시 단다. 혼자이거나 한 마리만 남은 무리는 떼어 낸다.
static func annotate(entities: Dictionary) -> void:
	var members: Dictionary = {}
	for id: Variant in entities:
		var entity := Protocol.as_dict(entities[id])
		entity.erase(COUNT_KEY)
		var pack := Protocol.as_string(entity.get("pack_id"))
		if pack.is_empty() or not _alive_monster(entity):
			continue
		var list: Array = members.get(pack, [])
		list.append(entity)
		members[pack] = list
	for pack: Variant in members:
		var list: Array = members[pack]
		if list.size() >= 2:
			_bearer(list)[COUNT_KEY] = list.size()


## 이름에 무리 수를 붙인다. 수가 없으면 그대로다.
static func suffixed(label: String, entity: Dictionary) -> String:
	var count := Protocol.as_int(entity.get(COUNT_KEY))
	return "%s ×%d" % [label, count] if count >= 2 else label


## 승리 알림을 쓰러뜨린 수에 맞는 키로 바꾼다. `monsters` 가 없거나 하나면 그대로다.
static func victory_message(message: Dictionary) -> Dictionary:
	if Protocol.as_string(message.get("key")) != VICTORY:
		return message
	var params := Protocol.as_dict(message.get("params"))
	var monsters := Protocol.as_array(params.get("monsters"))
	if monsters.size() < 2:
		return message
	var out := params.duplicate()
	out["monster"] = monsters[0]
	var same := true
	for value: Variant in monsters:
		if JSON.stringify(value) != JSON.stringify(monsters[0]):
			same = false
	out["count"] = monsters.size() if same else monsters.size() - 1
	return {"key": VICTORY_PACK if same else VICTORY_MANY, "params": out}


## 승리 알림인가(바꾼 키 포함).
static func is_victory_key(key: String) -> bool:
	return key == VICTORY or key == VICTORY_MANY or key == VICTORY_PACK


static func _alive_monster(entity: Dictionary) -> bool:
	return (Protocol.as_string(entity.get("kind")) == ActionRules.KIND_MONSTER
		and Protocol.as_bool(entity.get("is_alive"), true))


static func _bearer(list: Array) -> Dictionary:
	var best: Dictionary = {}
	for value: Variant in list:
		var entity := Protocol.as_dict(value)
		if Protocol.as_bool(entity.get("pack_leader")):
			return entity
		if best.is_empty():
			best = entity
	return best
