"""카탈로그 모양 값 → 만드는 법(무료 판 부위, 스크립트 변형). 형식은 stage2-impl/asset-format.md 1판.

OUTPUTS: 내보낼 glb 이름 → (만드는 함수, 인자). 함수는 lib.parts.Context 를 받아 메시 객체 목록을 돌려준다.
VALUES: 카탈로그 값 id → {"covers": [...], "body_1": [glb 이름], "body_2": [...]}. 여기 없는 값은
manifest 에 넣지 않는다(클라이언트가 가까운 모양으로 대신 그린다).
"""

import variants_cloth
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

# 얼굴 초상의 목·가슴 살갗: 쓰는 뼈, 줄이기 시작하는 높이·다 줄인 높이·아래 끝·옆 끝(m)
BUST_BONES = ("neck_01", "spine_03", "clavicle_l", "clavicle_r")
BUST_NECK_Z, BUST_CHEST_Z, BUST_LOW_Z, BUST_HALF_X = 1.52, 1.43, 1.28, 0.12

SEX = {"m": "Male", "f": "Female"}
BODY_MESH = {"m": "SuperHero_Male", "f": "Superhero_Female"}

# 인물 하나(몸 + 부위 7) 약 6천 삼각형 안에 들게 부위마다 나눈 몫
BUDGET = {
    "body": 1900, "eyes": 160, "brows": 120, "bust": 320, "hair_small": 320, "hair": 480, "hair_big": 900,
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


def bust(ctx, sex):
    """목과 가슴 위쪽 살갗(얼굴 초상 전용). 몸 메시는 이 구역의 면을 지워 목 아래 끝이 톱니라서, 가까이 그릴 때
    그 밑에 깐다. 목에서는 살갗과 거의 같고 아래로 갈수록 안으로 줄여 옷 밖으로 나오지 않게 한다."""
    skin = load(ctx, UBC + f"Superhero_{SEX[sex]}_FullBody.gltf", [BODY_MESH[sex]], MAT)[0]
    dom = ops.dominant_bones(skin)
    inside = [v.co.z > BUST_LOW_Z and abs(v.co.x) < BUST_HALF_X for v in skin.data.vertices]
    normals = [v.normal.copy() for v in skin.data.vertices]
    for v, n in zip(skin.data.vertices, normals):
        deep = min(1.0, max(0.0, (BUST_NECK_Z - v.co.z) / (BUST_NECK_Z - BUST_CHEST_Z)))
        v.co -= n * (0.0015 + 0.0135 * deep)
    ops.delete_faces(skin, lambda vs: not all(dom[v] in BUST_BONES and inside[v] for v in vs))
    ops.decimate(skin, BUDGET["bust"])
    return [skin]


def hair(ctx, name, budget):
    return piece(ctx, HAIR + name + ".gltf", [name], BUDGET[budget])


def outfit(ctx, sex, outfit, kind, budget, materials=MAT, meshes=None, file=None):
    name = file or f"{SEX[sex]}_{outfit}_{kind}"
    return piece(ctx, MCO + name + ".gltf", meshes or [name], BUDGET[budget], materials)


OUTPUTS = {
    "body_1": (body, "m"), "body_2": (body, "f"),
    "bust_m": (bust, "m"), "bust_f": (bust, "f"),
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
    OUTPUTS[f"arms_long_{_s}"] = (variants_cloth.sleeves, _s)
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
for _group in (variants_cloth.TORSO, variants_cloth.ARMS, variants_cloth.LEGS, {"hands_wraps": variants_cloth.hands_wraps}):
    for _value, _fn in _group.items():
        for _s in "mf":
            OUTPUTS[f"{_value}_{_s}"] = (_fn, _s)
# 남 걷은 소매는 무료 판 남 Peasant 팔(맨살 면만 지움), 남 가죽 손목은 여 보호대를 맞춘 것
OUTPUTS["arms_rolled_m"] = (variants_cloth.arms_rolled_m,)
OUTPUTS["hands_leather_m"] = (variants_cloth.hands_leather_m,)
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
    "bust": _both("bust"),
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
    # 짧은·걷은 소매는 아래팔이 보여 몸 구역을 덮지 않는다(소매 안 윗팔은 소매가 가린다)
    "arms_short": _both("arms_short"),
    "arms_rolled": _both("arms_rolled"),
    "arms_cuffed": _both("arms_cuffed", ["arms", "hands"]),
    "arms_bare": EMPTY,
    "hands_bare": EMPTY,
    "hands_leather": _both("hands_leather"),
    "hands_wraps": _both("hands_wraps"),
    "legs_trousers": _both("legs_trousers", ["legs"]),
    "legs_reinforced": _both("legs_reinforced", ["legs"]),
    **{v: _both(v, ["legs"]) for v in variants_cloth.LEGS},
    **{v: _both(v, ["torso"]) for v in variants_cloth.TORSO},
    "feet_bare": EMPTY,
    "feet_shoes": _both("feet_shoes", ["feet"]),
    "feet_boots": _both("feet_boots", ["feet"]),
}

# 아직 모양이 없는 값을 검수 장면·대응표에서 무엇으로 대신 보일지(제안). 클라이언트의 실제 대신 그리기 표는
# scripts/look3d/look3d_fallback.gd 한 곳이다. 여기 값이 VALUES 에 생기면 그 값을 쓴다.
STAND_IN = {
    "hair_messy": "hair_short", "hair_curls": "hair_short", "hair_bob": "hair_long", "hair_shoulder": "hair_long",
    "hair_long_straight": "hair_long", "hair_side_shave": "hair_crop", "hair_tonsure": "hair_crop",
    "hair_mane": "hair_long", "hair_windswept": "hair_swept",
    "beard_long": "beard_full", "beard_braided": "beard_full",
    "torso_short_coat": "torso_jerkin", "torso_robe": "torso_tunic", "torso_wrap": "torso_tunic",
    "torso_laced": "torso_vest", "torso_torn": "torso_patched", "torso_mantle": "torso_jerkin",
    "arms_puffed": "arms_long", "arms_wrapped": "arms_cuffed", "arms_torn": "arms_short",
    "legs_torn": "legs_patched", "legs_wide": "legs_trousers", "legs_short_skirt": "legs_shorts",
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
