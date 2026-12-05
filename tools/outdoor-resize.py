#!/usr/bin/env python3
"""야외 바닥·자연물 그림을 아이소 방 그림 규격으로 바꿔 넣는다.

Kenney 미니어처 그림(godot/assets/kenney/, 192x384)과 같이 그리도록 맞춘다.
- 칸 마름모 폭 192. 그림 아래 가운데에서 48 위가 칸 중심이다(미니어처의 (96, 336)).
- 바닥 타일은 윗면 마름모만 192x96 캔버스에 담는다(옆면은 잘라 돌 바닥 타일과 같게).
- 사물은 발(맨 아래 불투명 줄의 가운데)을 칸 중심 조금 아래에 둔다. 폭은 192 이상,
  높이는 그림에 맞춘다(`KenneyArt.draw` 가 그림 크기로 그린다).
- OGA 그림은 어둡고 채도가 낮아 밝기·대비·채도를 미리 올린다(SPECS 의 enhance).

등록표(godot/scripts/room/kenney_art.gd)에 쓴 참조만 만든다. 참조는 `<팩>/<이름>` 이고
결과는 godot/assets/<팩 폴더>/<이름>_S.png 다(한 방향뿐이라 S 하나).

사용법(내려받은 팩을 압축 푼 폴더들의 부모 폴더):
  python tools/outdoor-resize.py --src <outdoor 폴더>

<outdoor 폴더> 아래에 있어야 하는 것:
  kenney-iso-landscape/PNG/          Kenney Isometric Landscape
  oga-isometric-trees/single/        OGA isometric trees (rubberduck)
  oga-grassland-sheets/              OGA grassland tileset (rubberduck)
  stylized-grassland/                OGA stylized grassland tileset (rubberduck)
  oga-cave-extras/isometric-parts/   OGA free isometric cave-extras (rubberduck)
"""

import argparse
import re
import sys
from pathlib import Path

from PIL import Image, ImageEnhance

ROOT = Path(__file__).resolve().parent.parent
REGISTRY = ROOT / "godot/scripts/room/kenney_art.gd"
ASSETS = ROOT / "godot/assets"
# 팩 → 결과 폴더(assets 아래). kenney_art.gd 의 PACK_DIRS 와 같아야 한다
PACK_DIRS = {
    "landscape": "kenney/landscape",
    "trees": "oga/trees",
    "grassland": "oga/grassland",
    "stylized": "oga/stylized_grassland",
    "cave": "oga/cave_extras",
}
REF = re.compile(r'"(%s)/(\w+)"' % "|".join(PACK_DIRS))
TILE_W = 192
# 이보다 옅은 알파는 지운다(0..255)
ALPHA_MIN = 16
# 칸 중심에서 캔버스 아래 끝까지(미니어처 384 - 336)
BELOW = 48

TREES = "oga-isometric-trees/single/trees_128x64_no_shadow/trees_128x64_no_shadow-%d.png"
GRASS = "oga-grassland-sheets/sheet_ground_128x64_cloudy.png"
STYLIZED = "stylized-grassland/grassland_1x1.png"
CAVE = "oga-cave-extras/isometric-parts/%s.png"
LAND = "kenney-iso-landscape/PNG/landscapeTiles_%03d.png"

# OGA 그림 보정. 밝기 x1.3, 대비 x1.1, 채도 x1.2(미니어처 옆에서 어둡게 가라앉지 않게)
OGA = {"brightness": 1.3, "contrast": 1.1, "color": 1.2}
# 바위는 더 어두워 밝기를 더 올린다
ROCK = {"brightness": 1.9, "contrast": 1.0, "color": 0.8}
# Stylized Grassland 는 원래 밝아 약하게만
SOFT = {"brightness": 1.15, "contrast": 1.05, "color": 1.1}

# 참조 → 만드는 법.
#   floor: Kenney Landscape 평평한 블록(022 등은 비탈이라 안 된다). 윗면 마름모 132x66 이
#          (0,0) 에 있다
#   source/cell: 그림 파일과 시트 칸 (x, y, w, h). scale: 원본 → 192 칸 배율
#   foot: 발을 칸 중심에서 아래로 내리는 픽셀(192 칸 기준). hue: 색상 회전(도)
#   trunk: 발 x 를 줄기(맨 아래 줄)에 맞춘다(나무). 없으면 그림 폭의 가운데
SPECS = {
    "landscape/grass": {"floor": LAND % 75},
    "landscape/dirt": {"floor": LAND % 83},
    "landscape/sand": {"floor": LAND % 59},
    "landscape/water": {"floor": LAND % 66},
    # 나무 팩 id 83(활엽수, CC0 own creation). 128x64 칸 기준이라 x1.5 가 같은 칸이고,
    # 수관이 약 2칸이라 x0.45 로 한 칸 남짓에 맞춘다
    "trees/tree": {"source": TREES % 83, "scale": 0.45, "foot": 4, "enhance": OGA,
                   "trunk": True},
    # 덤불 id 19(CC0 EugeneKiver)
    "trees/bush": {"source": TREES % 19, "scale": 0.42, "foot": 6, "enhance": OGA},
    # 바위(grassland 시트 5열 5행), 128x64 칸 기준
    "grassland/rock": {"source": GRASS, "cell": (640, 640, 128, 128), "scale": 2.4,
                       "foot": 8, "enhance": ROCK},
    # 풀포기(stylized 8열 11행), 관목(9열 7행). 시트 칸 128x256, 128x64 칸 기준
    "stylized/grass_tuft": {"source": STYLIZED, "cell": (1024, 2816, 128, 256), "scale": 1.5,
                            "foot": 6, "enhance": SOFT},
    "stylized/shrub": {"source": STYLIZED, "cell": (1152, 1792, 128, 256), "scale": 1.6,
                       "foot": 6, "enhance": SOFT},
    # 수정. 64x32 칸 기준. 녹색을 옅은 푸른색으로 돌린다
    "cave/crystal": {"source": CAVE % "crystal03", "scale": 2.6, "foot": 6, "hue": 70,
                     "enhance": {"brightness": 1.1, "contrast": 1.0, "color": 0.6}},
}


def wanted_refs() -> list[str]:
    text = REGISTRY.read_text(encoding="utf-8")
    return sorted({f"{pack}/{name}" for pack, name in REF.findall(text)})


def enhance(image: Image.Image, spec: dict) -> Image.Image:
    alpha = image.getchannel("A")
    rgb = image.convert("RGB")
    if "hue" in spec:
        h, s, v = rgb.convert("HSV").split()
        shift = round(spec["hue"] * 255 / 360)
        h = h.point(lambda value: (value + shift) % 256)
        rgb = Image.merge("HSV", (h, s, v)).convert("RGB")
    values = spec.get("enhance", {})
    rgb = ImageEnhance.Brightness(rgb).enhance(values.get("brightness", 1.0))
    rgb = ImageEnhance.Contrast(rgb).enhance(values.get("contrast", 1.0))
    rgb = ImageEnhance.Color(rgb).enhance(values.get("color", 1.0))
    result = rgb.convert("RGBA")
    result.putalpha(alpha)
    return result


def make_floor(path: Path) -> Image.Image:
    """블록 윗면 마름모만 192x96 에 담는다. 마름모 밖(옆면)은 투명하게 한다."""
    image = Image.open(path).convert("RGBA").crop((0, 0, 132, 66))
    alpha = image.getchannel("A")
    for y in range(66):
        for x in range(132):
            if abs(x + 0.5 - 66) / 66 + abs(y + 0.5 - 33) / 33 > 1.02:
                alpha.putpixel((x, y), 0)
    image.putalpha(alpha)
    return image.resize((TILE_W, TILE_W // 2), Image.LANCZOS)


def clear_faint(image: Image.Image) -> Image.Image:
    """거의 투명한 픽셀(시트 칸 전체에 깔린 것, 축소 때 번진 것)을 지우고 그림 둘레로 자른다.
    남겨 두면 bbox 가 칸 끝까지 늘어나 발이 그림 아래 끝이 아니게 된다."""
    image.putalpha(image.getchannel("A").point(lambda value: 0 if value < ALPHA_MIN else value))
    return image.crop(image.getbbox())


def foot_x(image: Image.Image, trunk: bool) -> float:
    """발의 x. 나무(trunk)는 맨 아래 불투명 줄들(아래 6%)의 가운데라 수관이 기울어도
    줄기에 맞는다. 그 밖에는 그림 폭의 가운데다(바위 더미의 작은 조각에 끌려가지 않게)."""
    if not trunk:
        return image.width / 2
    alpha = image.getchannel("A")
    bottom = image.getbbox()[3]
    band = max(2, round(image.height * 0.06))
    xs = [x for y in range(bottom - band, bottom) for x in range(image.width)
          if alpha.getpixel((x, y)) > 128]
    return sum(xs) / len(xs) if xs else image.width / 2


def make_object(src: Path, spec: dict) -> Image.Image:
    image = Image.open(src).convert("RGBA")
    if "cell" in spec:
        x, y, w, h = spec["cell"]
        image = image.crop((x, y, x + w, y + h))
    image = clear_faint(image)
    scale = spec["scale"]
    image = image.resize((max(1, round(image.width * scale)), max(1, round(image.height * scale))),
                         Image.LANCZOS)
    image = clear_faint(enhance(image, spec))
    fx = foot_x(image, spec.get("trunk", False))
    # 발을 캔버스 가운데에 두도록 좌우 여백. 폭은 짝수, 192 이상
    half = max(TILE_W / 2, fx, image.width - fx)
    width = int(half) * 2 + 2
    depth = BELOW - spec.get("foot", 0)
    height = image.height + depth
    canvas = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    canvas.alpha_composite(image, (round(width / 2 - fx), 0))
    return canvas


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--src", type=Path, required=True)
    args = parser.parse_args()
    failed = 0
    for ref in wanted_refs():
        spec = SPECS.get(ref)
        if spec is None:
            print(f"만드는 법 없음: {ref}", file=sys.stderr)
            failed += 1
            continue
        pack, name = ref.split("/")
        src = args.src / spec.get("floor", spec.get("source"))
        if not src.exists():
            print(f"없음: {src}", file=sys.stderr)
            failed += 1
            continue
        image = make_floor(src) if "floor" in spec else make_object(src, spec)
        out = ASSETS / PACK_DIRS[pack] / f"{name}_S.png"
        out.parent.mkdir(parents=True, exist_ok=True)
        image.save(out, optimize=True)
        print(f"{ref}: {image.size[0]}x{image.size[1]}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
