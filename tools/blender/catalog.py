"""카탈로그 모양 값 → 만드는 법(무료 판 부위, 스크립트 변형). 형식은 stage2-impl/asset-format.md 1판.

OUTPUTS: 내보낼 glb 이름 → (만드는 함수, 인자). 함수는 lib.parts.Context 를 받아 메시 객체 목록을 돌려준다.
VALUES: 카탈로그 값 id → {"covers": [...], "body_1": [glb 이름], "body_2": [...]}. 여기 없는 값은
manifest 에 넣지 않는다(클라이언트가 가까운 모양으로 대신 그린다).
"""

import variants_hair
from lib import ops
from lib.parts import HAIR, MAT, MCO, UBC, load

MAT_FEET = {**MAT, "MI_Peasant": "M_Peasant_Feet", "MI_Ranger": "M_Ranger_Feet"}
MAT_BRACER = {**MAT, "MI_Ranger": "M_Leather"}

# manifest body_regions(클라이언트 셰이더가 옷이 덮는 몸 점을 버린다)
BODY_REGIONS = {
    "torso": ["spine_01", "spine_02", "spine_03", "clavicle_l", "clavicle_r"],
    "arms": ["upperarm_l", "upperarm_r", "lowerarm_l", "lowerarm_r"],
    "hands": ["hand_l", "hand_r"],
    "legs": ["pelvis", "thigh_l", "thigh_r"],
    "feet": ["calf_l", "calf_r", "foot_l", "foot_r", "ball_l", "ball_r"],
}
# 모든 상의·하의 값이 덮는 구역. 몸 메시에서 아예 지운다(셰이더가 늘 버리는 점이라 보이는 결과는 같다)
ALWAYS_COVERED = BODY_REGIONS["torso"] + BODY_REGIONS["legs"]

SEX = {"m": "Male", "f": "Female"}
BODY_MESH = {"m": "SuperHero_Male", "f": "Superhero_Female"}

# 인물 하나(몸 + 부위 7) 약 6천 삼각형 안에 들게 부위마다 나눈 몫
BUDGET = {
    "body": 1900, "eyes": 160, "brows": 120, "hair_small": 320, "hair": 480, "hair_big": 900,
    "beard": 360, "torso": 900, "arms": 700, "bracer": 300, "legs": 560, "feet": 420, "boots": 520,
}


def piece(ctx, rel, meshes, budget, materials=MAT):
    """gltf 하나의 메시들. 삼각형 몫은 메시마다 지금 크기에 비례해 나눈다."""
    objs = load(ctx, rel, meshes, materials)
    total = sum(ops.tris(o) for o in objs)
    for o in objs:
        ops.decimate(o, max(16, round(budget * ops.tris(o) / total)))
    return objs


def body(ctx, sex):
    rel = UBC + f"Superhero_{SEX[sex]}_FullBody.gltf"
    skin = load(ctx, rel, [BODY_MESH[sex]], MAT)[0]
    dom = ops.dominant_bones(skin)
    ops.delete_faces(skin, lambda vs: all(dom[v] in ALWAYS_COVERED for v in vs))
    ops.decimate(skin, BUDGET["body"])
    return [skin] + piece(ctx, rel, ["Eyes"], BUDGET["eyes"]) + piece(ctx, rel, ["Eyebrows"], BUDGET["brows"])


def hair(ctx, name, budget):
    return piece(ctx, HAIR + name + ".gltf", [name], BUDGET[budget])


def outfit(ctx, sex, outfit, kind, budget, materials=MAT, meshes=None, file=None):
    name = file or f"{SEX[sex]}_{outfit}_{kind}"
    return piece(ctx, MCO + name + ".gltf", meshes or [name], BUDGET[budget], materials)


def peasant_sleeves(ctx, sex):
    """긴 소매: 여 Peasant 팔에서 장갑(손이 주인인 면)을 지우고, 남 체형이면 남 몸 팔 겉면 밖으로 맞춘다."""
    o = load(ctx, MCO + "Female_Peasant_Arms.gltf", ["Female_Peasant_Arms"], MAT)[0]
    dom = ops.dominant_bones(o)
    ops.delete_faces(o, lambda vs: all(dom[v].startswith("hand_") for v in vs))
    if sex == "m":
        body = load(ctx, UBC + "Superhero_Male_FullBody.gltf", [BODY_MESH["m"]], MAT)[0]
        ops.fit_outside(o, body, bones=set(BODY_REGIONS["arms"]))
        ops.remove([body])
    ops.decimate(o, BUDGET["arms"])
    return [o]


OUTPUTS = {
    "body_1": (body, "m"), "body_2": (body, "f"),
    "hair_buzz_m": (hair, "Hair_Buzzed", "hair_small"), "hair_buzz_f": (hair, "Hair_BuzzedFemale", "hair_small"),
    "hair_short": (hair, "Hair_SimpleParted", "hair"),
    # Buns 는 양쪽에 틀어 올린 모양이라 hair_twin_buns 다. hair_bun(한 쪽)은 스크립트 변형
    "hair_twin_buns": (hair, "Hair_Buns", "hair_big"),
    "hair_long": (hair, "Hair_Long", "hair_big"),
    "beard_full": (hair, "Hair_Beard", "beard"),
}
for _s in "mf":
    OUTPUTS[f"torso_tunic_{_s}"] = (outfit, _s, "Peasant", "Body", "torso")
    OUTPUTS[f"torso_jerkin_{_s}"] = (outfit, _s, "Ranger", "Body", "torso", MAT,
                                     [f"{SEX[_s]}_Ranger_Body", f"{SEX[_s]}_Ranger_Body_Belt_1",
                                      f"{SEX[_s]}_Ranger_Body_Belt_2"])
    OUTPUTS[f"arms_long_{_s}"] = (peasant_sleeves, _s)
    OUTPUTS[f"arms_cuffed_{_s}"] = (outfit, _s, "Ranger", "Arms", "arms", MAT, [f"{SEX[_s]}_Ranger_Arms"])
    OUTPUTS[f"legs_trousers_{_s}"] = (outfit, _s, "Peasant", "Legs", "legs")
    OUTPUTS[f"legs_reinforced_{_s}"] = (outfit, _s, "Ranger", "Legs", "legs")
    OUTPUTS[f"feet_shoes_{_s}"] = (outfit, _s, "Peasant", "Feet", "feet", MAT_FEET)
for _value, _fn in variants_hair.HAIR_VARIANTS.items():
    for _s in "mf":
        OUTPUTS[f"{_value}_{_s}"] = (_fn, _s)
for _value, _fn in variants_hair.BEARD_VARIANTS.items():
    OUTPUTS[_value] = (_fn,)
OUTPUTS["feet_boots_m"] = (outfit, "m", "Ranger", "Feet", "boots", MAT_FEET, None, "Male_Ranger_Feet_Boots")
OUTPUTS["feet_boots_f"] = (outfit, "f", "Ranger", "Feet", "boots", MAT_FEET)
OUTPUTS["arms_rolled_m"] = (outfit, "m", "Peasant", "Arms", "arms")
OUTPUTS["hands_leather_f"] = (outfit, "f", "Ranger", "Arms", "bracer", MAT_BRACER, ["Female_Ranger_Arms_Bracer"])


def _both(stem, covers=None):
    entry = {"body_1": [f"{stem}_m"], "body_2": [f"{stem}_f"]}
    if covers:
        entry["covers"] = covers
    return entry


def _shared(stem, covers=None):
    entry = {"body_1": [stem], "body_2": [stem]}
    if covers:
        entry["covers"] = covers
    return entry


EMPTY = {"body_1": [], "body_2": []}

VALUES = {
    "body_1": {"body_1": ["body_1"]},
    "body_2": {"body_2": ["body_2"]},
    "hair_none": EMPTY,
    "hair_buzz": {"body_1": ["hair_buzz_m"], "body_2": ["hair_buzz_f"]},
    "hair_short": _shared("hair_short"),
    "hair_twin_buns": _shared("hair_twin_buns"),
    "hair_long": _shared("hair_long"),
    "beard_none": EMPTY,
    "beard_full": _shared("beard_full"),
    **{v: _shared(v) for v in variants_hair.BEARD_VARIANTS},
    **{v: _both(v) for v in variants_hair.HAIR_VARIANTS},
    "torso_tunic": _both("torso_tunic", ["torso"]),
    "torso_jerkin": _both("torso_jerkin", ["torso"]),
    "arms_long": _both("arms_long", ["arms"]),
    "arms_rolled": {"covers": ["arms", "hands"], "body_1": ["arms_rolled_m"]},
    "arms_cuffed": _both("arms_cuffed", ["arms", "hands"]),
    "arms_bare": EMPTY,
    "hands_bare": EMPTY,
    "hands_leather": {"body_2": ["hands_leather_f"]},
    "legs_trousers": _both("legs_trousers", ["legs"]),
    "legs_reinforced": _both("legs_reinforced", ["legs"]),
    "feet_bare": EMPTY,
    "feet_shoes": _both("feet_shoes", ["feet"]),
    "feet_boots": _both("feet_boots", ["feet"]),
}

# 아직 모양이 없는 값을 검수 장면·대응표에서 무엇으로 대신 보일지(제안). 클라이언트의 실제 대신 그리기 표는
# scripts/look3d/look3d_fallback.gd 한 곳이다. 여기 값이 VALUES 에 생기면 그 값을 쓴다.
STAND_IN = {
    "hair_crop": "hair_buzz", "hair_side_part": "hair_short", "hair_swept": "hair_short",
    "hair_messy": "hair_short", "hair_curls": "hair_short", "hair_bob": "hair_long", "hair_shoulder": "hair_long",
    "hair_long_straight": "hair_long", "hair_tail": "hair_long", "hair_low_tail": "hair_long",
    "hair_top_knot": "hair_bun", "hair_bun": "hair_twin_buns", "hair_braid": "hair_long",
    "hair_twin_braids": "hair_long", "hair_crown_braid": "hair_bun", "hair_side_shave": "hair_crop",
    "hair_tonsure": "hair_crop", "hair_mane": "hair_long", "hair_windswept": "hair_swept",
    "beard_stubble": "beard_short", "beard_moustache": "beard_full", "beard_goatee": "beard_full",
    "beard_chinstrap": "beard_full", "beard_short": "beard_full", "beard_long": "beard_full",
    "beard_braided": "beard_full", "beard_sideburns": "beard_chinstrap",
    "torso_shirt": "torso_tunic", "torso_vest": "torso_jerkin", "torso_short_coat": "torso_jerkin",
    "torso_robe": "torso_tunic", "torso_wrap": "torso_tunic", "torso_laced": "torso_jerkin",
    "torso_patched": "torso_tunic", "torso_torn": "torso_patched", "torso_padded": "torso_jerkin",
    "torso_mantle": "torso_jerkin",
    "arms_short": "arms_long", "arms_rolled": "arms_short", "arms_puffed": "arms_long",
    "arms_wrapped": "arms_cuffed", "arms_torn": "arms_short",
    "hands_wraps": "hands_bare", "hands_leather": "hands_bare",
    "legs_shorts": "legs_trousers", "legs_wrapped": "legs_trousers", "legs_patched": "legs_trousers",
    "legs_torn": "legs_patched", "legs_wide": "legs_trousers", "legs_short_skirt": "legs_trousers",
    "legs_long_skirt": "legs_trousers", "legs_split_skirt": "legs_trousers", "legs_pleated_skirt": "legs_trousers",
    "legs_robe": "legs_trousers",
    "feet_wraps": "feet_shoes",
}


def resolve(value: str, body: str) -> tuple[str, list[str]] | None:
    """(실제로 그리는 값, glb 이름 목록). 대신 그리기를 따라간다."""
    seen = []
    while value not in seen:
        seen.append(value)
        entry = VALUES.get(value)
        if entry is not None and body in entry:
            return value, entry[body]
        value = STAND_IN.get(value, "")
        if not value:
            return None
    return None
