#!/usr/bin/env python3
"""코볼드 굴(item 173 C5) 그림을 만든다. 외부 그림을 받지 않고 저장소 안 그림만 쓴다.

- 동굴 벽 조각: Kenney Isometric Miniature Dungeon(CC0)의 돌 벽 조각(godot/assets/kenney/dungeon/)
  을 바위로 바꾼다. 벽돌 줄눈을 지우고(중앙값 흐림), 바위 색과 얼룩을 입히고, 윗선을 들쭉날쭉하게
  깎고, 금을 긋는다. 네 방향 파일을 그대로 따라 만든다.
- 동굴 바닥: 같은 팩의 고르지 않은 돌 바닥(stoneUneven)을 같은 방식으로 어두운 바위 바닥으로 바꾼다.
- 사물(버섯 기둥, 뼈 무더기, 올무 둘, 새벽빛 기둥, 알바 돌상, 발톱 자국): 코드로 그린다.

결과는 godot/assets/den/<이름>_<N|E|S|W>.png 이다(사물은 _S 하나). 그림 규격은 Kenney 미니어처와 같다.
192x384, 칸 중심은 (96, 336), 칸 마름모 폭 192·높이 96, 캐릭터 키(화면 60px)는 그림에서 120px 다
(`KenneyArt.draw` 가 절반으로 그린다). 크기는 `PropScales` 기준 표에 맞춘다.
같은 입력이면 같은 결과다(난수 씨앗 고정).

사용법:
  python tools/den-art.py            # 만들기
  python tools/den-art.py --preview <png>   # 만든 그림을 한 장에 모아 본다
"""

import argparse
import math
import random
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
DUNGEON = ROOT / "godot/assets/kenney/dungeon"
OUT = ROOT / "godot/assets/den"
SIZE = (192, 384)
DIRS = "NESW"
# 2배로 그려 줄인다(가장자리 부드럽게)
SS = 2
FOOT = (96 * SS, 336 * SS)
# 칸 한 변을 세운 높이(그림 px). 화면 58.8px 의 두 배
EDGE_H = 117.6 * SS

# 동굴 벽 조각: 결과 이름 → (원본 Dungeon 조각, 씨앗, 윗선 깎기 깊이)
WALLS = {
    "caveWall": ("stoneWall", 11, 16),
    "caveWallAged": ("stoneWallAged", 12, 20),
    "caveWallBroken": ("stoneWallBroken", 13, 10),
    "caveWallCorner": ("stoneWallCorner", 14, 14),
    "caveWallArchway": ("stoneWallArchway", 15, 10),
    "caveWallLow": ("stoneWallHalf", 16, 8),
    "caveWallLowB": ("stoneWallTop", 17, 8),
}
FLOORS = {
    "caveFloor": ("stoneUneven", 21),
}
# 바위 색 두 가지(얼룩으로 섞는다). 원본 사암 밝기 170 을 1 로 본다
ROCK_A = (104, 96, 90)
ROCK_B = (86, 84, 88)
FLOOR_A = (92, 84, 76)
FLOOR_B = (76, 72, 70)
SANDSTONE_REF = 170.0


def value_noise(size: tuple[int, int], cell: int, rng: random.Random) -> Image.Image:
    """0..255 값 잡음(작은 격자를 부드럽게 키운다)."""
    w, h = size
    small = Image.new("L", (w // cell + 3, h // cell + 3))
    small.putdata([rng.randint(0, 255) for _ in range(small.width * small.height)])
    big = small.resize((small.width * cell, small.height * cell), Image.BICUBIC)
    return big.crop((cell, cell, cell + w, cell + h))


def lerp(a: tuple, b: tuple, t: float) -> tuple:
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(len(a)))


def clamp8(value: float) -> int:
    return max(0, min(255, int(round(value))))


def rockify(src: Image.Image, seed: int, rough: int, colours: tuple, floor: bool) -> Image.Image:
    """사암 조각을 바위로 바꾼다. 면의 밝기(빛 방향)는 남기고 벽돌 줄눈을 지운다."""
    rng = random.Random(seed)
    src = src.convert("RGBA")
    w, h = src.size
    alpha = src.getchannel("A")
    smooth = src.convert("L").filter(ImageFilter.MedianFilter(7)).filter(ImageFilter.GaussianBlur(1.2))
    fine = value_noise(src.size, 7, rng)
    blot = value_noise(src.size, 22, rng)
    cracks = _crack_mask(src.size, alpha, rng, 3 if floor else 5)
    a_px, s_px, f_px, b_px, c_px = alpha.load(), smooth.load(), fine.load(), blot.load(), cracks.load()
    # 열마다 맨 위 불투명 줄. 윗선을 잡음만큼 깎는다(바닥은 깎지 않는다)
    tops = [next((y for y in range(h) if a_px[x, y] > 128), h) for x in range(w)]
    edge = [0.0] * w
    if not floor:
        line = value_noise((w, 1), 9, rng).load()
        bumps = value_noise((w, 1), 3, rng).load()
        edge = [rough * (0.65 * line[x, 0] + 0.35 * bumps[x, 0]) / 255.0 for x in range(w)]
    out = Image.new("RGBA", src.size)
    o_px = out.load()
    for y in range(h):
        for x in range(w):
            a = a_px[x, y]
            if a == 0:
                continue
            cut = tops[x] + edge[x]
            if y < cut:
                continue
            shade = s_px[x, y] / SANDSTONE_REF
            grain = 0.86 + 0.26 * f_px[x, y] / 255.0
            base = lerp(colours[0], colours[1], b_px[x, y] / 255.0)
            k = shade * grain
            # 깎인 윗선 바로 아래는 밝게(바위 모서리), 금은 어둡게
            if not floor and y < cut + 3:
                k *= 1.18
            if c_px[x, y] > 0:
                k *= 0.55
            o_px[x, y] = (clamp8(base[0] * k), clamp8(base[1] * k), clamp8(base[2] * k), a)
    return out


def _crack_mask(size: tuple[int, int], alpha: Image.Image, rng: random.Random, count: int) -> Image.Image:
    """불투명한 곳을 지나는 가는 금 몇 줄."""
    mask = Image.new("L", size)
    draw = ImageDraw.Draw(mask)
    box = alpha.point(lambda v: 255 if v > 128 else 0).getbbox()
    if box is None:
        return mask
    left, top, right, bottom = box
    for _ in range(count):
        x = rng.uniform(left + 8, right - 8)
        y = rng.uniform(top + 20, bottom - 20)
        points = [(x, y)]
        for _ in range(rng.randint(3, 6)):
            x += rng.uniform(-7, 7)
            y += rng.uniform(4, 10)
            points.append((x, y))
        draw.line(points, fill=255, width=1)
    return ImageChops.multiply(mask, alpha.point(lambda v: 255 if v > 200 else 0))


def make_walls() -> list[Path]:
    paths = []
    for name, (source, seed, rough) in WALLS.items():
        for i, letter in enumerate(DIRS):
            src = Image.open(DUNGEON / f"{source}_{letter}.png")
            out = rockify(src, seed * 10 + i, rough, (ROCK_A, ROCK_B), floor=False)
            paths.append(save(out, f"{name}_{letter}"))
    for name, (source, seed) in FLOORS.items():
        src = Image.open(DUNGEON / f"{source}_S.png")
        out = rockify(src, seed, 0, (FLOOR_A, FLOOR_B), floor=True)
        paths.append(save(out, f"{name}_S"))
    return paths


# --- 코드 그리기 사물 ---------------------------------------------------------------------


def canvas() -> Image.Image:
    return Image.new("RGBA", (SIZE[0] * SS, SIZE[1] * SS))


def finish(image: Image.Image) -> Image.Image:
    return image.resize(SIZE, Image.LANCZOS)


def iso(u: float, v: float, h: float) -> tuple[float, float]:
    """칸 좌표(u, v: -0.5..0.5, h: 칸 한 변 높이 단위) → 그림 좌표(2배)."""
    return (FOOT[0] + (u - v) * 96 * SS, FOOT[1] + (u + v) * 48 * SS - h * EDGE_H)


def shade(colour: tuple, k: float, alpha: int = 255) -> tuple:
    return (clamp8(colour[0] * k), clamp8(colour[1] * k), clamp8(colour[2] * k), alpha)


def soft_ellipse(image: Image.Image, centre: tuple, rx: float, ry: float, colour: tuple, blur: float) -> None:
    layer = Image.new("RGBA", image.size)
    ImageDraw.Draw(layer).ellipse(
        (centre[0] - rx, centre[1] - ry, centre[0] + rx, centre[1] + ry), fill=colour)
    image.alpha_composite(layer.filter(ImageFilter.GaussianBlur(blur)))


def masked(image: Image.Image, layer: Image.Image, mask: Image.Image) -> None:
    """layer 를 mask 안에서만 얹는다."""
    clipped = layer.copy()
    clipped.putalpha(ImageChops.multiply(layer.getchannel("A"), mask))
    image.alpha_composite(clipped)


def box(draw: ImageDraw.ImageDraw, u0, u1, v0, v1, h0, h1, colour: tuple) -> None:
    """칸 축에 맞춘 상자. 보이는 면은 윗면, +u 면(오른쪽 앞), +v 면(왼쪽 앞)이다."""
    draw.polygon([iso(u1, v0, h0), iso(u1, v1, h0), iso(u1, v1, h1), iso(u1, v0, h1)], fill=shade(colour, 0.62))
    draw.polygon([iso(u0, v1, h0), iso(u1, v1, h0), iso(u1, v1, h1), iso(u0, v1, h1)], fill=shade(colour, 0.82))
    draw.polygon([iso(u0, v0, h1), iso(u1, v0, h1), iso(u1, v1, h1), iso(u0, v1, h1)], fill=shade(colour, 1.0))


def grain(image: Image.Image, seed: int, strength: float) -> Image.Image:
    """불투명한 곳에 얼룩을 곱한다."""
    rng = random.Random(seed)
    noise = value_noise(image.size, 4, rng)
    out = image.copy()
    px, n_px = out.load(), noise.load()
    for y in range(out.height):
        for x in range(out.width):
            r, g, b, a = px[x, y]
            if a:
                k = 1.0 - strength + 2 * strength * n_px[x, y] / 255.0
                px[x, y] = (clamp8(r * k), clamp8(g * k), clamp8(b * k), a)
    return out


def mushroom_pillar() -> Image.Image:
    """동굴 버섯 기둥. 굵은 대, 넓은 보랏빛 갓, 밑동의 작은 버섯."""
    image = canvas()
    fx, fy = FOOT
    soft_ellipse(image, (fx, fy + 4), 74, 30, (40, 34, 30, 170), 6)
    stalk_top, stalk_bottom = fy - 236, fy + 4
    mask = Image.new("L", image.size)
    ImageDraw.Draw(mask).polygon([(fx - 34, stalk_bottom), (fx - 23, stalk_top), (fx + 23, stalk_top),
                                  (fx + 34, stalk_bottom)], fill=255)
    ImageDraw.Draw(mask).ellipse((fx - 40, stalk_bottom - 24, fx + 40, stalk_bottom + 14), fill=255)
    stalk = Image.new("RGBA", image.size)
    s_draw = ImageDraw.Draw(stalk)
    for x in range(fx - 44, fx + 45):
        t = (x - (fx - 44)) / 88.0
        k = 0.72 + 0.42 * math.sin(math.pi * min(1.0, t * 1.25))
        s_draw.line([(x, stalk_top), (x, stalk_bottom + 20)], fill=shade((186, 174, 148), k))
    masked(image, grain(stalk, 31, 0.06), mask)
    # 대에 감긴 턱받이
    ring = Image.new("RGBA", image.size)
    ImageDraw.Draw(ring).ellipse((fx - 36, fy - 140, fx + 36, fy - 118), fill=(222, 212, 190, 255))
    ImageDraw.Draw(ring).ellipse((fx - 30, fy - 136, fx + 30, fy - 124), fill=(176, 164, 140, 255))
    image.alpha_composite(ring)
    # 갓: 아랫면(주름) → 윗면 둥근 지붕
    cap_y = fy - 252
    ImageDraw.Draw(image).ellipse((fx - 120, cap_y - 30, fx + 120, cap_y + 34), fill=(92, 66, 88, 255))
    for i in range(-100, 101, 12):
        ImageDraw.Draw(image).line([(fx + i * 0.3, cap_y + 22), (fx + i, cap_y + 2)], fill=(70, 50, 70, 255), width=2)
    cap_mask = Image.new("L", image.size)
    ImageDraw.Draw(cap_mask).pieslice((fx - 124, cap_y - 120, fx + 124, cap_y + 120), 180, 360, fill=255)
    ImageDraw.Draw(cap_mask).ellipse((fx - 124, cap_y - 26, fx + 124, cap_y + 14), fill=255)
    cap = Image.new("RGBA", image.size, (118, 82, 140, 255))
    soft_ellipse(cap, (fx + 70, cap_y + 10), 90, 80, (70, 46, 90, 255), 26)
    soft_ellipse(cap, (fx - 44, cap_y - 70), 56, 34, (176, 140, 196, 255), 22)
    c_draw = ImageDraw.Draw(cap)
    for sx, sy, r in [(-62, -50, 11), (-18, -88, 9), (28, -62, 12), (70, -30, 8), (-90, -12, 7), (8, -24, 7)]:
        c_draw.ellipse((fx + sx - r, cap_y + sy - r * 0.7, fx + sx + r, cap_y + sy + r * 0.7), fill=(226, 210, 232, 255))
    masked(image, grain(cap, 32, 0.05), cap_mask)
    # 밑동의 작은 버섯 둘
    for (ox, oy, scale) in [(-62, 18, 1.0), (54, 26, 0.8)]:
        x, y = fx + ox, fy + oy
        draw = ImageDraw.Draw(image)
        draw.rectangle((x - 5 * scale, y - 34 * scale, x + 5 * scale, y), fill=(200, 188, 162, 255))
        draw.pieslice((x - 22 * scale, y - 50 * scale, x + 22 * scale, y - 18 * scale), 180, 360, fill=(126, 88, 146, 255))
        draw.ellipse((x - 9 * scale, y - 46 * scale, x - 1 * scale, y - 40 * scale), fill=(210, 190, 220, 255))
    return finish(image)


def _bone(draw: ImageDraw.ImageDraw, p: tuple, q: tuple, width: float) -> None:
    """뼈 하나: 몸통 선과 양 끝의 두 혹. 그림자 → 몸 → 밝은 줄 순서다."""
    for offset, colour, grow in [((2, 4), (120, 108, 86, 255), 3), ((0, 0), (226, 216, 190, 255), 0)]:
        a = (p[0] + offset[0], p[1] + offset[1])
        b = (q[0] + offset[0], q[1] + offset[1])
        draw.line([a, b], fill=colour, width=int(width + grow))
        dx, dy = b[0] - a[0], b[1] - a[1]
        length = math.hypot(dx, dy) or 1.0
        nx, ny = -dy / length * width * 0.45, dx / length * width * 0.45
        r = width * 0.62 + grow * 0.5
        for end in (a, b):
            for side in (1, -1):
                cx, cy = end[0] + nx * side, end[1] + ny * side
                draw.ellipse((cx - r, cy - r, cx + r, cy + r), fill=colour)
    draw.line([(p[0] - 1, p[1] - 3), (q[0] - 1, q[1] - 3)], fill=(244, 238, 222, 255), width=max(1, int(width * 0.25)))


def bone_pile() -> Image.Image:
    """뼈 무더기: 흩어진 긴 뼈들과 주둥이가 긴 작은 해골."""
    image = canvas()
    fx, fy = FOOT
    soft_ellipse(image, (fx, fy + 6), 120, 52, (44, 36, 30, 150), 10)
    draw = ImageDraw.Draw(image)
    bones = [((-96, 20), (-10, 44), 13), ((20, 40), (104, 8), 12), ((-70, -12), (30, 12), 14),
             ((-24, -30), (72, -16), 13), ((-110, -2), (-52, -40), 11), ((46, -44), (96, -10), 11),
             ((-40, 30), (40, -6), 12)]
    for p, q, width in bones:
        _bone(draw, (fx + p[0], fy + p[1]), (fx + q[0], fy + q[1]), width)
    # 해골(코볼드: 주둥이가 길다). 무더기 위 가운데
    sx, sy = fx + 4, fy - 46
    draw.ellipse((sx - 32, sy - 26, sx + 30, sy + 26), fill=(126, 112, 90, 255))
    draw.ellipse((sx - 30, sy - 28, sx + 28, sy + 22), fill=(232, 222, 198, 255))
    draw.polygon([(sx + 12, sy - 6), (sx + 60, sy + 6), (sx + 58, sy + 20), (sx + 12, sy + 18)], fill=(220, 208, 182, 255))
    draw.ellipse((sx + 2, sy - 10, sx + 20, sy + 6), fill=(46, 36, 30, 255))
    draw.ellipse((sx + 46, sy + 6, sx + 54, sy + 12), fill=(70, 58, 48, 255))
    draw.line([(sx + 16, sy + 18), (sx + 56, sy + 20)], fill=(120, 106, 84, 255), width=3)
    for tx in range(20, 56, 9):
        draw.line([(sx + tx, sy + 18), (sx + tx + 2, sy + 24)], fill=(240, 234, 216, 255), width=3)
    soft_ellipse(image, (sx - 12, sy - 14), 12, 8, (250, 246, 232, 160), 4)
    return finish(image)


ROPE = (204, 168, 104, 255)
ROPE_DARK = (88, 62, 34, 255)
WOOD = (128, 92, 56, 255)
WOOD_DARK = (64, 44, 28, 255)


def _rope(draw: ImageDraw.ImageDraw, points: list, width: int = 8) -> None:
    """꼰 밧줄: 어두운 테두리, 밝은 몸, 꼬임 눈금."""
    draw.line(points, fill=ROPE_DARK, width=width + 4, joint="curve")
    draw.line(points, fill=ROPE, width=width, joint="curve")
    for i in range(0, len(points) - 1, 2):
        draw.line([points[i], points[i + 1]], fill=ROPE_DARK, width=2)


def _ellipse_points(cx: float, cy: float, rx: float, ry: float, start: float, end: float, n: int) -> list:
    return [(cx + rx * math.cos(start + (end - start) * i / n), cy + ry * math.sin(start + (end - start) * i / n))
            for i in range(n + 1)]


def _stick(draw: ImageDraw.ImageDraw, points: list, width: int) -> None:
    draw.line(points, fill=WOOD_DARK, width=width + 4, joint="curve")
    draw.line(points, fill=WOOD, width=width, joint="curve")


def _leaves(draw: ImageDraw.ImageDraw, rng: random.Random, count: int) -> None:
    fx, fy = FOOT
    for _ in range(count):
        x, y = fx + rng.uniform(-130, 130), fy + rng.uniform(-40, 56)
        if abs(x - fx) / 150 + abs(y - fy) / 75 > 1:
            continue
        colour = rng.choice([(96, 92, 52, 255), (120, 96, 54, 255), (78, 70, 44, 255)])
        draw.ellipse((x - 9, y - 4, x + 9, y + 4), fill=colour)


def kobold_snare(armed: bool) -> Image.Image:
    """올무. 무장: 땅에 벌린 큰 고리와 활처럼 휘어 묶인 가지. 풀림: 곧게 선 가지에 조여진 고리가 매달리고
    방아쇠 말뚝이 쓰러졌다."""
    image = canvas()
    fx, fy = FOOT
    soft_ellipse(image, (fx, fy + 8), 132, 58, (34, 26, 20, 130), 10)
    draw = ImageDraw.Draw(image)
    _leaves(draw, random.Random(41 if armed else 42), 26)
    root = (fx + 96, fy - 6)
    if armed:
        loop = _ellipse_points(fx - 18, fy + 16, 88, 40, 0, 2 * math.pi, 48)
        _rope(draw, loop, 8)
        # 활처럼 휜 가지: 밑동에서 솟아 방아쇠 말뚝 쪽으로 내려온다
        arc = _ellipse_points(fx + 44, root[1], 52, 40, 0, -math.pi, 16)
        _stick(draw, arc, 9)
        peg = (fx - 8, fy - 8)
        _stick(draw, [(peg[0], peg[1] + 12), (peg[0] + 2, peg[1] - 20)], 8)
        _rope(draw, [arc[-1], (peg[0] + 2, peg[1] - 14)], 6)
        _rope(draw, [(peg[0] + 2, peg[1] - 14), loop[36]], 6)
        draw.ellipse((peg[0] - 8, peg[1] - 22, peg[0] + 12, peg[1] - 6), fill=ROPE_DARK)
        draw.ellipse((peg[0] - 5, peg[1] - 19, peg[0] + 9, peg[1] - 9), fill=ROPE)
    else:
        tip = (root[0] - 14, fy - 98)
        _stick(draw, [(root[0], root[1] + 8), (root[0] - 6, root[1] - 48), tip], 10)
        knot = (tip[0] - 34, fy - 10)
        _rope(draw, [tip, (tip[0] - 20, fy - 60), knot], 6)
        noose = _ellipse_points(knot[0], knot[1] + 14, 20, 12, 0, 2 * math.pi, 20)
        _rope(draw, noose, 7)
        # 쓰러진 방아쇠 말뚝과 끌린 자국
        _stick(draw, [(fx - 86, fy + 20), (fx - 34, fy + 34)], 8)
        draw.line([(fx - 96, fy - 2), (fx - 30, fy + 8)], fill=(40, 30, 22, 200), width=4)
        draw.line([(fx - 80, fy + 44), (fx - 20, fy + 52)], fill=(40, 30, 22, 160), width=3)
    return finish(image)


def dawn_shaft() -> Image.Image:
    """새벽빛 기둥: 천장 틈에서 떨어지는 따뜻한 빛줄기와 바닥의 빛 웅덩이, 떠도는 먼지."""
    image = canvas()
    fx, fy = FOOT
    w, h = image.size
    pool = Image.new("RGBA", image.size)
    p_px = pool.load()
    rx, ry = 124, 58
    for y in range(int(fy - ry), int(fy + ry) + 1):
        for x in range(int(fx - rx), int(fx + rx) + 1):
            d = math.hypot((x - fx) / rx, (y - fy) / ry)
            if d < 1:
                a = 0.78 * (1 - d) ** 0.8
                p_px[x, y] = (255, 228, 158, clamp8(255 * a))
    image.alpha_composite(pool)
    beam = Image.new("RGBA", image.size)
    b_px = beam.load()
    top, bottom = 180, fy
    for y in range(top, bottom + 1):
        t = (y - top) / (bottom - top)
        half = 30 + 64 * t
        # 위에서 아래로 짙어진다. 틈 쪽 끝은 흐리다
        v = min(1.0, max(0.0, (t - 0.02) / 0.22)) ** 1.4
        v *= 0.86 - 0.12 * t
        for x in range(int(fx - half - 2), int(fx + half + 3)):
            d = abs(x - fx) / half
            if d >= 1:
                continue
            e = 1 - max(0.0, (d - 0.55) / 0.45) ** 2
            a = v * e * (0.82 + 0.18 * (1 - d))
            core = (1 - d) ** 2
            b_px[x, y] = (255, clamp8(214 + 34 * core), clamp8(128 + 100 * core), clamp8(255 * a))
    image.alpha_composite(beam.filter(ImageFilter.GaussianBlur(2)))
    rng = random.Random(51)
    draw = ImageDraw.Draw(image)
    for _ in range(18):
        y = rng.uniform(top + 60, bottom - 20)
        t = (y - top) / (bottom - top)
        x = fx + rng.uniform(-1, 1) * (30 + 64 * t) * 0.8
        r = rng.uniform(1.5, 3.2)
        draw.ellipse((x - r, y - r, x + r, y + r), fill=(255, 250, 230, 235))
    return finish(image)


def alva_table() -> Image.Image:
    """알바 돌상: 두 받침돌 위 두꺼운 판석. 윗면에 새긴 해와 작은 공양 그릇."""
    image = canvas()
    stone = (128, 124, 116)
    fx, fy = FOOT
    soft_ellipse(image, (fx + 8, fy + 14), 150, 60, (30, 28, 26, 120), 12)
    draw = ImageDraw.Draw(image)
    box(draw, -0.3, -0.16, -0.17, 0.17, 0.0, 0.38, stone)
    box(draw, 0.16, 0.3, -0.17, 0.17, 0.0, 0.38, stone)
    box(draw, -0.38, 0.38, -0.25, 0.25, 0.38, 0.5, (140, 136, 126))
    # 윗면에 새긴 해(가운데 원과 빛살)
    cx, cy = iso(-0.06, 0.0, 0.5)
    carve = (124, 120, 112, 255)
    draw.ellipse((cx - 26, cy - 13, cx + 26, cy + 13), outline=carve, width=4)
    for i in range(8):
        ang = i * math.pi / 4
        x0, y0 = cx + math.cos(ang) * 34, cy + math.sin(ang) * 17
        x1, y1 = cx + math.cos(ang) * 48, cy + math.sin(ang) * 24
        draw.line([(x0, y0), (x1, y1)], fill=carve, width=4)
    # 공양 그릇(질그릇)
    bx, by = iso(0.22, -0.1, 0.5)
    draw.ellipse((bx - 24, by - 4, bx + 24, by + 18), fill=(112, 64, 40, 255))
    draw.rectangle((bx - 24, by - 6, bx + 24, by + 7), fill=(150, 88, 54, 255))
    draw.ellipse((bx - 24, by - 16, bx + 24, by + 4), fill=(170, 104, 66, 255))
    draw.ellipse((bx - 18, by - 12, bx + 18, by + 1), fill=(84, 46, 28, 255))
    image = grain(image, 61, 0.09)
    # 이끼 점
    draw = ImageDraw.Draw(image)
    rng = random.Random(62)
    for _ in range(26):
        u, v = rng.uniform(-0.38, 0.38), rng.choice([0.25, rng.uniform(-0.25, 0.25)])
        x, y = iso(u, v, rng.choice([0.5, 0.45, 0.4]))
        r = rng.uniform(2, 5)
        draw.ellipse((x - r, y - r * 0.6, x + r, y + r * 0.6), fill=(88, 104, 62, 220))
    return finish(image)


def claw_marks() -> Image.Image:
    """작은 발톱 자국: 바닥 돌에 긁힌 세 줄 두 벌."""
    image = canvas()
    fx, fy = FOOT
    draw = ImageDraw.Draw(image)
    for ox, oy in [(-40, -6), (36, 18)]:
        for i in range(3):
            x0, y0 = fx + ox + i * 12 - 26, fy + oy - 18 + i * 4
            x1, y1 = x0 + 44, y0 + 26
            draw.line([(x0 + 1, y0 + 3), (x1 + 1, y1 + 3)], fill=(196, 188, 170, 200), width=4)
            draw.line([(x0, y0), (x1, y1)], fill=(34, 28, 24, 235), width=5)
    return finish(image)


PROPS = {
    "clawMarks": claw_marks,
    "mushroomPillar": mushroom_pillar,
    "bonePile": bone_pile,
    "koboldSnare": lambda: kobold_snare(True),
    "koboldSnareSprung": lambda: kobold_snare(False),
    "dawnShaft": dawn_shaft,
    "alvaTable": alva_table,
}


def save(image: Image.Image, stem: str) -> Path:
    OUT.mkdir(parents=True, exist_ok=True)
    path = OUT / f"{stem}.png"
    image.save(path, optimize=True)
    return path


def make_props() -> list[Path]:
    return [save(make(), f"{name}_S") for name, make in PROPS.items()]


def preview(target: Path) -> None:
    """만든 그림을 어두운 바닥 위에 한 장으로 모은다(눈으로 보기)."""
    files = sorted(OUT.glob("*.png"))
    columns = 8
    rows = (len(files) + columns - 1) // columns
    sheet = Image.new("RGBA", (SIZE[0] * columns, SIZE[1] * rows), (52, 50, 56, 255))
    for i, path in enumerate(files):
        sheet.alpha_composite(Image.open(path).convert("RGBA"), ((i % columns) * SIZE[0], (i // columns) * SIZE[1]))
    sheet.save(target)


def main() -> int:
    # Windows 콘솔 기본 인코딩(cp949)으로 쓰면 Git Bash 에서 한글이 깨진다
    sys.stdout.reconfigure(encoding="utf-8")
    parser = argparse.ArgumentParser()
    parser.add_argument("--preview", type=Path)
    args = parser.parse_args()
    paths = make_walls() + make_props()
    print("%d 장을 %s 에 만들었습니다" % (len(paths), OUT.relative_to(ROOT).as_posix()))
    if args.preview:
        preview(args.preview)
    return 0


if __name__ == "__main__":
    sys.exit(main())
