class_name LookLayers
extends RefCounted

## 외형 위에 장비와 스킨을 얹어 그릴 모습을 정한다(owner item 135, 서버 design 7장).
##
## 부위마다 스킨 → 장비 → 외형 순서로 보인다. 1단계 스킨은 색조뿐이고 옷 부위(상의·소매·하의)에
## 반씩 섞는다(requirements C3.6). 옷 아이템은 서버가 보이는 모습(`look` 13키)에 이미 합쳐 보낸다.
## 겉모습 `look` 이 없는 장비(투구, 사슬 갑옷 등)는 칸별 재질 겉모습 `gear_look`(칸 → 재질)이다.
## 본인도 다른 플레이어와 같이 서버가 보낸 `look`·`gear_look` 으로 그린다(equip-look C3.9).
##
## | 장비 칸 | 가리는 외형 부위 |
## |---|---|
## | `head` | 머리(투구로 그림). 수염은 남는다 |
## | `chest` | 상의(소매는 남는다) |
## | `left_arm`, `right_arm` | 손목 |
## | `legs` | 하의 |
## | `feet` | 신발 |

const METAL := "metal"
const LEATHER := "leather"
const CLOTH := "cloth"
## 재질 → 1단계 도형 색
const GEAR_COLOURS := {
	METAL: Color("8a8f96"),
	LEATHER: Color("6b4a2e"),
	CLOTH: Color("9c8f74"),
}
## 장비 칸 → 가리는 그림 부위
const COVERS := {
	"head": "head", "chest": "torso", "left_arm": "hands", "right_arm": "hands",
	"legs": "legs", "feet": "feet",
}


## 그릴 모습. 외형 13키(정규화)에 색과 가려진 부위의 장비 색(`gear`: 부위 → Color)을 더한다.
## tint: 색조 스킨의 원래 색(없으면 null).
static func figure(look: Variant, gear_look: Dictionary = {}, tint: Variant = null) -> Dictionary:
	var out := Looks.normalize(look)
	out["skin_rgb"] = Looks.colour_of("skin", out["skin"])
	out["hair_rgb"] = Looks.colour_of("hair_c", out["hair_c"])
	out["torso_rgb"] = Looks.colour_of("torso_c", out["torso_c"])
	out["legs_rgb"] = Looks.colour_of("legs_c", out["legs_c"])
	out["feet_rgb"] = Looks.colour_of("feet_c", out["feet_c"])
	var gear: Dictionary = {}
	for slot: Variant in gear_look:
		var part: String = COVERS.get(Protocol.as_string(slot), "")
		var colour: Variant = GEAR_COLOURS.get(Protocol.as_string(gear_look[slot]))
		if not part.is_empty() and colour is Color:
			gear[part] = colour
	if tint is Color:
		var mix: Color = tint
		var sleeve: Color = out["torso_rgb"]
		out["sleeve_rgb"] = sleeve.lerp(mix, 0.5)
		for part: String in ["torso", "legs"]:
			var base: Color = gear.get(part, out[part + "_rgb"])
			if gear.has(part):
				gear[part] = base.lerp(mix, 0.5)
			else:
				out[part + "_rgb"] = base.lerp(mix, 0.5)
	else:
		out["sleeve_rgb"] = out["torso_rgb"]
	out["gear"] = gear
	return out


## 엔티티의 그릴 모습. `look` 이 없으면 빈 Dictionary 이고 기본 도형으로 그린다.
static func of_entity(entity: Dictionary) -> Dictionary:
	if not (entity.get("look") is Dictionary):
		return {}
	var out := figure(entity.get("look"), Protocol.as_dict(entity.get("gear_look")), Appearance.tint_colour(entity))
	if not RoomLight.held_by(entity).is_empty():
		out["held"] = Look3DTorch.KIND
	return out


## 내 그릴 모습(소지품·상태 창의 초상): `player_state.player` 의 `look`·`gear_look` 과 장착한 색조.
## 외형이 없으면 빈 Dictionary.
## 초상 틀이 좁아 불꽃이 잘리므로 든 횃불은 그리지 않는다
static func self_figure(player: Dictionary) -> Dictionary:
	var out := of_entity(EntityGroups.self_entity(player))
	out.erase("held")
	return out
