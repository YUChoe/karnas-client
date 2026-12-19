# -*- coding: utf-8 -*-
"""캡처 폴더의 PNG 를 한 장(대조표)과 목록 markdown 으로 묶는다(서버 item 182 E 화면 묶음)

    python tools/capture/sheet.py <캡처 --out 폴더> [--columns 3] [--width 420]

`<폴더>/sheet.png`(파일 이름 순, 칸마다 이름 표시)와 `<폴더>/index.md`(그림 링크 목록)를 쓴다. `_fail-*.png` 는 뺀다.
"""

import argparse
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

LABEL = 26
GAP = 8


def build(folder: Path, columns: int, width: int) -> tuple[Path, Path]:
    shots = sorted(p for p in folder.glob("*.png") if not p.name.startswith(("_fail-", "sheet")))
    if not shots:
        raise SystemExit(f"{folder} 에 PNG 가 없다")
    thumbs = []
    for path in shots:
        image = Image.open(path).convert("RGB")
        thumbs.append((path.stem, image.resize((width, max(1, round(image.height * width / image.width))))))
    cell_h = max(t.height for _, t in thumbs) + LABEL
    rows = (len(thumbs) + columns - 1) // columns
    sheet = Image.new("RGB", (columns * (width + GAP) + GAP, rows * (cell_h + GAP) + GAP), (24, 22, 20))
    draw = ImageDraw.Draw(sheet)
    font = ImageFont.load_default(size=16)
    for i, (name, thumb) in enumerate(thumbs):
        x = GAP + (i % columns) * (width + GAP)
        y = GAP + (i // columns) * (cell_h + GAP)
        draw.text((x + 2, y + 4), name, fill=(230, 210, 160), font=font)
        sheet.paste(thumb, (x, y + LABEL))
    sheet_path = folder / "sheet.png"
    sheet.save(sheet_path)
    index = folder / "index.md"
    lines = [f"# {folder.name}", "", "![대조표](sheet.png)", ""] + [f"- [{p.stem}]({p.name})" for p in shots]
    index.write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")
    return sheet_path, index


def main() -> int:
    parser = argparse.ArgumentParser(description="캡처 PNG 대조표·목록")
    parser.add_argument("folder")
    parser.add_argument("--columns", type=int, default=3)
    parser.add_argument("--width", type=int, default=420)
    args = parser.parse_args()
    sheet, index = build(Path(args.folder), args.columns, args.width)
    print(f"[sheet] {sheet}\n[sheet] {index}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
