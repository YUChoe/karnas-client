"""앱 아이콘 생성

세리프 K(owner 결정 item 134, 2026-12-12). 타이틀 로고의 K 와 같은 말린 머리·휘는 다리를
가진 금빛 K 를 초록 판에 얹는다. 원본은 두 벌의 SVG 다.
  icon.svg        64px 이상. 금 테두리, 푸른 보석, 그라디언트
  icon-small.svg  48px 이하. 테두리·보석·그라디언트를 빼고 글자를 키웠다. 16px 에서 K 로 읽힌다

글자는 Berkshire Swash(SIL OFL 1.1, Reserved Font Name "Berkshire Swash")의 'K' 를 외곽선
path 로 바꾼 것이다. SVG 에 글꼴 참조가 없어 이 스크립트도 글꼴 없이 돈다. 글꼴 받는 곳:
  https://github.com/google/fonts/tree/main/ofl/berkshireswash   BerkshireSwash-Regular.ttf
라이선스 전문은 godot/resources/fonts/OFL-BerkshireSwash.txt 이다.

크기마다 해당 SVG 를 그 크기로 바로 그린다(큰 그림을 줄이지 않는다).
만드는 것(godot/resources/icon/):
  icon-512.png  project.godot 의 application/config/icon. 웹 favicon 과 apple-touch-icon 의 원본
  icon-256.png  256px 미리보기(시험의 그림 예시로도 쓴다)
  icon.ico      16~256px. Windows 실행 파일 아이콘과 창·작업 표시줄 아이콘

사용법(resvg-py, Pillow 필요):
  pip install resvg-py pillow
  python scripts/build-icon.py
"""
from __future__ import annotations

import io
import sys
from pathlib import Path

import resvg_py
from PIL import Image

REPO = Path(__file__).resolve().parent.parent
OUT = REPO / "godot" / "resources" / "icon"
LARGE_SVG = OUT / "icon.svg"
SMALL_SVG = OUT / "icon-small.svg"
# 이 크기 이하는 작은 벌을 쓴다
SMALL_MAX = 48
PNG_SIZES = [512, 256]
# 20·40 은 Windows 125%·150% 배율의 작은 아이콘, 24 는 작업 표시줄(100%)
ICO_SIZES = [16, 20, 24, 32, 40, 48, 64, 128, 256]


def render(size: int) -> Image.Image:
    src = SMALL_SVG if size <= SMALL_MAX else LARGE_SVG
    data = resvg_py.svg_to_bytes(svg_path=str(src), width=size, height=size)
    return Image.open(io.BytesIO(bytes(data))).convert("RGBA")


def main() -> int:
    if len(sys.argv) != 1:
        print(__doc__)
        return 2
    for size in PNG_SIZES:
        render(size).save(OUT / f"icon-{size}.png", optimize=True)
    # append_images 에 같은 크기 그림이 있으면 Pillow 가 줄이지 않고 그대로 넣는다
    frames = [render(size) for size in ICO_SIZES]
    frames[-1].save(OUT / "icon.ico", sizes=[(s, s) for s in ICO_SIZES], append_images=frames[:-1])
    for path in sorted(OUT.iterdir()):
        print(f"{path.name}: {path.stat().st_size} B")
    return 0


if __name__ == "__main__":
    sys.exit(main())
