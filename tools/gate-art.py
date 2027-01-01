#!/usr/bin/env python3
"""큰 성문 그림(godot/assets/gate/)을 만든다. 외부에서 새로 받는 그림은 없다.

Kenney Isometric Miniature Dungeon 의 돌 벽(stoneWall)과 Farm 의 판자 벽(woodWall, 둘 다 CC0)에서 면을 떼어
다섯 칸짜리 성문 한 채로 다시 쌓는다: 벽보다 높은 몸채, 두 칸 너비의 아치 통로, 안쪽 벽으로 젖힌 철 띠 두른 문짝 둘,
들어 올린 쇠창살, 양옆의 탑. 높이는 방의 벽과 같은 방법(`WallSets.WALL_SCALE`)으로 늘려 옆 벽과 돌 줄이 맞는다.

    python tools/gate-art.py

좌표: U 는 벽을 따라간 거리(칸 하나가 96), Z 는 바닥에서 잰 높이, t 는 벽 뒷면에서 방 안쪽으로 나온 깊이.
화면에서는 x = U + t, 밑선에서 잰 높이 h = Z - t 다. 가운데 칸 중심이 x = 0 이다.
"""

import math
import sys
from pathlib import Path

from PIL import Image, ImageOps

ROOT = Path(__file__).resolve().parent.parent
ASSETS = ROOT / "godot/assets"
OUT = ASSETS / "gate"
RAISE = 1.45
CELL = 96
SIZE = (576, 660)
# 칸 중심은 그림 아래에서 네 칸 높이(48 x 4) 위다. `KenneyArt.PROPS` 의 tiles 4 와 같다
FOOT = (288, SIZE[1] - 192)
WALL_TOP = 117  # 돌 벽 앞면의 높이
WALL_DEPTH = 21
COURSES = (39, 78)  # 높이를 늘릴 때 되풀이하는 돌 두 줄
EXTRA = 78
CENTRE, HALF = -48, 96  # 통로의 가운데와 반너비(두 칸)
SPRING, RISE = 92, 66  # 아치가 시작하는 높이와 솟은 높이
BODY, LEAF, TOWER = WALL_DEPTH + 7, WALL_DEPTH + 13, WALL_DEPTH + 21
LEFT, RIGHT = -288, 192  # 다섯 칸
IRON = (74, 78, 86)


def scaled(colour, factor):
    return tuple(max(0, min(255, round(c * factor))) for c in colour[:3]) + (255,)


class Stone:
    """편 벽 그림에서 앞면, 옆면, 윗면의 색을 집는다."""

    def __init__(self, image):
        self.pixels = image.load()

    def at(self, x, h):
        """밑선이 반 픽셀씩 기울어 있어 위아래 두 픽셀을 섞는다."""
        y = 336 - 0.5 * x - h
        row = math.floor(y)
        if not (0 <= x < 192 and 0 <= row < 383):
            return None
        pair = [self.pixels[x, row], self.pixels[x, row + 1]]
        if min(c[3] for c in pair) < 200:
            return None
        return tuple(round(a + (b - a) * (y - row)) for a, b in zip(*pair))

    def height(self, z, extra):
        low, high = COURSES
        if z < high:
            return z
        return low + (z - low) % (high - low) if z < high + extra else z - extra

    def front(self, u, z, extra):
        z = self.height(z, extra)
        # 조각 양 끝의 어두운 가장자리는 쓰지 않는다
        x = min(max((23 if z < WALL_DEPTH else 21) + u % CELL, 24), 113)
        return self.at(x, min(z, WALL_TOP - 1) - WALL_DEPTH) or self.at(60, 40)

    def side(self, t, z, extra):
        t = 2 + t % (WALL_DEPTH - 4)
        return self.at(t, min(self.height(z, extra), WALL_TOP - 4) - t) or self.at(12, 40)

    def top(self, u, t):
        t = 2 + t % (WALL_DEPTH - 4)
        return self.at(4 + t + u % 26, WALL_TOP - 1 - t) or self.at(30, 100)


class Canvas:
    """편 좌표(x, h)의 그림."""

    def __init__(self):
        self.image = Image.new("RGBA", SIZE)
        self.pixels = self.image.load()

    def put(self, x, h, colour):
        px, py = x + FOOT[0], 400 - h
        if colour and 0 <= px < SIZE[0] and 0 <= py < SIZE[1]:
            self.pixels[px, py] = colour

    def finish(self):
        """밑선을 기울이고 높이를 늘린다."""
        out = Image.new("RGBA", SIZE)
        for px in range(SIZE[0]):
            foot = FOOT[1] - 48 - 0.5 * (px - FOOT[0])
            column = self.image.crop((px, 0, px + 1, SIZE[1]))
            matrix = (1, 0, 0, 0, 1 / RAISE, 400 - foot / RAISE)
            out.paste(column.transform(column.size, Image.AFFINE, matrix, Image.BICUBIC), (px, 0))
        return out


def arch_top(u, margin=0):
    d = (u - CENTRE) / (HALF + margin)
    return SPRING + (RISE + margin) * math.sqrt(1 - d * d) if abs(d) < 1 else -1


def block(canvas, stone, u0, u1, z0, z1, depth, extra, hole=False):
    """돌 덩이 하나. 윗면, 왼쪽 옆면, 앞면 순으로 칠한다."""
    for t in range(depth):
        for u in range(u0, u1):
            canvas.put(u + t, z1 - t, stone.top(u, t))
        for z in range(z0, z1):
            canvas.put(u0 + t, z - t, scaled(stone.side(t, z, extra), 0.92))
    for u in range(u0, u1):
        for z in range(z0, z1):
            if hole and z < arch_top(u):
                continue
            colour = stone.front(u, z, extra)
            if hole:
                colour = voussoir(colour, u, z)
            canvas.put(u + depth, z - depth, colour)


def voussoir(colour, u, z):
    """아치 둘레의 쐐기돌. 벽돌 무늬 위에 둥근 띠와 이음매를 새긴다."""
    ring = 17
    if z < SPRING or z >= arch_top(u, ring):
        return colour
    angle = math.atan2((z - SPRING) / RISE, (u - CENTRE) / HALF)
    step = angle * 13 / math.pi
    edge = arch_top(u, ring) - z < 2.2 or abs(step - round(step)) < 0.045
    tone = 0.62 if edge else 1.06 + 0.07 * (-1) ** math.floor(step)
    return scaled(colour, tone)


def passage(canvas, stone, extra):
    """통로 안쪽: 들어 올린 쇠창살과 오른쪽 안벽. 트인 곳은 비운다."""
    for u in range(CENTRE - HALF, CENTRE + HALF + 1):
        for z in range(0, SPRING + RISE + 1):
            if z >= arch_top(u):
                continue
            for back in range(1, BODY + 1):
                bu, bz = u + back, z - back
                if bz < 0:
                    break
                if bz >= arch_top(bu) or abs(bu - CENTRE) >= HALF:
                    lean = max(0.0, (bz - SPRING) / RISE)
                    canvas.put(u + BODY, z - BODY, scaled(stone.side(BODY - back, bz, extra), 0.86 - 0.5 * lean))
                    break
                if back == BODY // 2:
                    colour = portcullis(bu, bz)
                    if colour:
                        canvas.put(u + BODY, z - BODY, colour)
                        break


def portcullis(u, z):
    """아치 꼭대기에 걸린 쇠창살. 세로 살의 끝이 뾰족하다."""
    offset = (u - CENTRE + 200) % 20 - 10
    low = SPRING + RISE - 40
    if abs(offset) <= min(2.5, (z - low) / 3):
        return scaled(IRON, 1.15 if offset < 0 else 0.7)
    return scaled(IRON, 0.85) if low + 15 <= z < low + 20 else None


def leaf(canvas, wood, hinge, sign):
    """벽에 젖혀 붙인 문짝. hinge 에서 sign 쪽으로 반너비만큼 뻗고, 위는 아치의 반쪽 모양이다."""
    def crest(d):
        return SPRING + RISE * math.sqrt(max(0.0, 1 - ((HALF - d) / HALF) ** 2)) - 5

    width = HALF - 4
    for d in range(2, width):
        u = hinge + sign * d - (1 if sign < 0 else 0)
        for z in range(5, int(crest(d))):
            canvas.put(u + LEAF, z - LEAF, leaf_colour(wood, d, z, width, crest(d)))
            if (sign < 0 and d == width - 1) or (sign > 0 and d == 2):
                for t in range(BODY, LEAF):
                    canvas.put(u + t, z - t, scaled(IRON, 0.55))


def leaf_colour(wood, d, z, width, top):
    rim = min(d - 2, width - 1 - d, z - 5, top - z)
    strap = next((z - s for s in (18, 58, 98, 134) if 0 <= z - s < 13), None)
    if rim < 6:
        return scaled(IRON, 1.25 if rim < 1 else 0.95)
    if strap is not None:
        rivet = math.hypot((d % 16) - 8, strap - 6)
        if rivet < 2.6:
            return scaled(IRON, 1.9 if (d % 16) < 8 and strap > 6 else 1.35)
        return scaled(IRON, 1.3 if strap == 12 else 0.6 if strap == 0 else 1.0)
    plank = wood.pixels[24 + z % 60, 336 - (24 + z % 60) // 2 - 12 - d % 66]
    seam = d % 15
    return scaled(plank, 0.55 if seam == 0 else 1.18 if seam == 1 else 1.0)


def build(letter):
    mirrored = letter == "S"
    def source(name):
        image = Image.open(ASSETS / f"kenney/{name}_{letter}.png").convert("RGBA")
        return Stone(ImageOps.mirror(image) if mirrored else image)

    stone, wood = source("dungeon/stoneWall"), source("farm/woodWall")
    canvas = Canvas()
    top = WALL_TOP + EXTRA
    # 먼 탑, 몸채, 가까운 탑 순으로 겹친다
    def tower(u0):
        block(canvas, stone, u0, u0 + 48, 0, top + 8, TOWER, EXTRA + 8)
    tower(RIGHT - 48)
    block(canvas, stone, LEFT + 40, RIGHT - 48, 0, top, BODY, EXTRA, hole=True)
    passage(canvas, stone, EXTRA)
    leaf(canvas, wood, CENTRE + HALF, 1)
    leaf(canvas, wood, CENTRE - HALF, -1)
    tower(LEFT)
    image = canvas.finish()
    return ImageOps.mirror(image) if mirrored else image


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for letter in "ES":
        build(letter).save(OUT / f"greatGate_{letter}.png", optimize=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
