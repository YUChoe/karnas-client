#!/usr/bin/env python3
"""배포 폴더의 licenses/ 에 에셋 출처 파일과 THIRD_PARTY.md 를 둔다.

    python scripts/collect-licenses.py <godot 프로젝트> <licenses 폴더>

- <프로젝트>/assets 아래의 출처 파일(CREDITS*, LICENSE*, LICENCE*, COPYING*, NOTICE*,
  *readme*)을 licenses/assets/<원래 경로> 로 복사한다. 새 에셋 폴더도 이름 규칙만 맞으면
  들어간다.
- 각 CREDITS*.md 와 resources/fonts/README.md 의 `## Summary` 표(에셋, 저작자, 라이선스,
  출처[, 라이선스 파일])를 모아 licenses/THIRD_PARTY.md 한 장으로 쓴다.
- 출처 파일이 있는 폴더에 Summary 표가 든 CREDITS*.md 가 없으면 실패한다. THIRD_PARTY.md
  에서 에셋이 빠지는 것을 막는다.
"""

import fnmatch
import shutil
import sys
from pathlib import Path

SOURCE_PATTERNS = ("credits*", "license*", "licence*", "copying*", "notice*", "*readme*")
SUMMARY_HEADING = "## summary"
FONT_README = Path("resources/fonts/README.md")


def is_source_file(path: Path) -> bool:
    name = path.name.lower()
    if name.endswith(".import"):
        return False
    return any(fnmatch.fnmatch(name, pattern) for pattern in SOURCE_PATTERNS)


def parse_summary(path: Path) -> list[list[str]]:
    """`## Summary` 바로 아래 표의 데이터 행을 칸 목록으로 돌려준다."""
    rows: list[list[str]] = []
    in_section = False
    in_table = False
    for line in path.read_text(encoding="utf-8").splitlines():
        stripped = line.strip()
        if not in_section:
            in_section = stripped.lower() == SUMMARY_HEADING
            continue
        if stripped.startswith("|"):
            in_table = True
            cells = [c.strip() for c in stripped.strip("|").split("|")]
            # 머리 행과 구분 행은 뺀다
            if cells and cells[0].lower() == "asset":
                continue
            if all(set(c) <= set("-: ") for c in cells):
                continue
            if len(cells) < 4 or not all(cells[:4]):
                raise ValueError(f"{path}: Summary 행은 4칸(에셋, 저작자, 라이선스, 출처)이 필요합니다: {line}")
            rows.append(cells)
        elif in_table or stripped.startswith("#"):
            break
    return rows


def md_cell(text: str) -> str:
    return text.replace("|", "\\|")


def main() -> int:
    # Windows 콘솔 기본 인코딩(cp949)으로 쓰면 Git Bash 에서 한글이 깨진다
    sys.stderr.reconfigure(encoding="utf-8")
    if len(sys.argv) != 3:
        print(__doc__, file=sys.stderr)
        return 2
    project = Path(sys.argv[1])
    out = Path(sys.argv[2])
    assets = project / "assets"

    sources = sorted(p for p in assets.rglob("*") if p.is_file() and is_source_file(p))
    entries: list[tuple[list[str], str]] = []
    missing: list[str] = []

    for folder in sorted({p.parent for p in sources}):
        credits = [p for p in sources if p.parent == folder and p.name.lower().startswith("credits")
                   and p.suffix.lower() == ".md"]
        rows = [(row, p) for p in credits for row in parse_summary(p)]
        if not rows:
            missing.append(folder.relative_to(project).as_posix())
            continue
        for row, credits_path in rows:
            entries.append((row, "assets/" + credits_path.relative_to(assets).as_posix()))

    if missing:
        print("FAIL 출처 파일이 있으나 `## Summary` 표가 든 CREDITS.md 가 없는 폴더:", file=sys.stderr)
        for folder in missing:
            print(f"  {folder}", file=sys.stderr)
        return 1

    for row in parse_summary(project / FONT_README):
        entries.append((row, ""))

    for src in sources:
        dst = out / "assets" / src.relative_to(assets)
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(src, dst)

    lines = [
        "# Third-party assets",
        "",
        "This build includes the following third-party assets. The files named in the last column",
        "(relative to this folder) hold the full credits and license texts.",
        "",
        "| Asset | Author | License | Source | Details |",
        "|---|---|---|---|---|",
    ]
    for row, details in entries:
        asset, author, license_name, source = row[:4]
        detail = row[4] if len(row) > 4 and row[4] else details
        lines.append("| " + " | ".join(md_cell(c) for c in (asset, author, license_name, source, detail)) + " |")
    out.mkdir(parents=True, exist_ok=True)
    (out / "THIRD_PARTY.md").write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
