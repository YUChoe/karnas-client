#!/usr/bin/env python3
"""3D 모델 팩에서 방 사물 그림을 굽는다(Blender 헤드리스).

    python tools/prop-render/build.py --src <받은 팩 폴더> [--only <이름>,...] [--preview <png>]
    BLENDER_BIN=<blender 실행 파일> python tools/prop-render/build.py ...   # PATH 에 blender 가 없을 때
<src> 아래에 팩별로 압축을 푼 폴더가 있어야 한다(아래 `ITEMS` 의 경로).
- kenney/<키트>/x/...  : OpenGameArt 의 Kenney 3D 키트 zip 을 푼 것
- polyhaven/<모델>/... : Poly Haven 1k glTF
- kaykit/<저장소>/...  : KayKit 공식 GitHub 저장소에서 받은 glb
- oga/<페이지>/x/...   : OpenGameArt 팩을 푼 것(.blend 안의 물체 하나를 꺼내 굽는다. .dae 는 `dae_obj.py` 로 바꾼다)

결과는 godot/assets/<폴더>/<이름>_<N|E|S|W>.png(192x384, 미니어처와 같은 규격)다.
Kenney 3D 키트는 색표를 미니어처 색으로 바꾸고(`recolour.py`) 잔 무늬를 얹는다. 색표가 없는 Nature Kit 는
같은 규칙으로 재질 색을 바꾼다(`tone`). OGA 의 옛 .blend 는 재질에 텍스처가 이어져 있지 않아 팩의 텍스처를 입힌다.
같은 Blender 판·입력이면 같은 그림이 나온다.
"""

import argparse
import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image, ImageEnhance

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
ASSETS = ROOT / "godot" / "assets"
BLENDER = os.environ.get("BLENDER_BIN", "blender")
TARGET = (192, 384)

# 이름 → 원본, 굽는 배율(1 단위 = 칸 한 변, 미니어처 세계는 칸 한 변 약 2.5m), 손질
# kenney: 키트, 모델 / polyhaven: 모델(실제 크기 m 라 0.4 가 미니어처 크기)
# saturation: 구운 뒤 채도 배율(Poly Haven 사진 질감은 미니어처보다 색이 옅다)
ITEMS = {
    "bucket": {"dir": "polyhaven", "model": "wooden_bucket_01", "scale": 0.4, "saturation": 1.25},
    "firePit": {"dir": "polyhaven", "model": "stone_fire_pit", "scale": 0.4, "saturation": 1.15},
    "jar": {"dir": "kenney3d", "kit": "mini-dungeon", "model": "pot", "scale": 0.6, "grain": 0.4},
    "cart": {"dir": "kenney3d", "kit": "fantasy-town-kit", "model": "cart", "scale": 0.55, "grain": 0.4},
    "cartWheel": {"dir": "kenney3d", "kit": "fantasy-town-kit", "model": "wheel", "scale": 0.7, "grain": 0.4},
    "bedroll": {"dir": "kenney3d", "kit": "survival-kit", "model": "bedroll", "scale": 1.1, "grain": 0.4,
                "saturation": 0.6},
    "fingerpost": {"dir": "kenney3d", "kit": "survival-kit", "model": "signpost", "scale": 1.2, "grain": 0.4},
    "coffin": {"dir": "kenney3d", "kit": "graveyard-kit", "model": "coffin", "scale": 0.55, "grain": 0.4},
    "altarBlock": {"dir": "kenney3d", "kit": "graveyard-kit", "model": "altar-stone", "scale": 0.6, "grain": 0.4},
    "smithAnvil": {"dir": "kenney3d", "kit": "survival-kit", "model": "workbench-anvil", "scale": 1.0, "grain": 0.4},
    "stump": {"dir": "kenney3d", "kit": "nature-kit", "model": "stump_roundDetailed", "scale": 0.9, "grain": 0.4,
              "tone": True},
    "rockSpire": {"dir": "kenney3d", "kit": "nature-kit", "model": "stone_tallB", "scale": 0.5, "grain": 0.4,
                  "tone": True, "saturation": 0.3, "brightness": 0.72},
    # 둥근 분수(가운데 작은 물확 포함)에 짧은 돌기둥을 세우고 그 끝에서 가는 물줄기를 떨어뜨린다. 물줄기만 코드로 만든다.
    # tiles: 덮는 칸 수. 그림 폭이 192 의 그 배다. 클라이언트의 `PropScales` 표와 같아야 한다(시험이 본다)
    # stone: 회색으로 뺀 돌에 곱하는 색(광장·성벽의 사암빛), water: 고인 물 색. 둘 다 선형 색
    "fountain": {"dir": "kenney3d", "kit": "fantasy-town-kit", "model": "fountain-round-detail", "scale": 1.4,
                 "tiles": 3, "grain": 0.35, "grain_fine": 1.8, "stone": [2.3, 1.85, 1.4], "water": [0.10, 0.30, 0.36],
                 "kit_parts": [{"model": "pillar-stone", "loc": [0, 0, 0.3], "scale": [1.3, 1.3, 0.54]}],
                 "jet": {"from": 0.83, "rise": 0.04, "reach": 0.46, "to": 0.14, "arcs": 4, "turn": 0, "thick": 0.008,
                         "ripples": [0.04, 0.075], "color": [0.62, 0.82, 0.88]}},
    "hangingBanner": {"dir": "kaykit", "repo": "KayKit-Dungeon-Remastered-1.0", "model": "banner_red", "scale": 0.27,
                      "grain": 0.3, "saturation": 0.6, "brightness": 0.85, "turn": -90, "wall": {"back": "y", "up": 0.15, "gap": 0.06}},
    "strawMat": {"dir": "kaykit", "repo": "KayKit-Dungeon-Remastered-1.0", "model": "bed_floor", "scale": 0.28,
                 "grain": 0.3, "saturation": 0.6, "brightness": 0.85},
    # OGA System G6 팩: .blend 물체, 실제 크기의 약 2.7배로 만들어져 0.15 가 미니어처 크기
    "longBench": {"dir": "oga3d", "blend": "medieval-props-pack", "object": "bench_wood", "scale": 0.15},
    "cot": {"dir": "oga3d", "blend": "medieval-props-pack", "object": "bed_wood", "scale": 0.15},
    "brazier": {"dir": "oga3d", "blend": "medieval-props-pack", "object": "brazier_stone", "scale": 0.15},
    "trough": {"dir": "oga3d", "blend": "medieval-props-pack", "object": "trough_wood", "scale": 0.15},
    "campfire": {"dir": "oga3d", "blend": "medieval-props-pack", "object": "campfire", "scale": 0.15},
    "cauldron": {"dir": "oga3d", "blend": "cauldron", "object": "cauldron", "scale": 0.2},
    # itch.io CC0 팩(glb·glTF, 실제 크기 m). Avramania 는 AI 코딩 도우미로 짠 스크립트 모델(아래 하위 팩은 생성 메시 없음),
    # The Fool's Foundry 도 AI 코딩 도우미로 짠 코드 모델이다(CREDITS.md 에 페이지 문구 그대로)
    "well": {"dir": "avramania", "file": "Village_Builder/glTF/mdvl_village_well_01.glb", "scale": 0.4},
    "scarecrow": {"dir": "avramania", "file": "Farm_Harvest/glTF/mdvl_farm_scarecrow_01.glb", "scale": 0.4,
                  "saturation": 0.7},
    "weaponRack": {"dir": "avramania", "file": "Weapons_Shields/glTF/mdvl_weapons_rack_01.glb", "scale": 0.4,
                   "parts": [["Weapons_Shields/glTF/mdvl_weapons_spear_01.glb", [-0.42, 0.0, 0.35]],
                             ["Weapons_Shields/glTF/mdvl_weapons_armingsword_01.glb", [-0.14, 0.0, 0.35]],
                             ["Weapons_Shields/glTF/mdvl_weapons_shortsword_01.glb", [0.12, 0.0, 0.35]],
                             ["Weapons_Shields/glTF/mdvl_weapons_spear_01.glb", [0.40, 0.0, 0.35]]]},
    "noticeBoard": {"dir": "foolsfoundry", "file": "glTF/FF_Tavern_Notice_Board.gltf", "scale": 0.4,
                    "saturation": 0.75},
    "hangingSign": {"dir": "foolsfoundry", "file": "glTF/FF_Tavern_Sign_Hanging.gltf", "scale": 1.0,
                    "saturation": 0.75, "turn": 180, "wall": {"back": "-x", "up": 0.35}},
    "wallTorch": {"dir": "foolsfoundry", "file": "glTF/FF_Tavern_Torch_Wall.gltf", "scale": 2.0, "turn": -90,
                  "wall": {"back": "y", "up": 0.45}},
    "fireplace": {"dir": "foolsfoundry", "file": "glTF/FF_Tavern_Fireplace.gltf", "scale": 0.4, "saturation": 0.8,
                  "turn": -90, "wall": {"back": "y", "gap": 0.12}},
    # shape: `shapes.py`(와 `shapes_more.py`, `shapes_town.py`, `shapes_outdoor.py`, `shapes_yard.py`)가 화면 크기 그대로(칸 한 변 1) 만드는 모양. 앞면이 -y 라 turn -90. models: 그 모양이 쓰는 원본
    # join: 옆 칸에 이어 놓는 사물. 그림자가 옆 칸 그림을 덮지 않게 굽는다
    "counter": {"dir": "shapes", "shape": "counter", "scale": 1.0, "turn": -90, "join": True, "haze": 30},
    "coatRack": {"dir": "shapes", "shape": "coat_rack", "scale": 1.0, "turn": -90},
    "flowerbed": {"dir": "shapes", "shape": "flowerbed", "scale": 1.0, "turn": -90},
    "cartUpturned": {"dir": "shapes", "shape": "cart_upturned", "scale": 1.0, "turn": -90},
    "forge": {"dir": "shapes", "shape": "forge", "scale": 0.93, "turn": -90},
    # shadow False: 벽 조각이나 바닥 위에 겹쳐 그리는 그림이라 바닥 그림자를 굽지 않는다
    "wallCarving": {"dir": "shapes", "shape": "wall_carving", "scale": 1.0, "turn": -90, "tiles": 2, "shadow": False,
                    "wall": {"back": "y", "up": 0.12, "gap": 0.0}},
    "waterPuddle": {"dir": "shapes", "shape": "water_puddle", "scale": 1.0, "turn": -90},
    "waterPool": {"dir": "shapes", "shape": "water_pool", "scale": 1.0, "turn": -90, "tiles": 4, "shadow": False},
    "cavePool": {"dir": "shapes", "shape": "cave_pool", "scale": 1.0, "turn": -90, "tiles": 4, "shadow": False},
    "sarcophagus": {"dir": "shapes", "shape": "sarcophagus", "scale": 1.0, "turn": -90},
    "sarcophagusOpen": {"dir": "shapes", "shape": "sarcophagus_open", "scale": 1.0, "turn": -90},
    "safe": {"dir": "shapes", "shape": "safe", "scale": 1.0, "turn": -90},
    "clothBolts": {"dir": "shapes", "shape": "cloth_bolts", "scale": 1.0, "turn": -90},
    "clothPile": {"dir": "shapes", "shape": "cloth_pile", "scale": 1.0, "turn": -90},
    "stall": {"dir": "avramania", "shape": "stall", "scale": 0.45, "turn": -90, "fade": 30,
              "models": {"stall": {"dir": "avramania", "file": "Village_Builder/glTF/mdvl_village_stall_01.glb"}}},
    "ratTrap": {"dir": "shapes", "shape": "rat_trap", "scale": 1.0, "turn": -90},
    "washtub": {"dir": "shapes", "shape": "washtub", "scale": 1.0, "turn": -90},
    "innSignPost": {"dir": "shapes", "shape": "inn_sign_post", "scale": 1.0, "turn": -90, "fade": 30},
    "bannerPole": {"dir": "quaternius", "shape": "banner_pole", "scale": 1.0, "turn": -90,
                   "models": {"banner": {"dir": "quaternius", "file": "OBJ/Banner.obj"}}},
    # under: 이미 있는 그림(같은 방향) 위에 얹는다. 옆 칸의 탁자와 이어지도록 미니어처 탁자를 그대로 깐다
    "tavernTable": {"dir": "foolsfoundry", "shape": "tavern_table", "scale": 1.0, "turn": -90, "saturation": 0.8,
                    "under": "kenney/library/longTable",
                    "models": {name: {"dir": "foolsfoundry", "file": "glTF/FF_Tavern_%s.gltf" % model} for name, model in
                               (("tankard", "Tankard"), ("mug", "Mug_Clay"), ("plate", "Plate_Empty"), ("meal", "Plate_Meal"))}},
    "cliffLip": {"dir": "shapes", "shape": "cliff_lip", "scale": 1.0, "turn": -90},
    "cliffLipB": {"dir": "shapes", "shape": "cliff_lip_b", "scale": 1.0, "turn": -90},
    "cliffLipC": {"dir": "shapes", "shape": "cliff_lip_c", "scale": 1.0, "turn": -90},
    "fallenLog": {"dir": "shapes", "shape": "fallen_log", "scale": 1.0, "turn": -90},
    "wildflowers": {"dir": "shapes", "shape": "wildflowers", "scale": 1.0, "turn": -90},
    "reeds": {"dir": "shapes", "shape": "reeds", "scale": 1.0, "turn": -90},
    "bramble": {"dir": "shapes", "shape": "bramble", "scale": 1.0, "turn": -90},
    "hangingHerbs": {"dir": "shapes", "shape": "hanging_herbs", "scale": 1.0, "turn": -90, "shadow": False,
                     "wall": {"back": "y", "up": 0.55}},
    "firewood": {"dir": "foolsfoundry", "shape": "firewood", "scale": 1.0, "turn": -90, "saturation": 0.75,
                 "models": {"pile": {"dir": "foolsfoundry", "file": "glTF/FF_Tavern_Woodpile.gltf"}}},
    "debrisHeap": {"dir": "kenney3d", "shape": "debris_heap", "scale": 1.0, "turn": -90,
                   "models": {"stone": {"dir": "kenney3d", "kit": "graveyard-kit", "model": "debris"},
                              "wood": {"dir": "kenney3d", "kit": "graveyard-kit", "model": "debris-wood"}}},
    "lumberStack": {"dir": "shapes", "shape": "lumber_stack", "scale": 1.0, "turn": -90, "join": True, "haze": 30},
    "dressedStone": {"dir": "shapes", "shape": "dressed_stone", "scale": 1.0, "turn": -90},
    "stallRuined": {"dir": "shapes", "shape": "stall_ruined", "scale": 1.0, "turn": -90, "fade": 30},
    "wallFooting": {"dir": "oga3d", "shape": "wall_footing", "scale": 1.0, "turn": -90, "join": True, "haze": 30,
                    "models": {"ruin": {"dir": "oga3d", "dae": "3td-fantasy-ruins-pack"}}},
    "candleShelf": {"dir": "kaykit", "shape": "candle_shelf", "scale": 1.0, "turn": -90, "shadow": False,
                    "saturation": 0.6, "brightness": 0.85, "wall": {"back": "y", "up": 0.5},
                    "models": {name: {"dir": "kaykit", "repo": "KayKit-Dungeon-Remastered-1.0", "model": model} for name, model in
                               (("shelf", "shelf_large"), ("candle", "candle"), ("thin", "candle_thin"), ("melted", "candle_melted"))}},
}
ITCH_ROOTS = {
    "avramania": "itch/avramania-free-collection/x/Avramania_Free_Collection",
    "foolsfoundry": "itch/fools-foundry-tavern-kit/x/FF_Tavern_Kit_1.0",
    "quaternius": "itch/quaternius-modular-dungeon-pack/x/.Updated Modular Dungeon - May 2019",
}
# OGA 팩의 .blend 와 텍스처 폴더. 텍스처는 tex_<물체>.png 이거나 아래 이름이다
OGA_BLENDS = {
    "medieval-props-pack": ("medieval_props_pack/medieval_props_pack.blend", "medieval_props_pack/textures"),
    "cauldron": ("cauldron/cauldron.blend", "cauldron"),
}
OGA_TEXTURES = {"cauldron": "cauldron.png"}
# OGA 팩의 .dae 와 그 안의 지오메트리 이름
OGA_DAES = {
    "3td-fantasy-ruins-pack": ("FantasyRuins_Ready/game/art/shapes/Ruins/FoundationRuin_01/foundationRuin_01.dae", "foundationRuinOne200"),
}


def source_of(item, src, tmp):
    """(모델 경로, .blend 물체 이름, 입힐 텍스처)"""
    if item["dir"] in ITCH_ROOTS:
        return src / ITCH_ROOTS[item["dir"]] / item["file"], None, None
    if item["dir"] == "polyhaven":
        return src / "polyhaven" / item["model"] / (item["model"] + ".gltf"), None, None
    if item["dir"] == "kaykit":
        return src / "kaykit" / item["repo"] / (item["model"] + ".glb"), None, None
    if item.get("dae"):
        dae, name = OGA_DAES[item["dae"]]
        out = tmp / item["dae"] / (name + ".obj")
        subprocess.run([sys.executable, str(HERE / "dae_obj.py"), str(src / "oga" / item["dae"] / "x" / dae), name, str(out)],
                       check=True)
        return out, None, None
    if item["dir"] == "oga3d":
        blend, textures = OGA_BLENDS[item["blend"]]
        base = src / "oga" / item["blend"] / "x"
        tex = OGA_TEXTURES.get(item["object"], "tex_%s.png" % item["object"])
        return base / blend, item["object"], base / textures / tex
    if item["kit"] == "nature-kit":
        return src / "kenney" / "nature-kit" / "x" / "Models" / "GLTF format" / (item["model"] + ".glb"), None, None
    kit = src / "kenney" / item["kit"] / "x" / "Models" / "GLB format"
    out = tmp / item["kit"]
    if not out.exists():
        (out / "Textures").mkdir(parents=True)
        for png in (kit / "Textures").glob("*.png"):
            subprocess.run([sys.executable, str(HERE / "recolour.py"), str(png), str(out / "Textures" / png.name)],
                           check=True)
    glb = out / (item["model"] + ".glb")
    shutil.copy(kit / glb.name, glb)
    return glb, None, None


def finish(raw, dest, item, letter):
    image = Image.open(raw).convert("RGBA")
    alpha = image.getchannel("A")
    rgb = image.convert("RGB")
    if item.get("saturation"):
        rgb = ImageEnhance.Color(rgb).enhance(item["saturation"])
    if item.get("brightness"):
        rgb = ImageEnhance.Brightness(rgb).enhance(item["brightness"])
    image = rgb.convert("RGBA")
    image.putalpha(alpha)
    dest.parent.mkdir(parents=True, exist_ok=True)
    target = (TARGET[0] * item.get("tiles", 1), TARGET[1])
    image = clean_edges(image.resize(target, Image.LANCZOS), item.get("fade", EDGE_FADE), item.get("haze", HAZE))
    if edge_alpha(image):
        raise SystemExit("%s: 가장자리 알파가 0 이 아니다" % dest)
    # 짙은 그림자(알파 150 안팎)는 끝에서 흐려져도 되므로 물체만 잰다
    solid = image.getchannel("A").point(lambda v: 255 if v > SOLID else 0).getbbox()
    if solid and min(solid[0], solid[1], target[0] - solid[2], target[1] - solid[3]) < EDGE_FADE:
        raise SystemExit("%s: 물체가 그림 가장자리에 닿아 흐려진다(배율을 줄인다) %s" % (dest, solid))
    if item.get("under"):
        base = Image.open(ASSETS / ("%s_%s.png" % (item["under"], letter))).convert("RGBA")
        base.alpha_composite(image)
        image = base
    image.save(dest, optimize=True)


# 그림자 받이 바닥이 하늘빛을 받아 그림 끝까지 옅은 알파(최대 13)를 남긴다. 그 옅은 막을 걷고,
# 가장자리로 갈수록 알파를 0 으로 줄여 방 화면에 네모가 보이지 않게 한다. 그림자(알파 수십 이상)는 남는다
HAZE = 6
EDGE_FADE = 8
SOLID = 200


def clean_edges(image, fade, haze):
    """fade: 키 큰 사물의 긴 그림자가 그림 끝에서 뚝 끊기지 않게 하는 폭. 물체 자신은 흐리지 않는다.
    haze: 빼는 옅은 알파. 이어 놓는 사물은 옆 칸 경계에서 잘린 옅은 그림자가 보이지 않게 더 뺀다."""
    w, h = image.size
    alpha = image.getchannel("A")
    px = alpha.load()
    for y in range(h):
        dy = min(y, h - 1 - y)
        for x in range(w):
            a = px[x, y]
            if not a:
                continue
            a = max(0, a - haze) * 255 // (255 - haze)
            d = min(dy, x, w - 1 - x)
            width = EDGE_FADE if a > SOLID else fade
            if d < width:
                a = a * d // width
            px[x, y] = a
    image.putalpha(alpha)
    return image


def edge_alpha(image):
    """네 가장자리 픽셀 알파의 최댓값."""
    a = image.getchannel("A")
    w, h = a.size
    ring = [a.getpixel((x, y)) for x in range(w) for y in (0, h - 1)]
    ring += [a.getpixel((x, y)) for y in range(h) for x in (0, w - 1)]
    return max(ring)


def preview(names, path):
    """미니어처 Dungeon 돌 바닥 위에 네 방향을 한 줄씩 놓는다. 여러 칸을 덮는 그림은 그만큼 넓은 바닥에 놓는다."""
    floor = Image.open(ASSETS / "kenney" / "dungeon" / "stone_S.png").convert("RGBA")
    tiles = max(ITEMS[name].get("tiles", 1) for name in names)
    sheet = Image.new("RGBA", (TARGET[0] * tiles * 4, 384 * len(names)), (58, 58, 68, 255))
    for row, name in enumerate(names):
        folder = ASSETS / ITEMS[name]["dir"]
        for col, letter in enumerate("NESW"):
            art = Image.open(folder / ("%s_%s.png" % (name, letter))).convert("RGBA")
            n = ITEMS[name].get("tiles", 1)
            cell = Image.new("RGBA", (art.width, art.height + 48))
            for line in range(2 * n - 1):
                for i in range(n):
                    j = line - i
                    if 0 <= j < n:
                        # 칸 중심은 그림 아래에서 48 x n 위다
                        x, y = (art.width // 2 + (i - j) * 96 - 96, art.height + (line - 2 * n + 2) * 48 - 384)
                        cell.alpha_composite(floor.crop((0, 192, 192, 384)), (x, y + 192))
            cell.alpha_composite(art)
            sheet.alpha_composite(cell.crop((0, 0, art.width, 384)), (col * TARGET[0] * tiles, row * 384))
    sheet.save(path)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--src", required=True, type=Path)
    parser.add_argument("--only", default="")
    parser.add_argument("--preview", type=Path)
    args = parser.parse_args()
    names = [n for n in args.only.split(",") if n] or list(ITEMS)
    with tempfile.TemporaryDirectory() as tmp_name:
        tmp = Path(tmp_name)
        jobs = []
        for name in names:
            item = ITEMS[name]
            model, obj, tex = (None, None, None) if item.get("shape") else source_of(item, args.src, tmp)
            jobs.append({"glb": str(model or name), "object": obj, "texture": str(tex) if tex else None,
                         "out": str(tmp / name), "scale": item["scale"], "grain": item.get("grain", 0),
                         "tone": item.get("tone", False), "turn": item.get("turn", 0),
                         "wall": item.get("wall")})
            for key in ("stone", "water", "jet", "tiles", "grain_fine", "shape", "join", "shadow"):
                if key in item:
                    jobs[-1][key] = item[key]
            if item.get("models"):
                jobs[-1]["models"] = {key: str(source_of(spec, args.src, tmp)[0]) for key, spec in item["models"].items()}
            if item.get("kit_parts"):
                # 같은 키트의 다른 모델. 색을 바꾼 색표를 함께 쓰도록 같은 임시 폴더에 둔다
                jobs[-1]["parts"] = [dict(part, glb=str(source_of(dict(item, model=part["model"]), args.src, tmp)[0]))
                                     for part in item["kit_parts"]]
            if item.get("parts"):
                base = args.src / ITCH_ROOTS[item["dir"]]
                jobs[-1]["parts"] = [{"glb": str(base / f), "loc": loc, "rot": [8, 0, 0]} for f, loc in item["parts"]]
        (tmp / "jobs.json").write_text(json.dumps(jobs), encoding="utf-8")
        log = tmp / "render.log"
        with open(log, "w", encoding="utf-8") as f:
            done = subprocess.run([BLENDER, "-b", "--factory-startup", "-P", str(HERE / "render.py"), "--",
                                   str(tmp / "jobs.json")], stdout=f, stderr=subprocess.STDOUT)
        if done.returncode != 0:
            print(log.read_text(encoding="utf-8", errors="replace")[-3000:])
            return 1
        for name in names:
            for letter in "NESW":
                finish(tmp / ("%s_%s.png" % (name, letter)),
                       ASSETS / ITEMS[name]["dir"] / ("%s_%s.png" % (name, letter)), ITEMS[name], letter)
            print("그림", ITEMS[name]["dir"], name)
    if args.preview:
        preview(names, args.preview)
    return 0


if __name__ == "__main__":
    sys.exit(main())
