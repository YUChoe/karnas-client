#!/usr/bin/env python3
"""들 수 있는 물건의 바닥 그림과 시트 밖 아이콘을 만든다(item 184, 271).

- 죽은 쥐 바닥 그림(`deadRat_S.png`): 코볼드 굴 사물과 같은 규격(192x384, 칸 중심 (96, 336),
  `KenneyArt.draw` 가 절반으로 그린다)이다. 그리기 도구는 `tools/den-art.py` 의 것을 빌린다.
  배를 위로 하고 누워 다리를 뻣뻣이 뻗은 쥐이고 높이는 `PropScales` 의 ground 범위(키의 0.25 이하,
  화면 12.5px)다. 꼬리를 뺀 몸 길이는 살아 있는 작은 쥐 도형(`RoomPainter` small_beast, 화면 폭 39)과
  비슷하게 둔다.
- 죽은 쥐 아이콘(`deadRatIcon.png`): Shikashi's Fantasy Icons Pack 시트(`IconSheet`)에 쥐가 없어 32x32
  픽셀 그림으로 그린다. 시트처럼 앤티에일리어싱 없는 평면 색에 1px 어두운 테두리다.
- 리넨 상의·하의 아이콘(`linenShirtIcon.png`, `linenTrousersIcon.png`): 시트에 리넨 옷이 없어 86(초록 웃옷)과
  87(바지) 칸의 색만 리넨색으로 바꾼다. 모양은 원본 그대로다.

결과는 godot/assets/items/ 이다. 같은 입력이면 같은 결과다.

사용법:
  python tools/item-art.py                  # 만들기
  python tools/item-art.py --preview <png>  # 바닥 그림과 아이콘(8배)을 한 장에 모아 본다
"""

import argparse
import colorsys
import importlib.util
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "godot/assets/items"
SHEET = ROOT / "godot/assets/icons/shikashi/icons.png"


def _den_art():
    """`tools/den-art.py` 의 그리기 도구(canvas, finish, soft_ellipse, shade)."""
    spec = importlib.util.spec_from_file_location("den_art", Path(__file__).with_name("den-art.py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


den = _den_art()

FUR = (120, 104, 96, 255)
FUR_DARK = (78, 66, 62, 255)
FUR_LIGHT = (168, 152, 140, 255)
BELLY = (196, 182, 166, 255)
PINK = (214, 146, 146, 255)
PINK_DARK = (150, 92, 96, 255)
OUTLINE = (40, 28, 30, 255)


# --- 바닥 그림 ------------------------------------------------------------------------------


def _limb(draw: ImageDraw.ImageDraw, p: tuple, q: tuple, width: int) -> None:
    """테두리 → 분홍 몸 순서의 짧은 다리. 끝에 둥근 발."""
    r = width * 0.9
    draw.line([p, q], fill=OUTLINE, width=width + 5)
    draw.ellipse((q[0] - r - 3, q[1] - r - 3, q[0] + r + 3, q[1] + r + 3), fill=OUTLINE)
    draw.line([p, q], fill=PINK, width=width)
    draw.ellipse((q[0] - r, q[1] - r, q[0] + r, q[1] + r), fill=PINK)


def dead_rat() -> Image.Image:
    """배를 위로 하고 누운 죽은 쥐. 머리는 오른쪽, 다리 넷은 위로 뻣뻣이, 꼬리는 뒤로 늘어지고 눈은 X 다."""
    image = den.canvas()
    fx, fy = den.FOOT
    den.soft_ellipse(image, (fx - 6, fy + 10), 74, 20, (36, 30, 28, 150), 6)
    draw = ImageDraw.Draw(image)
    # 꼬리: 엉덩이에서 뒤로 늘어져 끝이 살짝 말린다
    tail = [(fx - 50, fy + 2), (fx - 76, fy + 8), (fx - 98, fy + 4), (fx - 112, fy + 14), (fx - 106, fy + 24)]
    draw.line(tail, fill=OUTLINE, width=11, joint="curve")
    draw.line(tail, fill=PINK, width=6, joint="curve")
    # 다리: 배 쪽(위)으로 뻣뻣하게 뻗는다
    for x0, x1 in [(-38, -44), (-24, -26), (-6, -4), (6, 10)]:
        _limb(draw, (fx + x0, fy - 18), (fx + x1, fy - 42), 6)
    # 몸·머리·귀의 테두리를 먼저 다 그리고 채운다(머리와 몸 사이에 이음매가 생기지 않게)
    body = (fx - 58, fy - 26, fx + 32, fy + 12)
    head = [(fx + 18, fy - 25), (fx + 39, fy - 18), (fx + 68, fy + 1), (fx + 39, fy + 9), (fx + 18, fy + 4)]
    ear = (fx + 12, fy - 42, fx + 30, fy - 24)
    draw.ellipse((body[0] - 4, body[1] - 4, body[2] + 4, body[3] + 4), fill=OUTLINE)
    draw.polygon([(x + (4 if x > fx + 30 else 0), y + (-5 if y < fy else 5)) for x, y in head], fill=OUTLINE)
    draw.ellipse((ear[0] - 4, ear[1] - 4, ear[2] + 4, ear[3] + 4), fill=OUTLINE)
    draw.ellipse(ear, fill=PINK)
    draw.ellipse(body, fill=FUR)
    draw.polygon(head, fill=FUR)
    # 배(위)와 바닥에 닿은 등(아래, 어둡게), 턱
    draw.ellipse((fx - 50, fy - 24, fx + 22, fy - 4), fill=BELLY)
    draw.ellipse((fx - 44, fy + 2, fx + 18, fy + 12), fill=FUR_DARK)
    draw.polygon([(fx + 22, fy - 2), (fx + 66, fy + 2), (fx + 39, fy + 9), (fx + 18, fy + 4)], fill=BELLY)
    # 귀, 코, X 눈
    draw.ellipse((fx + 17, fy - 37, fx + 26, fy - 28), fill=PINK_DARK)
    draw.ellipse((fx + 70, fy - 3, fx + 82, fy + 7), fill=PINK_DARK)
    ex, ey = fx + 42, fy - 10
    draw.line([(ex - 6, ey - 6), (ex + 6, ey + 6)], fill=OUTLINE, width=4)
    draw.line([(ex - 6, ey + 6), (ex + 6, ey - 6)], fill=OUTLINE, width=4)
    return den.finish(image)


# --- 아이콘 -----------------------------------------------------------------------------------

ICON = 32


def _outlined(fill: Image.Image) -> Image.Image:
    """불투명한 곳 둘레 1px(상하좌우) 에 테두리를 두른다."""
    alpha = fill.getchannel("A").point(lambda v: 255 if v else 0)
    cross = ImageChops.lighter(
        ImageChops.lighter(ImageChops.offset(alpha, 1, 0), ImageChops.offset(alpha, -1, 0)),
        ImageChops.lighter(ImageChops.offset(alpha, 0, 1), ImageChops.offset(alpha, 0, -1)))
    out = Image.new("RGBA", fill.size)
    out.paste(Image.new("RGBA", fill.size, OUTLINE), (0, 0), cross)
    out.alpha_composite(fill)
    return out


def dead_rat_icon() -> Image.Image:
    """배를 위로 하고 누운 죽은 쥐(32x32). 머리는 오른쪽, X 눈, 위로 뻣뻣한 다리, 왼쪽 아래로 말린 꼬리."""
    fill = Image.new("RGBA", (ICON, ICON))
    draw = ImageDraw.Draw(fill)
    # 꼬리
    draw.line([(4, 20), (2, 22), (1, 25), (3, 27), (6, 27)], fill=PINK)
    # 다리 넷: 테두리가 서로 붙지 않게 띄운다
    for x0, x1, top in [(7, 6, 9), (11, 11, 8), (15, 15, 8), (19, 20, 9)]:
        draw.line([(x0, 14), (x1, top)], fill=PINK)
    # 귀(머리 위), 몸통, 머리
    draw.ellipse((22, 9, 26, 13), fill=PINK)
    draw.ellipse((4, 13, 22, 24), fill=FUR)
    draw.polygon([(18, 13), (23, 12), (30, 18), (30, 19), (23, 23), (18, 23)], fill=FUR)
    out = _outlined(fill)
    o_draw = ImageDraw.Draw(out)
    # 명암: 위로 향한 배와 턱은 밝게, 바닥에 닿은 등은 어둡게
    o_draw.ellipse((7, 14, 20, 18), fill=BELLY)
    o_draw.polygon([(20, 20), (28, 19), (23, 22)], fill=BELLY)
    o_draw.line([(8, 22), (18, 22)], fill=FUR_DARK)
    o_draw.line([(6, 21), (7, 21)], fill=FUR_DARK)
    o_draw.point((24, 11), fill=PINK_DARK)
    for x in (6, 11, 15, 20):
        o_draw.point((x, 8 if x in (11, 15) else 9), fill=PINK_DARK)
    # X 눈, 코
    for point in [(23, 15), (25, 15), (24, 16), (23, 17), (25, 17)]:
        o_draw.point(point, fill=OUTLINE)
    o_draw.point((30, 18), fill=PINK_DARK)
    o_draw.point((30, 19), fill=PINK_DARK)
    return out


LINEN_HUE = 0.115


def _recolour(column: int, row: int, tone) -> Image.Image:
    """시트 칸의 색을 바꾼다. tone(r, g, b) 은 (채도, 명도) 이고 None 이면 그 화소를 그대로 둔다(외곽선)."""
    box = (column * ICON, row * ICON, (column + 1) * ICON, (row + 1) * ICON)
    image = Image.open(SHEET).convert("RGBA").crop(box)
    px = image.load()
    for y in range(ICON):
        for x in range(ICON):
            r, g, b, a = px[x, y]
            new = tone(r, g, b) if a else None
            if new:
                px[x, y] = tuple(int(c * 255) for c in colorsys.hsv_to_rgb(LINEN_HUE, *new)) + (a,)
    return image


def linen_shirt_icon() -> Image.Image:
    """시트 86(초록 웃옷)을 리넨색으로."""
    def tone(r, g, b):
        if max(r, g, b) <= 70:
            return None
        t = min(1, max(0, ((0.299 * r + 0.587 * g + 0.114 * b) / 255 - 0.2) / 0.65))
        return 0.20 * (1.15 - 0.4 * t), 0.52 + 0.44 * t
    return _recolour(9, 7, tone)


def linen_trousers_icon() -> Image.Image:
    """시트 87(어두운 바지)을 리넨색으로. 가장 어두운 색이 외곽선이다."""
    sums: list = []
    _recolour(10, 7, lambda r, g, b: sums.append(r + g + b))
    low, high = min(sums), max(sums)

    def tone(r, g, b):
        total = r + g + b
        return None if total <= low + 12 else (0.24, 0.55 + 0.35 * (total - low) / (high - low))
    return _recolour(10, 7, tone)


# --- 저장 -------------------------------------------------------------------------------------

ITEMS = {
    "deadRat_S": dead_rat,
    "deadRatIcon": dead_rat_icon,
    "linenShirtIcon": linen_shirt_icon,
    "linenTrousersIcon": linen_trousers_icon,
}


def save(image: Image.Image, stem: str) -> Path:
    OUT.mkdir(parents=True, exist_ok=True)
    path = OUT / f"{stem}.png"
    image.save(path, optimize=True)
    return path


def preview(target: Path) -> None:
    """바닥 그림 둘(돌 바닥 색 위)과 아이콘 8배를 한 장으로."""
    floor = Image.open(OUT / "deadRat_S.png").convert("RGBA")
    icon = Image.open(OUT / "deadRatIcon.png").convert("RGBA").resize((ICON * 8, ICON * 8), Image.NEAREST)
    sheet = Image.new("RGBA", (den.SIZE[0] * 2 + icon.width, den.SIZE[1]), (52, 50, 56, 255))
    light = Image.new("RGBA", den.SIZE, (176, 160, 132, 255))
    light.alpha_composite(floor)
    sheet.alpha_composite(floor, (0, 0))
    sheet.alpha_composite(light, (den.SIZE[0], 0))
    sheet.alpha_composite(icon, (den.SIZE[0] * 2, 0))
    sheet.save(target)


def main() -> int:
    # Windows 콘솔 기본 인코딩(cp949)으로 쓰면 Git Bash 에서 한글이 깨진다
    sys.stdout.reconfigure(encoding="utf-8")
    parser = argparse.ArgumentParser()
    parser.add_argument("--preview", type=Path)
    args = parser.parse_args()
    paths = [save(make(), stem) for stem, make in ITEMS.items()]
    print("%d 장을 %s 에 만들었습니다" % (len(paths), OUT.relative_to(ROOT).as_posix()))
    if args.preview:
        preview(args.preview)
    return 0


if __name__ == "__main__":
    sys.exit(main())
