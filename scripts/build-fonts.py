"""UI 글꼴 서브셋 생성

웹 빌드에는 시스템 글꼴 대체(fallback)가 없다. 데스크톱은 엔진 기본 글꼴에 없는
글자를 OS 글꼴(맑은 고딕, Segoe UI Emoji 등)에서 찾아 그리지만 브라우저 안의 엔진은
OS 글꼴을 읽지 못한다. 그래서 한글과 기호를 덮는 글꼴을 프로젝트에 넣는다.

글꼴은 넷이며 테마가 앞에서부터 대체 순서로 건다(`resources/theme/theme.tres`).

1. Noto Sans KR(wght 400 고정): 라틴, 문장 부호, 한글 음절 11,172자 전체, 호환 자모.
   KS X 1001 2,350자만 넣으면 182KB 지만 서버 방 설명에 이미 그 밖의 글자가 있고
   채팅은 아무 글자나 온다. 전체를 넣어도 WOFF2 로 약 565KB 다.
2. Noto Emoji(흑백, wght 400): 번역 파일과 코드가 쓰는 이모지만. 컬러 이모지
   글꼴은 수 MB 이고 테마 색을 입힐 수 없다.
3. Noto Sans Symbols 2, 4. Noto Sans Symbols: 1~2 에 없는 기호만(▾ ▸ ♜ ✦ ⌂ 등).

따로 타이틀 화면(`scenes/title/`)의 로고 글꼴 Anton 을 로고 글자만 남겨 만든다.

쓰는 글자는 `godot/` 아래 번역 JSON, .gd(주석 줄 제외), .tscn 에서 뽑는다. 어느
글꼴에도 없는 글자가 나오면 실패한다. 문구에 새 기호를 넣었으면 이 스크립트를 다시
돌리고 결과 파일을 함께 커밋한다.

원본 글꼴(OFL 1.1)은 저장소에 넣지 않는다. 받는 곳:
  https://github.com/google/fonts/tree/main/ofl/notosanskr       NotoSansKR[wght].ttf
  https://github.com/google/fonts/tree/main/ofl/notoemoji        NotoEmoji[wght].ttf
  https://github.com/google/fonts/tree/main/ofl/notosanssymbols2 NotoSansSymbols2-Regular.ttf
  https://github.com/google/fonts/tree/main/ofl/notosanssymbols  NotoSansSymbols[wght].ttf
  https://github.com/google/fonts/tree/main/ofl/anton            Anton-Regular.ttf

사용법(fonttools, brotli 필요):
  pip install fonttools brotli
  python scripts/build-fonts.py <원본 글꼴 디렉터리>
"""
from __future__ import annotations

import sys
from pathlib import Path

from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont

REPO = Path(__file__).resolve().parent.parent
GODOT = REPO / "godot"
OUT = GODOT / "resources" / "fonts"

# (출력 이름, 원본 파일, 가변 축 고정값)
FONTS = [
    ("NotoSansKR-UI", "NotoSansKR[wght].ttf", {"wght": 400}),
    ("NotoEmoji-UI", "NotoEmoji[wght].ttf", {"wght": 400}),
    ("NotoSansSymbols2-UI", "NotoSansSymbols2-Regular.ttf", None),
    ("NotoSansSymbols-UI", "NotoSansSymbols[wght].ttf", {"wght": 400}),
]

# 타이틀 로고 글꼴: (출력 이름, 원본 파일, 담을 글자). `scenes/title/title.gd` 의 LOGO_TEXT 와 같다
TITLE_FONT = ("Anton-Title", "Anton-Regular.ttf", "noizze games")

# 기본 글꼴이 늘 덮을 범위. 서버 콘텐츠와 채팅에서 오는 글자를 위해 쓰는 글자보다 넓게 잡는다
BASE_RANGES = [
    (0x0020, 0x007E),  # 기본 라틴
    (0x00A0, 0x00FF),  # 라틴-1 보충
    (0x2000, 0x206F),  # 일반 문장 부호
    (0x2190, 0x21FF),  # 화살표
    (0x3000, 0x303F),  # CJK 기호와 문장 부호
    (0x3131, 0x318E),  # 한글 호환 자모(입력 조합 중 표시)
    (0xAC00, 0xD7A3),  # 한글 음절 전체
    (0xFF01, 0xFF5E),  # 전각 라틴
]

# 이모지 시퀀스에 붙는 보이지 않는 문자. 이모지 글꼴이 처리하게 둔다
EMOJI_JOINERS = {0x200D, 0xFE0E, 0xFE0F}


def used_codepoints() -> set[int]:
    """화면에 나올 수 있는 비ASCII 문자를 모은다."""
    found: set[int] = set()
    for pattern in ("*.json", "*.gd", "*.tscn"):
        for path in GODOT.rglob(pattern):
            if {"addons", ".godot"} & set(path.parts):
                continue
            text = path.read_text(encoding="utf-8")
            if path.suffix == ".gd":
                text = "\n".join(
                    line for line in text.splitlines()
                    if not line.lstrip().startswith("#"))
            found.update(ord(ch) for ch in text if ord(ch) > 0x7E)
    return found


def load_static(path: Path, axes: dict[str, int] | None) -> TTFont:
    font = TTFont(path)
    if axes is not None and "fvar" in font:
        font = instantiateVariableFont(font, axes)
    return font


def match_vertical_metrics(font: TTFont, base: TTFont) -> None:
    """세로 메트릭을 기본 글꼴 비율에 맞춘다.

    Godot 의 `Font.get_height()` 는 대체 글꼴까지 포함한 ascent·descent 의
    최댓값이다. 기호 글꼴의 큰 값(최대 1.48em, 0.63em)이 그대로 있으면 모든
    줄과 버튼이 한글 글꼴만 쓸 때보다 10px 가량 커진다. 글리프 모양은 그대로다.
    """
    scale = font["head"].unitsPerEm / base["head"].unitsPerEm
    ascent = round(base["hhea"].ascent * scale)
    descent = round(base["hhea"].descent * scale)
    font["hhea"].ascent, font["hhea"].descent, font["hhea"].lineGap = ascent, descent, 0
    os2 = font["OS/2"]
    os2.sTypoAscender, os2.sTypoDescender, os2.sTypoLineGap = ascent, descent, 0
    os2.usWinAscent, os2.usWinDescent = ascent, -descent


def save_subset(font: TTFont, codepoints: set[int], name: str) -> int:
    options = subset.Options()
    options.flavor = "woff2"
    options.layout_features = ["*"]
    options.name_IDs = ["*"]
    options.notdef_outline = True
    subsetter = subset.Subsetter(options)
    subsetter.populate(unicodes=codepoints)
    subsetter.subset(font)
    font.flavor = "woff2"
    # 저장 시각을 head 에 넣지 않는다. 같은 입력이면 같은 파일이 나와야 한다
    font.recalcTimestamp = False
    target = OUT / f"{name}.woff2"
    font.save(target)
    return target.stat().st_size


def main() -> int:
    if len(sys.argv) != 2:
        print(__doc__)
        return 2
    source = Path(sys.argv[1])
    fonts = [(name, load_static(source / file, axes)) for name, file, axes in FONTS]
    cmaps = [set(font.getBestCmap()) for _, font in fonts]

    used = used_codepoints()
    base = {cp for lo, hi in BASE_RANGES for cp in range(lo, hi + 1)}
    remaining = (used | base) - EMOJI_JOINERS
    plan: list[set[int]] = []
    for index, cmap in enumerate(cmaps):
        take = remaining & cmap
        if index == 1:
            take |= EMOJI_JOINERS & cmap
        plan.append(take)
        remaining -= take

    # 기본 범위에서 빠진 글자는 원본에 없는 것이라 문제 삼지 않는다. 쓰는 글자만 본다
    missing = sorted(remaining & used)
    if missing:
        listing = " ".join("U+%04X" % cp for cp in missing)
        print(f"어느 글꼴에도 없는 글자: {listing}", file=sys.stderr)
        return 1

    OUT.mkdir(parents=True, exist_ok=True)
    base_font = fonts[0][1]
    for index, ((name, font), codepoints) in enumerate(zip(fonts, plan)):
        if index > 0:
            match_vertical_metrics(font, base_font)
        size = save_subset(font, codepoints, name)
        print(f"{name}.woff2: {len(codepoints)}자, {size} B")

    name, file, text = TITLE_FONT
    size = save_subset(TTFont(source / file), {ord(ch) for ch in text}, name)
    print(f"{name}.woff2: {len(set(text))}자, {size} B")
    return 0


if __name__ == "__main__":
    sys.exit(main())
