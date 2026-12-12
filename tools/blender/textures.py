"""텍스처 만들기: 512px 회색조 알베도와 색 자리 마스크(RGBA: R 피부, G 머리, B 부위 색 자리, A accent).

천·가죽·금속 구역은 옷 팩의 ORM 텍스처로 나눈다: 금속(B) > 0.5 → 금속, 거칠기(G) 가 옷마다 정한 값보다
작으면 → 가죽, 나머지 → 천. Peasant 는 천과 가죽의 거칠기가 겹쳐(대부분 0.87~0.92) 가죽을 나누지 않는다.
"""

import numpy as np

from lib import images

SIZE = 512
LEATHER = "#5a4330"
METAL = "#8a8580"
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
# 마스크: 이름 → (옷 이름, B(색 자리)에 넣을 구역, A(accent)에 넣을 구역)
MASKS = {
    "peasant_mask": ("Peasant", ["cloth"], ["leather", "metal"]),
    "peasant_feet_mask": ("Peasant", ["cloth", "leather"], ["metal"]),
    "ranger_mask": ("Ranger", ["cloth"], ["leather", "metal"]),
    "ranger_feet_mask": ("Ranger", ["cloth", "leather"], ["metal"]),
}
MID = 0.5
# 옷 → 가죽으로 볼 거칠기 상한(None 이면 가죽을 나누지 않는다). Ranger: 천 1.0, 가죽 0.75~0.82
LEATHER_BELOW = {"Peasant": None, "Ranger": 0.9}

# 형식 재질 이름 → manifest materials 항목
MATERIALS = {
    "M_Skin_M": {"tex": "tex/body_m.png", "colour": "skin"},
    "M_Skin_F": {"tex": "tex/body_f.png", "colour": "skin"},
    "M_SkinR_M": {"tex": "tex/skinr_m.png", "colour": "skin"},
    "M_SkinR_F": {"tex": "tex/skinr_f.png", "colour": "skin"},
    "M_Hair_1": {"tex": "tex/hair_1.png", "colour": "hair"},
    "M_Hair_2": {"tex": "tex/hair_2.png", "colour": "hair"},
    "M_Eyes": {"tex": "tex/eye.png", "colour": "none"},
    "M_Peasant": {"tex": "tex/peasant.png", "colour": "slot", "mask": "tex/peasant_mask.png", "accent": LEATHER},
    "M_Peasant_Feet": {"tex": "tex/peasant.png", "colour": "slot", "mask": "tex/peasant_feet_mask.png",
                       "accent": METAL},
    "M_Ranger": {"tex": "tex/ranger.png", "colour": "slot", "mask": "tex/ranger_mask.png", "accent": LEATHER},
    "M_Ranger_Feet": {"tex": "tex/ranger.png", "colour": "slot", "mask": "tex/ranger_feet_mask.png",
                      "accent": METAL},
    "M_Leather": {"tex": "tex/ranger.png", "colour": LEATHER},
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


def build(packs: str, out_dir: str, used: set[str]) -> dict:
    """쓰는 재질의 텍스처만 만든다. manifest materials 를 돌려준다."""
    packs = packs.rstrip("/\\") + "/"
    materials = {k: dict(v, mid=MID) for k, v in MATERIALS.items() if k in used}
    files = {v[k].split("/")[1][:-4] for v in materials.values() for k in ("tex", "mask") if k in v}
    cache: dict[str, dict] = {}

    def zones_of(outfit):
        if outfit not in cache:
            cache[outfit] = zones(packs, outfit)
        return cache[outfit]

    for name, (src, outfit) in GRAY.items():
        if name not in files:
            continue
        rgb = images.read(packs + src)[..., :3]
        lum = images.shrink(images.luminance(rgb), min(SIZE, rgb.shape[0]))
        z = list(zones_of(outfit).values()) if outfit else [np.ones_like(lum)]
        images.write_gray(f"{out_dir}/{name}.png", images.flatten(lum, z, mid=MID))
    for name, (outfit, slot, accent) in MASKS.items():
        if name not in files:
            continue
        z = zones_of(outfit)
        m = np.zeros((SIZE, SIZE, 4), dtype=np.float32)
        m[..., 2] = sum(z[k] for k in slot)
        m[..., 3] = sum(z[k] for k in accent)
        images.write_rgba(f"{out_dir}/{name}.png", m)
    return materials
