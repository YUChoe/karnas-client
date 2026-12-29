class_name ItemIcons
extends RefCounted

## 아이템 그림 열쇠(`object/<template_id>`) → 아이콘 번호(`IconSheet`) 대응표.
##
## 서버가 보내는 `sprite` 가 키다(`docs/protocol/entities.md` "그림 열쇠"). 아이템 정의에 `icon` 이
## 있으면 서버가 엔티티에 실어 보내고 이 표보다 먼저 쓴다(`number_of_item`).
## 어울리는 아이콘이 없는 템플릿은 종류별 기본 아이콘으로 떨어진다(`DEFAULT_KINDS`).
## 방 안에 놓이는 고정 사물(우물·게시판 등)은 소지품에 들어가지 않고 방 사물 그림이 맞으므로
## 아이콘이 없다(`KIND_NONE`). 어느 표에도 없는 키는 아이콘이 없고 호출하는 쪽이 지금 그리기로
## 둔다. 번호는 `icons-index.md`(item 113)의 1~284 이며 후보가 여럿이면 첫 후보다.
## 시트에 없어 이 프로젝트가 그린 아이콘(`OWN`, `IconSheet.EXTRAS`)은 서버 정의의 `icon`(대신 고른
## 시트 칸)보다 먼저 쓴다.

const PREFIX := "object/"

const KIND_WEAPON := "weapon"
const KIND_ARMOR := "armor"
const KIND_FOOD := "food"
const KIND_MATERIAL := "material"
const KIND_MISC := "misc"
## 고정 사물. 아이콘을 그리지 않는다
const KIND_NONE := "none"

## 종류별 기본 아이콘: 장검, 철 갑옷, 빵, 통나무, 가죽 주머니
const KIND_ICONS := {
	KIND_WEAPON: 50, KIND_ARMOR: 81, KIND_FOOD: 196, KIND_MATERIAL: 229, KIND_MISC: 102,
}

## 시체 컨테이너의 해골·뼈 아이콘
const CORPSE_ICON := 1

## 이 프로젝트가 그린 시트 밖 아이콘. 서버 `icon` 보다 앞선다(시체 셋은 시트 칸이지만 같은 까닭으로 둔다)
const OWN := {
	# 죽은 쥐(item 184). 서버 정의는 시트에 쥐가 없어 237(가죽)을 대신 싣는다
	"object/dead_rat": IconSheet.DEAD_RAT,
	# 리넨 상의·하의(item 271). 시트의 옷 가운데 리넨색이 없어 86·87 칸의 색을 바꾼 그림이다
	"object/tutorial_linen_shirt": IconSheet.LINEN_SHIRT,
	"object/tutorial_linen_trousers": IconSheet.LINEN_TROUSERS,
	# 바깥 소굴 몹의 들 수 있는 시체(mob-lairs 6.4). 그림이 따로 없어 시체 컨테이너(`object/corpse`)의 해골·뼈를
	# 쓴다. 서버 정의가 다른 `icon` 을 실어도 시체로 보이게 여기 둔다. 바닥에도 이 아이콘을 그린다(`ObjectArt.LOOSE` 밖)
	"object/dead_feral_dog": CORPSE_ICON,
	"object/dead_kobold": CORPSE_ICON,
	"object/dead_wild_boar": CORPSE_ICON,
}

const CELLS := {
	"object/alliance_pact_page": 178,
	"object/ash_knights_oath": 178,
	"object/ash_knights_proclamation": 178,
	"object/backpack": 119,
	"object/bandage": 118,
	"object/barley_porridge": 213,
	"object/blue_glass_ring": 98,
	"object/brass_ring": 97,
	"object/bread": 196,
	"object/burrow_map_scrap": 179,
	"object/chain_shirt": 82,
	"object/cheap_ale": 213,
	"object/cloth_foot_wraps": 95,
	"object/club": 62,
	"object/empty_bottle": 246,
	"object/essence_of_life": 117,
	"object/expedition_banner_scrap": 236,
	"object/fish_stew": 203,
	"object/forest_mushroom": 195,
	"object/forgotten_scripture": 173,
	"object/goblin_claw": 238,
	# 고블린 굴 보상(item 193): 갈고리칼, 매듭 끈 부적, 숯 굴 그림, 굴 누더기
	"object/goblin_hook_knife": 55,
	"object/knotted_cord_charm": 101,
	"object/charcoal_burrow_sketch": 179,
	"object/warren_rags": 95,
	# 고블린 굴 바닥의 찢긴 장부 쪽(고정 읽을거리). 소문 쪽지와 같은 종이 아이콘이다
	"object/goblin_ledger_page": 178,
	"object/guard_halberd": 59,
	"object/guard_heavy_sword": 50,
	"object/guard_sword": 53,
	"object/guide_walking_stick": 72,
	"object/hard_cheese": 206,
	"object/health_potion": 103,
	"object/heavy_coat": 91,
	"object/iron_cap": 78,
	"object/iron_greaves": 96,
	# 코볼드 굴 보상(item 173 C5): 반짝이는 조각, 부싯돌 부적, 곡괭이
	"object/kobold_flint_charm": 135,
	"object/kobold_pick": 121,
	"object/kobold_trinket": 165,
	"object/leather_belt": 92,
	"object/leather_boots": 95,
	"object/leather_breeches": 87,
	"object/leather_cap": 79,
	"object/leather_cloak": 91,
	"object/leather_gloves": 93,
	"object/leather_jerkin": 83,
	"object/merchant_journal": 171,
	"object/oak_branch": 229,
	"object/personal_letter": 176,
	"object/prayer_beads": 100,
	"object/quilted_trousers": 87,
	"object/quilted_tunic": 85,
	"object/refugee_register": 175,
	"object/relocation_order": 178,
	"object/roast_turnip": 189,
	"object/rope": 132,
	"object/royal_chronicle_fragment": 178,
	"object/rumour_note": 178,
	# 소탕대 게시문(고정 읽을거리). 수레 옆판에 붙은 종이라 소문 쪽지와 같은 종이 아이콘이다
	"object/clearing_party_notice": 178,
	"object/rusty_dagger": 55,
	"object/rusty_sword": 49,
	"object/seamless_shard": 231,
	"object/silver_coin": 160,
	# 시체(서버 game/death/corpse.py). 해골과 뼈
	"object/corpse": CORPSE_ICON,
	"object/smoked_herring": 203,
	"object/smooth_stone": 230,
	"object/soldiers_ring": 97,
	"object/stamina_potion": 106,
	"object/tooth_cord": 101,
	"object/torch": 129,
	"object/tutorial_club": 62,
	"object/warden_ring": 98,
	"object/wild_berries": 188,
	"object/wool_mittens": 93,
}

## 어울리는 아이콘이 없는 템플릿의 종류
const DEFAULT_KINDS := {
	"object/cloth_hood": KIND_ARMOR,
	"object/cloth_shoulder_wrap": KIND_ARMOR,
	"object/leather_shoulder_guard": KIND_ARMOR,
	"object/guard_spear": KIND_WEAPON,
	"object/oats": KIND_FOOD,
	"object/hay_bale": KIND_MATERIAL,
	"object/horse_brush": KIND_MISC,
	"object/horseshoe": KIND_MISC,
	"object/leather_bridle": KIND_MISC,
	"object/saddle": KIND_MISC,
	"object/lurker_tag": KIND_MISC,
	"object/wildflower_crown": KIND_MISC,
	"object/armory_rack": KIND_NONE,
	"object/bridge_rules_board": KIND_NONE,
	"object/common_well": KIND_NONE,
	"object/ration_board": KIND_NONE,
	"object/straw_bedding": KIND_NONE,
	"object/training_dummy": KIND_NONE,
	"object/worn_epitaph": KIND_NONE,
	"object/village_notice_board": KIND_NONE,
	"object/mossy_stone_table": KIND_NONE,
	"object/hunting_ledger": KIND_NONE,
	"object/small_box": KIND_NONE,
	# 코볼드 굴 고정 사물(item 173). 방 사물 그림으로 그린다(`ObjectArt`)
	"object/alva_offering_table": KIND_NONE,
	"object/cave_mushroom_pillar": KIND_NONE,
	"object/dawn_shaft": KIND_NONE,
	"object/kobold_bone_pile": KIND_NONE,
	"object/kobold_cache": KIND_NONE,
	"object/kobold_claw_marks": KIND_NONE,
	"object/kobold_snare": KIND_NONE,
	# 고블린 굴 고정 사물(item 193)
	"object/goblin_snare": KIND_NONE,
	"object/goblin_bundle": KIND_NONE,
	"object/goblin_knotted_post": KIND_NONE,
	"object/goblin_bone_midden": KIND_NONE,
	"object/goblin_red_cloth": KIND_NONE,
	"object/goblin_boss_seat": KIND_NONE,
}

## HUD 상태 아이콘 번호: 하트, 폐, 모닥불, 배낭. 휴식은 잠(8)이 32px 에서 빗금처럼 보여 모닥불이다
const STATUS_HP_LOW := 12
const STATUS_STAMINA_LOW := 13
const STATUS_RESTING := 42
const STATUS_OVERWEIGHT := 119


## 그림 열쇠의 아이콘 번호. 아이콘이 없으면 0.
static func number_of(key: String) -> int:
	if OWN.has(key):
		return Protocol.as_int(OWN[key])
	if CELLS.has(key):
		return Protocol.as_int(CELLS[key])
	var kind := Protocol.as_string(DEFAULT_KINDS.get(key))
	return Protocol.as_int(KIND_ICONS.get(kind))


## 아이템(엔티티)의 그림 열쇠. `sprite` 가 없는 옛 서버는 `template_id` 로 만든다.
static func key_of(item: Dictionary) -> String:
	var sprite := Protocol.as_string(item.get("sprite"))
	if sprite.begins_with(PREFIX):
		return sprite
	var template := Protocol.as_string(item.get("template_id"))
	return PREFIX + template if not template.is_empty() else ""


## 아이템(엔티티)의 아이콘 번호. 이 프로젝트가 그린 아이콘(`OWN`)이 먼저다. 그다음 서버가 정의의
## `icon`(1~284, 클라이언트 9)을 보내면 그 값을 쓰고, 없거나 범위 밖이면 그림 열쇠로 고정 표를 찾는다
## (`docs/protocol/entities.md` `icon`).
static func number_of_item(item: Dictionary) -> int:
	var key := key_of(item)
	if OWN.has(key):
		return number_of(key)
	var icon := Protocol.as_int(item.get("icon"))
	if icon >= 1 and icon <= IconSheet.count():
		return icon
	return number_of(key)


## 상점·매입 대화 줄(`npc.shop.item_*`, `sell_item`)의 아이콘 번호. 서버가 `text.params.sprite`
## 에 아이템 그림 열쇠를 싣는다. 없거나 표에 없으면 0(글자만).
static func number_of_text(text: Variant) -> int:
	var params := Protocol.as_dict(Protocol.as_dict(text).get("params"))
	var sprite := Protocol.as_string(params.get("sprite"))
	return number_of(sprite) if sprite.begins_with(PREFIX) else 0


## 목록(소지품·장비·컨테이너)에 달 아이콘 칸. 아이콘이 없으면 같은 크기의 빈 칸이다.
static func list_icon(item: Dictionary, edge: int = IconSheet.CELL) -> TextureRect:
	return IconSheet.make_rect(number_of_item(item), edge)
