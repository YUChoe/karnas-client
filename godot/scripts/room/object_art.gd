class_name ObjectArt
extends RefCounted

## 방 고정 사물(아이템 엔티티, 그림 열쇠 `object/<template_id>`) → 방 사물 그림(`KenneyArt` 의 `prop/` 키).
##
## 고정 사물은 소지품 아이콘이 없어(`ItemIcons.KIND_NONE`) 회색 상자로 그려졌다. 이 표의 사물은 방
## 사물 그림으로 깊이 정렬 안에서 그린다(item 173 C5). 서버 레이아웃이 같은 칸에 장식을 함께 놓으면
## (코볼드 굴 조각의 뼈 무더기·꾸러미·새벽빛 기둥 등) 장식이 이미 그 사물을 보여 주므로 따로 그리지
## 않는다(`covered`). 올무는 `trap.armed`(docs/protocol/entities.md `trap`)로 무장·풀림 그림을 가른다.
##
## 들 수 있는 바닥 물건(`LOOSE`, item 184 죽은 쥐)도 같은 방 사물 그림으로 그린다. 고정 사물과 달리
## 장식에 가려지지 않고(`loose`), 한 칸에 여럿이면 바닥 아이콘처럼 쌓아 어긋나게 그린다(`RoomActors`).

const PROPS := {
	"object/dawn_shaft": "prop/dawn_shaft",
	"object/kobold_snare": "prop/kobold_snare",
	"object/alva_offering_table": "prop/alva_table",
	"object/kobold_bone_pile": "prop/bone_pile",
	"object/cave_mushroom_pillar": "prop/mushroom_pillar",
	"object/kobold_cache": "prop/sack",
	"object/kobold_claw_marks": "prop/claw_marks",
	# 고블린 굴(item 193). 올무는 코볼드 올무와 같은 그림이다
	"object/goblin_snare": "prop/kobold_snare",
	"object/goblin_bundle": "prop/sack",
	"object/goblin_knotted_post": "prop/wooden_posts",
	"object/goblin_bone_midden": "prop/bone_pile",
	"object/goblin_red_cloth": "prop/straw_pallet",
	"object/goblin_boss_seat": "prop/straw_pallet",
	# 첫 장 고정 사물(map_fill·northwest_quarter). 게시판·우물·진열대는 3D 모델 팩 그림이다
	"object/training_dummy": "prop/scarecrow",
	"object/common_well": "prop/well",
	"object/ration_board": "prop/notice_board",
	"object/bridge_rules_board": "prop/notice_board",
	"object/village_notice_board": "prop/notice_board",
	"object/armory_rack": "prop/weapon_stand",
	# 돌상. 서버 레이아웃이 같은 칸에 돌상 장식을 두어 지금은 장식이 보여 준다(`covered`)
	"object/mossy_stone_table": "prop/alva_table",
	# 장식에 붙은 사물(`COVER_ONLY`). 장부는 선반의 기록 더미, 게시문은 엎은 수레 옆판에 있다
	"object/hunting_ledger": "prop/records_pile",
	"object/clearing_party_notice": "prop/cart",
}
## 같은 칸에 레이아웃 장식이 있을 때만 그 장식으로 보이는 사물. 장식이 없는 칸이면 자기 그림을 그리지 않고
## 지금 그리기(회색 네모)로 둔다. 장부 하나를 책 진열장으로, 게시문을 수레 하나로 그리면 방에 없는 장식이 생긴다
const COVER_ONLY: Array[String] = ["object/hunting_ledger", "object/clearing_party_notice"]
## 그림이 없어 회색 네모로 두는 고정 사물(`ItemIcons.KIND_NONE`)과 그 이유. 새 고정 사물은 `PROPS` 나 여기 중
## 한 곳에 있어야 한다(`test_fixed_object_art`)
const NO_ART := {
	"object/worn_epitaph": "바닥에 놓인 돌판 그림이 없다. 방 글이 지금 화면의 작은 돌판을 말한다",
	"object/straw_bedding": "바닥에 깐 짚 잠자리 그림이 없다. 깔개·요 그림은 짚으로 보이지 않는다",
}
## 들 수 있는 바닥 물건 → 방 사물 그림. 표에 없는 물건은 소지품 아이콘을 바닥에 그린다
const LOOSE := {
	"object/dead_rat": "prop/dead_rat",
}
## 올무 사물 키(무장·풀림 그림을 가른다)
const SNARES: Array[String] = ["object/kobold_snare", "object/goblin_snare"]
## 발동한 올무(`trap.armed` 가 거짓)
const SNARE_SPRUNG := "prop/kobold_snare_sprung"


## 엔티티의 방 사물 그림 키. 표에 없으면 빈 문자열.
static func sprite_of(entity: Dictionary) -> String:
	var key := ItemIcons.key_of(entity)
	if SNARES.has(key) and not is_armed(entity):
		return SNARE_SPRUNG
	if LOOSE.has(key):
		return Protocol.as_string(LOOSE[key])
	return Protocol.as_string(PROPS.get(key))


## 올무가 무장 상태인가. `trap` 이 없으면(옛 서버) 무장으로 본다.
static func is_armed(entity: Dictionary) -> bool:
	var trap := Protocol.as_dict(entity.get("trap"))
	return Protocol.as_bool(trap.get("armed"), true)


## 그릴 방 그림. {sprite, cell, blocks}(`RoomPainter.draw_prop` 의 사물), 같은 칸에 레이아웃 장식이
## 있으면 {covered: true, cover: 그 장식}, 표에 없으면 빈 사전. `COVER_ONLY` 는 장식이 없으면 빈 사전이다. 들 수 있는 물건은 {sprite, cell, blocks, loose: true}
## 이고 장식에 가려지지 않는다.
static func art_of(entity: Dictionary, cell: Variant, layout: RoomLayout) -> Dictionary:
	var sprite := sprite_of(entity)
	if sprite.is_empty() or not cell is Vector2i:
		return {}
	if LOOSE.has(ItemIcons.key_of(entity)):
		return {"sprite": sprite, "cell": cell, "blocks": false, "loose": true}
	if layout != null:
		for prop: Dictionary in layout.props:
			var layer := Protocol.as_string(KenneyArt.prop_entry(Protocol.as_string(prop.get("sprite"))).get("layer"))
			if prop.get("cell") == cell and layer != KenneyArt.LAYER_FLOOR and layer != KenneyArt.LAYER_WALL:
				return {"covered": true, "cover": prop}
	if COVER_ONLY.has(ItemIcons.key_of(entity)):
		return {}
	return {"sprite": sprite, "cell": cell, "blocks": false}
