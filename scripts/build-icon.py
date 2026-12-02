"""앱 아이콘 생성(임시)

시작 타이틀 'noizze games' 의 스타일을 따른다. 남보라 바탕에 노란 Anton 'n' 과
밑줄, 약한 빛 번짐. 색은 `godot/scenes/title/title.gd` 의 BACKGROUND_COLOR,
LOGO_COLOR 와 같다.

글리프는 그림으로 굳혀 넣으므로 실행에 글꼴이 필요 없다. 다시 그릴 때만 Anton
(SIL OFL 1.1)이 있어야 한다. 받는 곳:
  https://github.com/google/fonts/tree/main/ofl/anton   Anton-Regular.ttf
타이틀 작업이 넣은 서브셋 `godot/resources/fonts/Anton-Title.woff2` 도 'n' 을 담고 있어 쓸 수 있다.

만드는 것(godot/resources/icon/):
  icon-512.png  project.godot 의 application/config/icon. 웹 favicon 과 apple-touch-icon 의 원본
  icon-256.png  256px 미리보기
  icon.ico      16~256px. Windows 실행 파일 아이콘과 창·작업 표시줄 아이콘

사용법(Pillow, fonttools, brotli 필요):
  pip install pillow fonttools brotli
  python scripts/build-icon.py <Anton 글꼴 파일(.ttf 또는 .woff2)>
"""
from __future__ import annotations

import io
import sys
from pathlib import Path

from fontTools.ttLib import TTFont
from PIL import Image, ImageDraw, ImageFilter, ImageFont

REPO = Path(__file__).resolve().parent.parent
OUT = REPO / "godot" / "resources" / "icon"

BACKGROUND = (0x3D, 0x3D, 0x77)
LOGO = (0xFF, 0xFF, 0x00)
LETTER = "n"
# 크게 그려 줄인다. 작은 크기에서 가장자리가 고르다
CANVAS = 1024
# 글자 높이('n' 의 x-height)와 밑줄 두께·간격을 캔버스 비율로 둔다
LETTER_HEIGHT = 0.52
UNDERLINE_WIDTH = 0.07
UNDERLINE_GAP = 0.06
# 밑줄 폭은 글자 폭보다 양옆으로 조금 길다
UNDERLINE_OVERHANG = 0.04
GLOW_RADIUS = 0.025
GLOW_ALPHA = 0.45
ICO_SIZES = [16, 24, 32, 48, 64, 128, 256]


def load_font(path: Path, size: int) -> ImageFont.FreeTypeFont:
    """woff2 도 받도록 fontTools 로 sfnt 로 풀어 넘긴다."""
    font = TTFont(path)
    font.flavor = None
    data = io.BytesIO()
    font.save(data)
    data.seek(0)
    return ImageFont.truetype(data, size)


def render(font_path: Path) -> Image.Image:
    # 글꼴 크기를 정해 두고 'n' 의 실제 높이를 재서 목표 높이에 맞춘다
    probe = load_font(font_path, 1000)
    left, top, right, bottom = probe.getbbox(LETTER)
    size = round(1000 * CANVAS * LETTER_HEIGHT / (bottom - top))
    font = load_font(font_path, size)
    left, top, right, bottom = font.getbbox(LETTER)
    width, height = right - left, bottom - top

    line_w = round(CANVAS * UNDERLINE_WIDTH)
    gap = round(CANVAS * UNDERLINE_GAP)
    overhang = round(CANVAS * UNDERLINE_OVERHANG)
    block = height + gap + line_w
    x = (CANVAS - width) / 2 - left
    y = (CANVAS - block) / 2 - top
    line_top = (CANVAS - block) / 2 + height + gap
    line = [(CANVAS - width) / 2 - overhang, line_top,
            (CANVAS + width) / 2 + overhang, line_top + line_w]

    mask = Image.new("L", (CANVAS, CANVAS), 0)
    draw = ImageDraw.Draw(mask)
    draw.text((x, y), LETTER, font=font, fill=255)
    draw.rectangle(line, fill=255)

    image = Image.new("RGB", (CANVAS, CANVAS), BACKGROUND)
    glow = mask.filter(ImageFilter.GaussianBlur(CANVAS * GLOW_RADIUS))
    glow = glow.point(lambda v: round(v * GLOW_ALPHA))
    yellow = Image.new("RGB", (CANVAS, CANVAS), LOGO)
    image.paste(yellow, (0, 0), glow)
    image.paste(yellow, (0, 0), mask)
    return image


def main() -> int:
    if len(sys.argv) != 2:
        print(__doc__)
        return 2
    image = render(Path(sys.argv[1]))
    OUT.mkdir(parents=True, exist_ok=True)
    for size in (512, 256):
        image.resize((size, size), Image.LANCZOS).save(OUT / f"icon-{size}.png", optimize=True)
    # ICO 는 크기마다 큰 원본에서 줄인다. Pillow 가 sizes 로 각각 만든다
    image.resize((256, 256), Image.LANCZOS).save(
        OUT / "icon.ico", sizes=[(s, s) for s in ICO_SIZES])
    for path in sorted(OUT.iterdir()):
        print(f"{path.name}: {path.stat().st_size} B")
    return 0


if __name__ == "__main__":
    sys.exit(main())
