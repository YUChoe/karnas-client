#!/usr/bin/env python3
"""큰길 돌길 그림(godot/assets/road/)을 만든다. 외부에서 새로 받는 그림은 없다.

Kenney Isometric Miniature Dungeon(CC0, godot/assets/kenney/dungeon/)의 돌 바닥과 돌·흙 가장자리
타일에서 돌 부분만 골라 다시 칠한다. 이음새와 음영은 밝기로 남기고 색은 팔레트로 바꾼다(색을 곱하는
것이 아니라 밝기를 팔레트에 대응시킨다). 가장자리 타일은 흙 부분을 투명하게 지워 어느 바닥 위에도
겹쳐 깔 수 있게 한다.

- yellow*: 서쪽 큰길의 노란 돌길. 온 돌, 닳은 돌(stoneUneven), 들뜬 돌(stoneTile)
- grey*: 다른 길(샛길, 남북 길)의 잿빛 돌
- <색><가장자리>: stoneSide·stoneSideUneven·stoneLeft·stoneRight·stoneCorner 의 돌 부분

사용법: python tools/road-art.py
"""

import sys
from pathlib import Path

from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "godot/assets/kenney/dungeon"
OUT = ROOT / "godot/assets/road"
DIRS = "NESW"
# 쓰는 원본(tools/kenney-resize.py 가 이 참조를 읽어 dungeon 그림을 만든다)
SOURCES = ["dungeon/stone", "dungeon/stoneUneven", "dungeon/stoneTile", "dungeon/stoneSide",
           "dungeon/stoneSideUneven", "dungeon/stoneLeft", "dungeon/stoneRight", "dungeon/stoneCorner"]
# 밝기 0 → 1 에 대응하는 색(어두운 이음새 → 밝은 돌 윗면)
PALETTES = {
    "yellow": [(0.0, (92, 58, 6)), (0.45, (196, 142, 18)), (0.75, (246, 196, 40)), (1.0, (255, 236, 120))],
    "grey": [(0.0, (46, 48, 54)), (0.5, (118, 120, 126)), (1.0, (196, 198, 202))],
}
FULL = {"": "stone", "Worn": "stoneUneven", "Cracked": "stoneTile"}
EDGES = ["stoneSide", "stoneSideUneven", "stoneLeft", "stoneRight", "stoneCorner"]
# 돌과 흙을 가르는 채도. 사암 돌은 약 0.29, 흙은 약 0.43 이다
SAT_SPLIT = 0.36


def lerp_palette(stops, t):
    for (t0, c0), (t1, c1) in zip(stops, stops[1:]):
        if t <= t1:
            k = (t - t0) / (t1 - t0) if t1 > t0 else 0.0
            return tuple(int(a + (b - a) * k) for a, b in zip(c0, c1))
    return stops[-1][1]


def stone_mask(image: Image.Image) -> Image.Image:
    """돌 픽셀 255, 흙 0. 채도로 가르고 중간값 거르기로 낱점을 지운다"""
    mask = Image.new("L", image.size, 0)
    src, dst = image.load(), mask.load()
    for y in range(image.height):
        for x in range(image.width):
            r, g, b, a = src[x, y]
            if a < 16:
                continue
            hi = max(r, g, b)
            sat = (hi - min(r, g, b)) / hi if hi else 0.0
            dst[x, y] = 255 if sat < SAT_SPLIT else 0
    return mask.filter(ImageFilter.MedianFilter(5))


def recolour(image: Image.Image, palette, mask: Image.Image | None) -> Image.Image:
    out = image.copy()
    src, dst = image.load(), out.load()
    keep = mask.load() if mask is not None else None
    stops = PALETTES[palette]
    for y in range(image.height):
        for x in range(image.width):
            r, g, b, a = src[x, y]
            if a == 0:
                continue
            if keep is not None and keep[x, y] < 128:
                dst[x, y] = (0, 0, 0, 0)
                continue
            lum = (0.299 * r + 0.587 * g + 0.114 * b) / 235.0
            dst[x, y] = lerp_palette(stops, min(1.0, lum)) + (a,)
    return out


def main() -> int:
    OUT.mkdir(parents=True, exist_ok=True)
    count = 0
    for palette in PALETTES:
        for suffix, name in FULL.items():
            for d in DIRS:
                image = Image.open(SRC / f"{name}_{d}.png").convert("RGBA")
                recolour(image, palette, None).save(OUT / f"{palette}{suffix}_{d}.png", optimize=True)
                count += 1
        for name in EDGES:
            for d in DIRS:
                image = Image.open(SRC / f"{name}_{d}.png").convert("RGBA")
                edge = name[len("stone"):]
                recolour(image, palette, stone_mask(image)).save(
                    OUT / f"{palette}{edge}_{d}.png", optimize=True)
                count += 1
    print(f"{count}장")
    return 0


if __name__ == "__main__":
    sys.exit(main())
