class_name EntityGroups
extends RefCounted

## 방 엔티티의 묶음 분류. 목록과 아이소 화면이 같은 규칙을 쓴다.
##
## 분류는 서버가 계산한 `disposition` 을 따른다. 클라이언트가 판정하지 않는다.

const OBJECTS := "objects"
const ENEMIES := "enemies"
const ANIMALS := "animals"
const PLAYERS := "players"
const PEOPLE := "people"


static func zone_of(entity: Dictionary) -> String:
	match Protocol.as_string(entity.get("kind")):
		ActionRules.KIND_OBJECT:
			return OBJECTS
		ActionRules.KIND_PLAYER:
			return PLAYERS
		ActionRules.KIND_MONSTER:
			match Protocol.as_string(entity.get("disposition")):
				"hostile":
					return ENEMIES
				"neutral":
					return ANIMALS
	return PEOPLE


## 자신을 나타내는 엔티티. 플레이어 정보가 없으면 빈 Dictionary.
##
## 서버는 방 엔티티에 관찰자 자신을 담지 않는다. 그래도 화면에는 보여야 한다.
## 방에 누가 있는지 세는 자리이므로 자기가 빠지면 수가 맞지 않는다.
static func self_entity(player: Dictionary) -> Dictionary:
	var my_id := Protocol.as_string(player.get("id"))
	if my_id.is_empty():
		return {}
	# 이름 값은 문자열이거나, 이름을 정하기 전이면 번역 메시지다(계약 entities.md "이름 값")
	var value: Variant = player.get("display_name")
	var name: Variant = value
	if not (value is Dictionary):
		var display_name := Protocol.as_string(value, "?")
		name = {"en": display_name, "ko": display_name}
	var me := {
		"id": my_id,
		"kind": ActionRules.KIND_PLAYER,
		"is_me": true,
		"resting": Protocol.as_bool(player.get("resting")),
		"name": name,
	}
	# 외형(spec.client.char-appearance). 외형 적재 전 서버면 없다
	if player.get("look") is Dictionary:
		me["look"] = player.get("look")
	# 장비 재질 겉모습(equip-look). 비었으면 서버가 생략한다
	if player.get("gear_look") is Dictionary:
		me["gear_look"] = player.get("gear_look")
	# 고른 그린 초상화. 고르지 않았으면 없다
	if player.get("portrait") is String:
		me["portrait"] = player.get("portrait")
	# 장착한 색조 스킨(`GameStateStore` 가 `skin_state` 에서 옮긴다)
	if player.get("appearance") is Dictionary:
		me["appearance"] = player.get("appearance")
	# 들고 있는 광원. 없으면 null 이거나 필드가 없다
	if player.get("light") is Dictionary:
		me["light"] = player.get("light")
	return me


## 목록 순서로 나눈다. {"creatures": Array, "objects": Array}
##
## 제목이 없으므로 자리가 흔들리면 다시 누르기 어렵다. 생물은 사람 → 동물 → 적 →
## 나 → 다른 플레이어 순으로 고정한다.
static func list_order(entities: Dictionary, player: Dictionary) -> Dictionary:
	var groups: Dictionary = {PEOPLE: [], ANIMALS: [], ENEMIES: [], PLAYERS: [], OBJECTS: []}
	for entity_id: Variant in entities:
		var entity: Dictionary = Protocol.as_dict(entities[entity_id])
		var group: Array = groups[zone_of(entity)]
		group.append(entity)

	var creatures: Array = []
	creatures.append_array(groups[PEOPLE])
	creatures.append_array(groups[ANIMALS])
	creatures.append_array(groups[ENEMIES])
	var me := self_entity(player)
	if not me.is_empty():
		creatures.append(me)
	creatures.append_array(groups[PLAYERS])
	return {"creatures": creatures, "objects": groups[OBJECTS]}
