#!/usr/bin/env python3
"""홀로 선 돌 아치 그림(godot/assets/ruin/)을 만든다. 외부에서 새로 받는 그림은 없다.

Kenney Isometric Miniature Dungeon(CC0, godot/assets/kenney/dungeon/)의 벽 조각 셋을 방의 벽과 같은 방법으로
(`RoomArt.draw_piece` 의 raise) 밑선은 두고 높이만 늘린다. 세 칸에 나란히 놓으면 양 끝이 무너진 아치 하나가 된다.

    python tools/ruin-art.py
"""

import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "godot/assets/kenney/dungeon"
OUT = ROOT / "godot/assets/ruin"
PIECES = {"archLeft": "stoneWallBrokenLeft", "archMiddle": "stoneWallArchway", "archRight": "stoneWallBrokenRight"}
RAISE = 1.45


def raised(image, letter):
    """세로줄마다 벽 밑선(칸 변을 따라 기운 선)을 기준으로 늘린다."""
    slope = 0.5 if letter in "SN" else -0.5
    base = 288 if letter in "SE" else 384
    out = Image.new("RGBA", image.size)
    for x in range(image.width):
        foot = base + slope * (x - 96)
        column = image.crop((x, 0, x + 1, image.height))
        matrix = (1, 0, 0, 0, 1 / RAISE, foot - foot / RAISE)
        out.paste(column.transform(column.size, Image.AFFINE, matrix, Image.BICUBIC), (x, 0))
    return out


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for name, source in PIECES.items():
        for letter in "NESW":
            image = Image.open(SRC / f"{source}_{letter}.png").convert("RGBA")
            raised(image, letter).save(OUT / f"{name}_{letter}.png", optimize=True)
    print(f"{len(PIECES) * 4} images")
    return 0


if __name__ == "__main__":
    sys.exit(main())
