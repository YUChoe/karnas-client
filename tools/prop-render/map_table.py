#!/usr/bin/env python3
"""지도를 펼친 탁자 그림(item 271). 미니어처 서재 팩의 긴 탁자(`library/longTable`)에 직접 그린 지도를 얹는다.

탁자 그림은 그대로 두고 상판 네 모서리에 맞춰 지도를 기울여 붙이므로 모양·색·크기가 `prop/table` 과 같다.
지도에는 읽을 수 있는 글자나 지명이 없다. 같은 입력이면 같은 그림이 나온다.

    python tools/prop-render/map_table.py      # godot/assets/shapes/mapTable_<N|E|S|W>.png
"""

import math
import random
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
ASSETS = ROOT / "godot" / "assets"
SIZE = (192, 384)
ZOOM = 8

# 상판의 네 모서리(뒤, 오른쪽, 앞, 왼쪽). 긴 탁자 그림에서 잰 화면 좌표
TOPS = {
    "N": ((75, 281), (150, 318), (119.5, 333), (44.5, 296)),
    "E": ((116.6, 281), (147.5, 296), (72.6, 334), (41.7, 319)),
    "S": ((73, 279.6), (147.5, 316.4), (116.5, 331.4), (42, 294.6)),
    "W": ((120, 279.6), (150.6, 294.8), (75, 331.8), (44.4, 316.4)),
}
# 탁자를 돌리면 지도도 함께 돈다: 지도의 왼쪽 위 모서리가 놓이는 상판 모서리
TURN = {"N": 0, "E": 1, "S": 2, "W": 3}

PAPER = (226, 203, 152)
PAPER_DARK = (176, 142, 88)
INK = (74, 50, 32)
SEA = (112, 148, 150)
FOREST = (110, 124, 66)
RED = (168, 42, 30)

W, H = 1000, 408
LEFT, RIGHT, TOP, BOTTOM = 70, 930, 26, 382


def wave(points, rng, size):
    """꺾은선을 잘게 나눠 손으로 그은 듯 흔든다."""
    out = []
    for (x0, y0), (x1, y1) in zip(points, points[1:]):
        n = max(2, int(math.hypot(x1 - x0, y1 - y0) / 14))
        for i in range(n):
            t = i / n
            out.append((x0 + (x1 - x0) * t + rng.uniform(-size, size), y0 + (y1 - y0) * t + rng.uniform(-size, size)))
    return out + [points[-1]]


def peak(draw, x, y, s):
    draw.polygon([(x - s, y), (x, y - s * 1.35), (x + s, y)], fill=(196, 170, 120))
    draw.polygon([(x, y - s * 1.35), (x + s, y), (x + s * 0.15, y)], fill=(122, 92, 58))
    draw.line([(x - s, y), (x, y - s * 1.35), (x + s, y)], fill=INK, width=9)


def map_sheet():
    """펼친 지도 한 장(투명 바탕). 바다, 산줄기, 강, 숲, 성곽 표시, 붉은 길. 양 끝은 덜 펴져 말려 있다."""
    rng = random.Random(271)
    image = Image.new("RGBA", (W, H))
    mask = Image.new("L", (W, H))
    edge = wave([(LEFT, TOP), (RIGHT, TOP), (RIGHT, BOTTOM), (LEFT, BOTTOM), (LEFT, TOP)], rng, 3)
    ImageDraw.Draw(mask).polygon(edge, fill=255)
    paper = Image.new("RGBA", (W, H), PAPER + (255,))
    draw = ImageDraw.Draw(paper)
    # 바다와 해안선(아래 오른쪽)
    coast = wave([(620, H), (650, 330), (720, 300), (760, 235), (850, 215), (W, 150)], rng, 5)
    draw.polygon(coast + [(W, H)], fill=SEA)
    draw.line(coast, fill=INK, width=9)
    # 강
    river = wave([(330, 130), (400, 185), (470, 190), (560, 255), (655, 325)], rng, 4)
    draw.line(river, fill=SEA, width=15, joint="curve")
    # 숲
    for _ in range(26):
        x, y = rng.gauss(300, 55), rng.gauss(300, 24)
        draw.ellipse((x - 15, y - 13, x + 15, y + 13), fill=FOREST)
    # 산줄기(왼쪽 위에서 가운데로)
    for x, y, s in ((170, 150, 38), (235, 120, 44), (305, 118, 40), (195, 215, 34), (375, 105, 32)):
        peak(draw, x, y, s)
    # 성곽 표시와 붉은 길, 표적
    draw.rectangle((560, 96, 622, 142), fill=(150, 116, 76), outline=INK, width=9)
    for x in (560, 583, 606):
        draw.rectangle((x, 80, x + 16, 100), fill=INK)
    route = wave([(560, 140), (500, 160), (440, 235), (360, 230), (262, 172)], rng, 2)
    for a, b in zip(route[::2], route[1::2]):
        draw.line([a, b], fill=RED, width=13)
    for dx in (-1, 1):
        draw.line([(236 - 20 * dx, 146), (236 + 20 * dx, 186)], fill=RED, width=14)
    # 테두리 줄, 접힌 자국
    draw.rectangle((LEFT + 44, TOP + 18, RIGHT - 44, BOTTOM - 18), outline=(120, 86, 50), width=6)
    shade = Image.new("L", (W, H), 255)
    s_draw = ImageDraw.Draw(shade)
    for x in (357, 643):
        s_draw.rectangle((x, 0, x + 60, H), fill=226)
        s_draw.line([(x, 0), (x, H)], fill=170, width=5)
    # 말린 양 끝: 원통처럼 밝았다가 어두워진다
    for side in (0, 1):
        for i in range(46):
            t = i / 45
            x = LEFT + i if side == 0 else RIGHT - i
            s_draw.line([(x, 0), (x, H)], fill=int(150 + 105 * math.sin(math.pi * min(1, t * 1.25))))
        x = LEFT + 47 if side == 0 else RIGHT - 47
        s_draw.line([(x, 0), (x, H)], fill=120, width=7)
    # 낡은 가장자리
    worn = mask.filter(ImageFilter.GaussianBlur(16)).point(lambda v: max(0, min(255, int((v - 120) * 2.1))))
    paper = Image.composite(paper, Image.blend(paper, Image.new("RGBA", (W, H), PAPER_DARK + (255,)), 0.6), worn)
    rgb = ImageChops.multiply(paper.convert("RGB"), Image.merge("RGB", (shade,) * 3))
    image.paste(rgb, (0, 0), mask)
    return image


def lay(sheet, corners, lift=0.0):
    """상판의 네 모서리에 맞춰 기울인다. 평행사변형이라 아핀 변환이면 된다."""
    (x0, y0), (x1, y1), _, (x3, y3) = [(x * ZOOM, (y - lift) * ZOOM) for x, y in corners]
    a, b, c, d = (x1 - x0) / W, (x3 - x0) / H, (y1 - y0) / W, (y3 - y0) / H
    det = a * d - b * c
    data = (d / det, -b / det, (b * y0 - d * x0) / det, -c / det, a / det, (c * x0 - a * y0) / det)
    big = sheet.transform((SIZE[0] * ZOOM, SIZE[1] * ZOOM), Image.AFFINE, data, Image.BICUBIC)
    return big.resize(SIZE, Image.LANCZOS)


def main():
    sheet = map_sheet()
    for letter, top in TOPS.items():
        table = Image.open(ASSETS / "kenney" / "library" / ("longTable_%s.png" % letter)).convert("RGBA")
        turn = TURN[letter]
        corners = top[turn:] + top[:turn]
        art = lay(sheet, corners, 0.8)
        shadow = Image.new("RGBA", SIZE, (30, 18, 10, 255))
        shadow.putalpha(lay(sheet, corners, -0.6).getchannel("A").point(lambda v: v * 150 // 255))
        table.alpha_composite(shadow)
        table.alpha_composite(art)
        out = ASSETS / "shapes" / ("mapTable_%s.png" % letter)
        table.save(out, optimize=True)


if __name__ == "__main__":
    main()
