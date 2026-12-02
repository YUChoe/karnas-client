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
	var display_name := Protocol.as_string(player.get("display_name"), "?")
	return {
		"id": my_id,
		"kind": ActionRules.KIND_PLAYER,
		"is_me": true,
		"resting": Protocol.as_bool(player.get("resting")),
		"name": {"en": display_name, "ko": display_name},
	}
