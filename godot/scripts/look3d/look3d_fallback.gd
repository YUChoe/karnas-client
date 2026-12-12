class_name Look3DFallback
extends RefCounted

## 3D 모양이 아직 없는 외형 값을 가까운 모양으로 대신 그리는 표(owner item 135 결정, design 5.5).
##
## 서버 카탈로그 값은 끄지 않는다. 고른 값은 그대로 저장되고 보내지며, 그리기만 가까운 모양으로 한다.
## 자산 목록(`Look3DAssets`)에 모양이 생기면 이 표를 고치지 않아도 그 모양으로 그린다.
##
## 고르는 순서: 그 값 → 표의 후보를 차례로 → 그 키의 카탈로그 기본값 → 목록에 있는 그 키의 첫 값.
## 체형마다 따로 본다(어떤 모양은 한 체형에만 있다).

## 값 → 가까운 값(앞이 더 가깝다)
const NEAR := {
	"hair_buzz": ["hair_crop", "hair_short"],
	"hair_crop": ["hair_buzz", "hair_short"],
	"hair_short": ["hair_side_part", "hair_crop", "hair_buzz"],
	"hair_side_part": ["hair_short", "hair_swept"],
	"hair_swept": ["hair_side_part", "hair_short"],
	"hair_messy": ["hair_short", "hair_curls"],
	"hair_curls": ["hair_messy", "hair_short"],
	"hair_bob": ["hair_shoulder", "hair_long"],
	"hair_shoulder": ["hair_bob", "hair_long"],
	"hair_long": ["hair_long_straight", "hair_shoulder"],
	"hair_long_straight": ["hair_long", "hair_shoulder"],
	"hair_tail": ["hair_low_tail", "hair_long"],
	"hair_low_tail": ["hair_tail", "hair_long"],
	"hair_bun": ["hair_top_knot", "hair_twin_buns"],
	"hair_top_knot": ["hair_bun"],
	"hair_twin_buns": ["hair_bun"],
	"hair_braid": ["hair_twin_braids", "hair_tail", "hair_long"],
	"hair_twin_braids": ["hair_braid", "hair_long"],
	"hair_crown_braid": ["hair_bun"],
	"hair_side_shave": ["hair_buzz", "hair_short"],
	"hair_tonsure": ["hair_buzz"],
	"hair_mane": ["hair_messy", "hair_long"],
	"hair_windswept": ["hair_swept", "hair_messy", "hair_short"],
	"beard_stubble": ["beard_short", "beard_none"],
	"beard_moustache": ["beard_goatee", "beard_full"],
	"beard_goatee": ["beard_short", "beard_full"],
	"beard_chinstrap": ["beard_short", "beard_full"],
	"beard_short": ["beard_full"],
	"beard_full": ["beard_short", "beard_long"],
	"beard_long": ["beard_full"],
	"beard_braided": ["beard_long", "beard_full"],
	"beard_sideburns": ["beard_chinstrap", "beard_none"],
	"torso_tunic": ["torso_shirt"],
	"torso_shirt": ["torso_tunic"],
	"torso_vest": ["torso_jerkin"],
	"torso_jerkin": ["torso_vest", "torso_padded"],
	"torso_short_coat": ["torso_jerkin"],
	"torso_robe": ["torso_tunic"],
	"torso_wrap": ["torso_tunic"],
	"torso_laced": ["torso_jerkin", "torso_tunic"],
	"torso_patched": ["torso_tunic"],
	"torso_torn": ["torso_patched", "torso_tunic"],
	"torso_padded": ["torso_jerkin"],
	"torso_mantle": ["torso_jerkin"],
	"arms_long": ["arms_cuffed"],
	"arms_short": ["arms_rolled", "arms_bare"],
	"arms_rolled": ["arms_short", "arms_long"],
	"arms_puffed": ["arms_long"],
	"arms_cuffed": ["arms_long"],
	"arms_wrapped": ["arms_cuffed", "arms_long"],
	"arms_torn": ["arms_short", "arms_long"],
	"hands_wraps": ["hands_leather", "hands_bare"],
	"hands_leather": ["hands_wraps", "hands_bare"],
	"legs_trousers": ["legs_patched", "legs_wrapped"],
	"legs_shorts": ["legs_trousers"],
	"legs_wrapped": ["legs_trousers"],
	"legs_patched": ["legs_trousers"],
	"legs_torn": ["legs_patched", "legs_trousers"],
	"legs_reinforced": ["legs_trousers"],
	"legs_wide": ["legs_trousers"],
	"legs_short_skirt": ["legs_pleated_skirt", "legs_long_skirt", "legs_shorts"],
	"legs_long_skirt": ["legs_robe", "legs_pleated_skirt"],
	"legs_split_skirt": ["legs_long_skirt", "legs_wide"],
	"legs_pleated_skirt": ["legs_short_skirt", "legs_long_skirt"],
	"legs_robe": ["legs_long_skirt", "legs_wide"],
	"feet_shoes": ["feet_boots"],
	"feet_boots": ["feet_shoes"],
	"feet_wraps": ["feet_shoes"],
}
## 장비가 덮는 부위(`LookLayers.COVERS` 의 그림 부위) → 장비 메시가 생기기 전 대신 그릴 외형 키와 값.
## 장비 색으로 칠한다(스킨 → 장비 → 외형 순서, 3단계 장비 메시 전까지)
const GEAR := {
	"head": ["hair", "hair_buzz"],
	"torso": ["torso", "torso_padded"],
	"hands": ["hands", "hands_leather"],
	"legs": ["legs", "legs_reinforced"],
	"feet": ["feet", "feet_boots"],
}


## 그릴 값. 그릴 수 있는 것이 없으면 빈 문자열이고 그 부위는 그리지 않는다
static func resolve(key: String, value: String, body: String) -> String:
	if Look3DAssets.has_shape(value, body):
		return value
	for near: Variant in Protocol.as_array(NEAR.get(value)):
		if Look3DAssets.has_shape(Protocol.as_string(near), body):
			return Protocol.as_string(near)
	var fallback := Looks.default_of(key)
	if Look3DAssets.has_shape(fallback, body):
		return fallback
	for id: String in Looks.values(key):
		if Look3DAssets.has_shape(id, body):
			return id
	return ""
