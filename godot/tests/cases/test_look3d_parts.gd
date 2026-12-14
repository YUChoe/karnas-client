extends TestCase

## 외형 2단계 3D 부위 고르기(`Look3DParts`, `Look3DFallback`). 자산 목록은 시험용 표를 넣는다.

const MANIFEST := {
	"format": 1, "rev": "test-1", "rig": "rig.glb",
	"anims": {"idle": "Idle_Loop", "walk": "Walk_Loop"},
	"body_regions": {"torso": ["spine_01"], "legs": ["pelvis"]},
	"materials": {},
	"parts": {
		"body_1": {"body_1": ["parts/body_m.glb"]},
		"body_2": {"body_2": ["parts/body_f.glb"]},
		"hair_none": {"body_1": [], "body_2": []},
		"hair_short": {"body_1": ["parts/hair_short.glb"], "body_2": ["parts/hair_short.glb"]},
		"hair_bun": {"body_1": ["parts/hair_bun.glb"], "body_2": ["parts/hair_bun.glb"]},
		"beard_none": {"body_1": [], "body_2": []},
		"torso_tunic": {"covers": ["torso"], "body_1": ["parts/tunic_m.glb"], "body_2": ["parts/tunic_f.glb"]},
		"torso_jerkin": {"covers": ["torso"], "body_1": ["parts/jerkin_m.glb"], "body_2": ["parts/jerkin_f.glb"]},
		"arms_long": {"body_1": ["parts/arms_m.glb"], "body_2": ["parts/arms_f.glb"]},
		"hands_bare": {"body_1": [], "body_2": []},
		"hands_leather": {"body_2": ["parts/bracer_f.glb"]},
		"legs_trousers": {"covers": ["legs"], "body_1": ["parts/legs_m.glb"], "body_2": ["parts/legs_f.glb"]},
		"feet_shoes": {"body_1": ["parts/shoes_m.glb"], "body_2": ["parts/shoes_f.glb"]},
		"feet_boots": {"body_1": ["parts/boots_m.glb"], "body_2": ["parts/boots_f.glb"]},
	},
}


func before_each() -> void:
	Look3DAssets.use_manifest(MANIFEST.duplicate(true))


func _values(spec: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for part: Variant in Protocol.as_array(spec.get("parts")):
		out[Protocol.as_dict(part).get("key")] = Protocol.as_dict(part).get("value")
	return out


func test_있는_모양은_그대로_그린다() -> void:
	var spec := Look3DParts.resolve(LookLayers.figure({"body": "body_2", "hair": "hair_bun", "torso": "torso_jerkin"}))
	var values := _values(spec)
	assert_eq(spec.get("body"), "body_2")
	assert_eq(values.get("hair"), "hair_bun")
	assert_eq(values.get("torso"), "torso_jerkin")
	assert_eq(values.get("feet"), "feet_shoes")


func test_없는_모양은_가까운_모양으로_대신한다() -> void:
	assert_eq(Look3DFallback.resolve("hair", "hair_twin_buns", "body_1"), "hair_bun")
	assert_eq(Look3DFallback.resolve("torso", "torso_mantle", "body_1"), "torso_jerkin")
	assert_eq(Look3DFallback.resolve("torso", "torso_robe", "body_2"), "torso_tunic")
	# 후보가 모두 없으면 카탈로그 기본값
	assert_eq(Look3DFallback.resolve("hair", "hair_mane", "body_1"), "hair_short")
	assert_eq(Look3DFallback.resolve("legs", "legs_long_skirt", "body_2"), "legs_trousers")


func test_한_체형에만_있는_모양은_다른_체형에서_대신한다() -> void:
	assert_eq(Look3DFallback.resolve("hands", "hands_leather", "body_2"), "hands_leather")
	assert_eq(Look3DFallback.resolve("hands", "hands_leather", "body_1"), "hands_bare")


func test_메시_없는_값은_부위를_붙이지_않는다() -> void:
	var spec := Look3DParts.resolve(LookLayers.figure({"hair": "hair_none", "beard": "beard_none"}))
	var values := _values(spec)
	assert_true(not values.has("hair"))
	assert_true(not values.has("beard"))
	assert_true(not values.has("hands"))


func test_옷이_덮는_몸_구역을_모은다() -> void:
	var spec := Look3DParts.resolve(LookLayers.figure({}))
	assert_eq(spec.get("covers"), ["torso", "legs"])


func test_고른_값이_달라도_대신한_모양이_같으면_열쇠가_같다() -> void:
	var a := Look3DParts.resolve(LookLayers.figure({"hair": "hair_bun"}))
	var b := Look3DParts.resolve(LookLayers.figure({"hair": "hair_top_knot"}))
	var c := Look3DParts.resolve(LookLayers.figure({"hair": "hair_short"}))
	assert_eq(a.get("key"), b.get("key"))
	assert_ne(a.get("key"), c.get("key"))
	var d := Look3DParts.resolve(LookLayers.figure({"hair": "hair_bun", "torso_c": "cl_rust"}))
	assert_ne(a.get("key"), d.get("key"), "색이 다르면 다른 열쇠")


## 서버가 합쳐 보내는 맨몸(누더기)과 리넨 상·하의(equip-look design-delta 3.2·3.3). 실제 자산 목록으로 본다
const BARE := {"torso": "torso_torn", "arms": "arms_torn", "hands": "hands_bare", "legs": "legs_torn",
	"feet": "feet_bare", "torso_c": "cl_bone", "legs_c": "cl_umber", "feet_c": "fc_brown"}
const LINEN := {"torso": "torso_shirt", "arms": "arms_long", "torso_c": "cl_linen", "legs": "legs_trousers",
	"legs_c": "cl_tan"}


func test_맨몸_누더기는_대신_모양이고_옷을_입으면_열쇠가_바뀐다() -> void:
	Look3DAssets.use_manifest(Protocol.as_dict(JSON.parse_string(FileAccess.get_file_as_string(Look3DAssets.MANIFEST))))
	var bare := Look3DParts.resolve(LookLayers.figure(BARE))
	var values := _values(bare)
	assert_eq(values.get("torso"), "torso_patched", "해진 상의 3D 모양이 없어 기운 상의")
	assert_eq(values.get("arms"), "arms_short", "해진 소매 → 짧은 소매")
	assert_eq(values.get("legs"), "legs_patched", "해진 하의 → 기운 하의")
	var dressed := BARE.duplicate()
	dressed.merge(LINEN, true)
	var linen := Look3DParts.resolve(LookLayers.figure(dressed))
	assert_eq(_values(linen).get("torso"), "torso_shirt")
	assert_ne(Look3DBaker.key_of(Look3DBaker.ROOM, bare), Look3DBaker.key_of(Look3DBaker.ROOM, linen), "옷을 갈아입으면 다시 굽는다")


func test_장비가_덮는_부위는_장비_대신_모양을_장비_색으로() -> void:
	var figure := LookLayers.figure({"torso": "torso_tunic"}, {"chest": LookLayers.METAL})
	var spec := Look3DParts.resolve(figure)
	for part: Variant in Protocol.as_array(spec.get("parts")):
		var item := Protocol.as_dict(part)
		if item.get("key") == "torso":
			assert_eq(item.get("value"), "torso_jerkin", "torso_padded → jerkin")
			assert_eq(item.get("colour"), LookLayers.GEAR_COLOURS[LookLayers.METAL])


func test_색조_스킨은_옷_부위_색에_섞인다() -> void:
	var plain := Look3DParts.resolve(LookLayers.figure({}))
	var tinted := Look3DParts.resolve(LookLayers.figure({}, {}, Color.RED))
	assert_ne(plain.get("key"), tinted.get("key"))
	var plain_palette := Protocol.as_dict(plain.get("palette"))
	var tinted_palette := Protocol.as_dict(tinted.get("palette"))
	assert_eq(plain_palette["skin"], tinted_palette["skin"], "피부는 섞지 않는다")
	assert_ne(plain_palette["torso"], tinted_palette["torso"])


func test_색_자리() -> void:
	var spec := Look3DParts.resolve(LookLayers.figure({"feet_c": "fc_black"}))
	var palette := Protocol.as_dict(spec.get("palette"))
	var part := {"colour": Color.RED}
	assert_eq(Look3DCharacter.colour_of("slot", spec, part), Color.RED)
	assert_eq(Look3DCharacter.colour_of("feet", spec, part), palette["feet"], "가죽 띠가 신발 색을 따른다")
	assert_eq(Look3DCharacter.colour_of("#8a8580", spec, part), Color("8a8580"))
	assert_eq(Look3DCharacter.colour_of("none", spec, part).a, 0.0, "텍스처 그대로")
	assert_eq(Look3DCharacter.colour_of("slot", spec, {}).a, 0.0, "색 자리가 없는 부위")


func test_자산이_없거나_형식이_다르면_빈_결과() -> void:
	Look3DAssets.use_manifest({"format": 2, "rig": "rig.glb", "anims": {"idle": "a", "walk": "b"}, "parts": {"body_1": {}}})
	assert_true(not Look3DAssets.available())
	assert_eq(Look3DParts.resolve(LookLayers.figure({})), {})


func test_없는_동작_역할은_idle_로() -> void:
	assert_eq(Look3DAssets.anim_name("walk"), "Walk_Loop")
	assert_eq(Look3DAssets.anim_name("death"), "Idle_Loop")
	assert_true(not Look3DAssets.has_anim("death"))
