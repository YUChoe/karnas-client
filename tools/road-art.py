#!/usr/bin/env python3
"""돌길 바닥 그림(godot/assets/road/)을 만든다. 외부에서 새로 받는 그림은 없다.

Kenney Isometric Miniature Dungeon(CC0, godot/assets/kenney/dungeon/)의 판석 바닥을 다시 칠한다.
색을 곱하지 않고 픽셀 밝기를 팔레트에 대응시켜, 판석 이음새와 음영은 남기고 색만 바꾼다.
타일은 칸을 꽉 채우므로 길 가장자리는 칸 경계를 따라 곧다.

- yellow*: 서쪽 큰길의 노란 돌길(`ground` 의 `=`)
- paving*: 다른 길(샛길, 여관 문 앞, 남북 길)의 보통 돌 포장(`#`)
- 접미사 없음: 온 판석, Worn: 고르지 않은 판석(stoneUneven), Cracked: 들뜬 판석(stoneTile)

사용법: python tools/road-art.py
"""

import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "godot/assets/kenney/dungeon"
OUT = ROOT / "godot/assets/road"
DIRS = "NESW"
# 쓰는 원본(tools/kenney-resize.py 가 이 참조를 읽어 dungeon 그림을 만든다)
SOURCES = ["dungeon/stone", "dungeon/stoneUneven", "dungeon/stoneTile"]
# 밝기 0 → 1 에 대응하는 색(어두운 이음새 → 밝은 판석 윗면)
PALETTES = {
    "yellow": [(0.0, (92, 58, 6)), (0.45, (196, 142, 18)), (0.75, (246, 196, 40)), (1.0, (255, 236, 120))],
    "paving": [(0.0, (44, 44, 46)), (0.5, (112, 110, 106)), (1.0, (184, 182, 176))],
}
# 노란 길 색 견본(`--yellow`). 기본은 PALETTES 의 yellow 다
YELLOWS = {
    "faded": [(0.0, (90, 62, 14)), (0.45, (186, 140, 36)), (0.75, (230, 188, 64)), (1.0, (248, 228, 136))],
    "pale": [(0.0, (84, 62, 24)), (0.45, (170, 134, 52)), (0.75, (212, 176, 84)), (1.0, (236, 216, 144))],
}
FULL = {"": "stone", "Worn": "stoneUneven", "Cracked": "stoneTile"}


def lerp_palette(stops, t):
    for (t0, c0), (t1, c1) in zip(stops, stops[1:]):
        if t <= t1:
            k = (t - t0) / (t1 - t0) if t1 > t0 else 0.0
            return tuple(int(a + (b - a) * k) for a, b in zip(c0, c1))
    return stops[-1][1]


def recolour(image: Image.Image, palette: str) -> Image.Image:
    out = image.copy()
    src, dst = image.load(), out.load()
    stops = PALETTES[palette]
    for y in range(image.height):
        for x in range(image.width):
            r, g, b, a = src[x, y]
            if a:
                lum = (0.299 * r + 0.587 * g + 0.114 * b) / 235.0
                dst[x, y] = lerp_palette(stops, min(1.0, lum)) + (a,)
    return out


def main() -> int:
    if "--yellow" in sys.argv:
        PALETTES["yellow"] = YELLOWS[sys.argv[sys.argv.index("--yellow") + 1]]
    OUT.mkdir(parents=True, exist_ok=True)
    count = 0
    for palette in PALETTES:
        for suffix, name in FULL.items():
            for d in DIRS:
                image = Image.open(SRC / f"{name}_{d}.png").convert("RGBA")
                recolour(image, palette).save(OUT / f"{palette}{suffix}_{d}.png", optimize=True)
                count += 1
    print(f"{count} tiles")
    return 0


if __name__ == "__main__":
    sys.exit(main())
