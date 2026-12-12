"""텍스처 만들기: 512px 회색조 알베도와 색 자리 마스크(RGBA, 형식 2판 `mask_colours`).

천·가죽·금속 구역은 옷 팩의 ORM 텍스처로 나눈다: 금속(B) > 0.5 → 금속, 거칠기(G) 가 옷마다 정한 값보다
작으면 → 가죽, 나머지 → 천. Peasant 는 천과 가죽의 거칠기가 겹쳐(대부분 0.87~0.92) 가죽을 나누지 않는다.

마스크 채널: B 천(또는 천 + 가죽), G 가죽, A 금속. R 은 쓰지 않는다. 채널마다 칠할 색은 재질의 `mask_colours`.
옷 무늬(기운 조각·누빈 줄)는 부위 메시의 UV 구역에만 그린 회색조 사본이다(Context.textures 의 작업).
"""

from pathlib import Path

import numpy as np

from lib import images

SIZE = 512
LEATHER = "#5a4330"
METAL = "#8a8580"
LINEN = "#cfc6b4"
UBC_TEX = "ubc/Base Characters/Textures/"
MCO_TEX = "mco/Textures/"

# 회색조 텍스처: 이름 → (원본, 구역 나누기에 쓸 옷 이름 또는 None)
GRAY = {
    "body_m": (UBC_TEX + "T_Superhero_Male_Ligh.png", None),
    "body_f": (UBC_TEX + "T_Superhero_Female_Light_BaseColor.png", None),
    "skinr_m": (MCO_TEX + "Base/T_Regular_Male_Dark_BaseColor.png", None),
    "skinr_f": (MCO_TEX + "Base/T_Regular_Female_Dark_BaseColor.png", None),
    "hair_1": (UBC_TEX + "T_Hair_1_BaseColor.png", None),
    "hair_2": (UBC_TEX + "T_Hair_2_BaseColor.png", None),
    "eye": (UBC_TEX + "T_Eye_Brown.png", None),
    "peasant": (MCO_TEX + "Peasant/T_Peasant_BaseColor.png", "Peasant"),
    "ranger": (MCO_TEX + "Ranger/T_Ranger_BaseColor.png", "Ranger"),
}
# 마스크: 이름 → (옷 이름, {채널: 구역 목록})
MASKS = {
    "peasant_mask": ("Peasant", {"b": ["cloth", "leather"], "a": ["metal"]}),
    "ranger_mask": ("Ranger", {"b": ["cloth"], "g": ["leather"], "a": ["metal"]}),
    "ranger_feet_mask": ("Ranger", {"b": ["cloth", "leather"], "a": ["metal"]}),
}
MID = 0.5
# 옷 → 가죽으로 볼 거칠기 상한(None 이면 가죽을 나누지 않는다). Ranger: 천 1.0, 가죽 0.75~0.82
LEATHER_BELOW = {"Peasant": None, "Ranger": 0.9}
CHANNEL = {"r": 0, "g": 1, "b": 2, "a": 3}

METAL_A = {"a": METAL}
# 형식 재질 이름 → manifest materials 항목
MATERIALS = {
    "M_Skin_M": {"tex": "tex/body_m.png", "colour": "skin"},
    "M_Skin_F": {"tex": "tex/body_f.png", "colour": "skin"},
    "M_SkinR_M": {"tex": "tex/skinr_m.png", "colour": "skin"},
    "M_SkinR_F": {"tex": "tex/skinr_f.png", "colour": "skin"},
    "M_Hair_1": {"tex": "tex/hair_1.png", "colour": "hair"},
    "M_Hair_2": {"tex": "tex/hair_2.png", "colour": "hair"},
    "M_Eyes": {"tex": "tex/eye.png", "colour": "none"},
    # Peasant: 천·가죽 모두 부위 색 자리, 쇠만 회색
    "M_Peasant": {"tex": "tex/peasant.png", "colour": "slot", "mask": "tex/peasant_mask.png", "mask_colours": METAL_A},
    "M_Peasant_Feet": {"tex": "tex/peasant.png", "colour": "slot", "mask": "tex/peasant_mask.png",
                       "mask_colours": METAL_A},
    "M_Peasant_Patched": {"tex": "tex/peasant_patched.png", "colour": "slot", "mask": "tex/peasant_mask.png",
                          "mask_colours": METAL_A},
    "M_Peasant_Padded": {"tex": "tex/peasant_padded.png", "colour": "slot", "mask": "tex/peasant_mask.png",
                         "mask_colours": METAL_A},
    # Ranger: 천은 부위 색 자리, 가죽 띠는 신발 색 자리, 쇠는 회색
    "M_Ranger": {"tex": "tex/ranger.png", "colour": "slot", "mask": "tex/ranger_mask.png",
                 "mask_colours": {"g": "feet", "a": METAL}},
    # 조끼: 가죽이 상의 색 자리, 천(안의 셔츠)은 아마 색
    "M_Ranger_Vest": {"tex": "tex/ranger.png", "colour": "slot", "mask": "tex/ranger_mask.png",
                      "mask_colours": {"b": LINEN, "g": "slot", "a": METAL}},
    "M_Ranger_Feet": {"tex": "tex/ranger.png", "colour": "slot", "mask": "tex/ranger_feet_mask.png",
                      "mask_colours": METAL_A},
    "M_Leather": {"tex": "tex/ranger.png", "colour": LEATHER},
    # 천 감개·다리 감개(기본 도형): Peasant 천 한 곳의 UV 를 쓴다
    "M_Wrap": {"tex": "tex/peasant.png", "colour": LINEN},
    "M_Wrap_Legs": {"tex": "tex/peasant.png", "colour": "#b8a98c"},
}


def zones(packs: str, outfit: str) -> dict[str, np.ndarray]:
    """천·가죽·금속 구역(512px, 0~1 부드러운 경계)."""
    orm = images.read(packs + MCO_TEX + f"{outfit}/T_{outfit}_ORM.png")
    metal = orm[..., 2] > 0.5
    below = LEATHER_BELOW[outfit]
    leather = (orm[..., 1] < below) & ~metal if below is not None else np.zeros_like(metal)
    cloth = ~metal & ~leather
    return {k: images.shrink(v.astype(np.float32), SIZE) for k, v in
            (("cloth", cloth), ("leather", leather), ("metal", metal))}


def build(packs: str, out_dir: str, used: set[str], jobs: dict) -> dict:
    """쓰는 재질의 텍스처만 만든다. jobs: 무늬 텍스처 이름 → (바탕 이름, [회색조 → 회색조 함수]).

    manifest materials 를 돌려준다.
    """
    packs = packs.rstrip("/\\") + "/"
    materials = {k: dict(v, mid=MID) for k, v in MATERIALS.items() if k in used}
    files = {v[k].split("/")[1][:-4] for v in materials.values() for k in ("tex", "mask") if k in v}
    cache: dict[str, dict] = {}
    grays: dict[str, np.ndarray] = {}

    def zones_of(outfit):
        if outfit not in cache:
            cache[outfit] = zones(packs, outfit)
        return cache[outfit]

    def gray(name):
        if name not in grays:
            src, outfit = GRAY[name]
            rgb = images.read(packs + src)[..., :3]
            lum = images.shrink(images.luminance(rgb), min(SIZE, rgb.shape[0]))
            z = list(zones_of(outfit).values()) if outfit else [np.ones_like(lum)]
            grays[name] = images.flatten(lum, z, mid=MID)
        return grays[name]

    for name in GRAY:
        if name in files:
            images.write_gray(f"{out_dir}/{name}.png", gray(name))
    for name, (base, draws) in jobs.items():
        if name in files:
            g = gray(base).copy()
            for draw in draws:
                g = draw(g)
            images.write_gray(f"{out_dir}/{name}.png", g)
    for name, (outfit, channels) in MASKS.items():
        if name not in files:
            continue
        z = zones_of(outfit)
        m = np.zeros((SIZE, SIZE, 4), dtype=np.float32)
        for ch, keys in channels.items():
            m[..., CHANNEL[ch]] = sum(z[k] for k in keys)
        images.write_rgba(f"{out_dir}/{name}.png", m)
    missing = files - {p.stem for p in Path(out_dir).glob("*.png")}
    if missing:
        raise KeyError(f"만들지 않은 텍스처: {sorted(missing)}")
    return materials
