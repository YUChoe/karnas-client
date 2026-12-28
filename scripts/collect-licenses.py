#!/usr/bin/env python3
"""아셋 출처 파일에서 배포 폴더의 licenses/ 와 정보 화면 목록(credits.json)을 만든다.

    python scripts/collect-licenses.py <godot 프로젝트> <licenses 폴더>   # 배포 폴더(빌드가 부른다)
    python scripts/collect-licenses.py --write [<godot 프로젝트>]         # credits.json 을 다시 쓴다
    python scripts/collect-licenses.py --check [<godot 프로젝트>]         # credits.json 이 최신인지 본다

- <프로젝트>/assets 아래의 출처 파일(CREDITS*, LICENSE*, LICENCE*, COPYING*, NOTICE*,
  *readme*)을 licenses/assets/<원래 경로> 로 복사한다. 새 아셋 폴더도 이름 규칙에 맞으면
  들어간다. resources 아래 그림·모델·소리 폴더(logo, icon 등)도 CREDITS.md 를 두고 같이 복사한다.
- 각 CREDITS*.md 와 resources/fonts/README.md 의 `## Summary` 표를 모아 licenses/THIRD_PARTY.md 와
  resources/credits/credits.json 을 만든다. 클라이언트의 정보 화면이 credits.json 을 읽는다.
  배포 빌드는 md·txt 를 담지 않으므로 라이선스 원문도 credits.json 에 넣는다.
- 표의 머리 칸: Asset, Author, License, Source 는 꼭 있어야 한다. 더 둘 수 있는 칸은
  License file(원문 파일, 쉼표로 여럿, CREDITS 파일 폴더 기준), Changes(바꾼 것), AI(AI 도움 표기),
  Kind(art, model, icon, font, sound, shader, other), License URL, Details(THIRD_PARTY.md 의 마지막 칸).
- 실패하는 경우: 아셋 파일이 든 폴더(assets 아래 전부, resources 아래 그림·모델·소리)가 자기나 위 폴더의 Summary 표에 덮이지 않음, 출처가 http(s) 가
  아님, 원문 파일이 없음, CC BY 계열에 만든 사람·라이선스 주소·바꾼 것 칸이 비어 있음, --check 에서
  credits.json 이 다시 만든 것과 다름.
"""

import fnmatch
import json
import re
import shutil
import sys
from pathlib import Path

SOURCE_PATTERNS = ("credits*", "license*", "licence*", "copying*", "notice*", "*readme*")
SUMMARY_HEADING = "## summary"
FONT_README = Path("resources/fonts/README.md")
CREDITS_JSON = Path("resources/credits/credits.json")
DEFAULT_PROJECT = Path(__file__).resolve().parent.parent / "godot"
REQUIRED = ("asset", "author", "license", "source")
KINDS = ("art", "model", "icon", "font", "sound", "shader", "other")
MODEL_EXT = {".glb", ".gltf", ".fbx", ".obj", ".blend", ".dae"}
SOUND_EXT = {".ogg", ".wav", ".mp3", ".flac"}
SHADER_EXT = {".gdshader", ".shader"}
IMAGE_EXT = {".png", ".svg", ".ico", ".jpg", ".jpeg", ".webp", ".bmp", ".tga", ".exr", ".hdr"}
MEDIA_EXT = IMAGE_EXT | MODEL_EXT | SOUND_EXT
RESOURCES = Path("resources")
# 원문 머리의 저작권 줄(Copyright 2020 ..., Copyright (c) 2012 ...). 본문의 Copyright Holder 는 뺀다
COPYRIGHT_LINE = re.compile(r"^copyright\s+(\(c\)\s+|©\s+)?\d{4}", re.IGNORECASE)
# 원문 파일이 없어도 되는 라이선스. 직접 만든 것이다
OWN_WORK = "own work"
LICENSE_URLS = {
    "cc0 1.0": "https://creativecommons.org/publicdomain/zero/1.0/",
    "cc by 3.0": "https://creativecommons.org/licenses/by/3.0/",
    "cc by 4.0": "https://creativecommons.org/licenses/by/4.0/",
    "cc by-sa 3.0": "https://creativecommons.org/licenses/by-sa/3.0/",
    "cc by-sa 4.0": "https://creativecommons.org/licenses/by-sa/4.0/",
    "sil ofl 1.1": "https://openfontlicense.org/open-font-license-official-text/",
}


class CreditsError(Exception):
    pass


def is_source_file(path: Path) -> bool:
    name = path.name.lower()
    if name.endswith(".import"):
        return False
    return any(fnmatch.fnmatch(name, pattern) for pattern in SOURCE_PATTERNS)


def is_asset_file(path: Path) -> bool:
    return path.is_file() and not path.name.endswith((".import", ".uid")) and not is_source_file(path)


def parse_summary(path: Path) -> list[dict[str, str]]:
    """`## Summary` 바로 아래 표의 데이터 행을 머리 칸 이름(소문자) → 값 으로 돌려준다."""
    rows: list[dict[str, str]] = []
    header: list[str] = []
    in_section = False
    for line in path.read_text(encoding="utf-8").splitlines():
        stripped = line.strip()
        if not in_section:
            in_section = stripped.lower() == SUMMARY_HEADING
            continue
        if not stripped.startswith("|"):
            if header or stripped.startswith("#"):
                break
            continue
        cells = [c.strip() for c in stripped.strip("|").split("|")]
        if not header:
            header = [c.lower() for c in cells]
            if tuple(header[:4]) != REQUIRED:
                raise CreditsError(f"{path}: Summary 머리 칸은 Asset, Author, License, Source 로 시작해야 합니다: {line}")
            continue
        if all(set(c) <= set("-: ") for c in cells):
            continue
        row = {name: (cells[i] if i < len(cells) else "") for i, name in enumerate(header)}
        if not all(row[name] for name in REQUIRED):
            raise CreditsError(f"{path}: Summary 의 앞 4칸(아셋, 저작자, 라이선스, 출처)이 필요합니다: {line}")
        rows.append(row)
    return rows


def md_cell(text: str) -> str:
    return text.replace("|", "\\|")


def infer_kind(folder: Path, top: Path) -> str:
    """폴더 이름과 든 파일 종류로 묶음을 정한다. 표의 Kind 칸이 있으면 그것이 이긴다."""
    if "icons" in {p.lower() for p in folder.relative_to(top.parent).parts}:
        return "icon"
    suffixes = {p.suffix.lower() for p in folder.rglob("*") if is_asset_file(p)}
    for kind, exts in (("model", MODEL_EXT), ("sound", SOUND_EXT), ("shader", SHADER_EXT)):
        if suffixes & exts:
            return kind
    return "art"


def credits_files(project: Path) -> list[Path]:
    """assets 와 resources 아래의 CREDITS*.md 파일."""
    return sorted(p for root in (project / "assets", project / RESOURCES) for p in root.rglob("*")
                  if p.is_file() and p.name.lower().startswith("credits") and p.suffix.lower() == ".md")


def license_url(row: dict[str, str]) -> str:
    return row.get("license url") or LICENSE_URLS.get(row["license"].lower(), "")


def copyright_lines(text: str) -> list[str]:
    return [line.strip() for line in text.splitlines() if COPYRIGHT_LINE.match(line.strip())]


class Collector:
    def __init__(self, project: Path) -> None:
        self.project = project
        self.assets = project / "assets"
        self.texts: dict[str, str] = {}
        self.entries: list[dict] = []
        self.table: list[tuple[str, str, str, str, str]] = []
        self.errors: list[str] = []

    def text_key(self, path: Path) -> str:
        key = path.resolve().relative_to(self.project.resolve()).as_posix()
        if key not in self.texts:
            self.texts[key] = path.read_text(encoding="utf-8").replace("\r\n", "\n").strip() + "\n"
        return key

    def licence_files(self, row: dict[str, str], folder: Path) -> list[Path]:
        names = [n.strip() for n in row.get("license file", "").split(",") if n.strip()]
        if names:
            return [folder / n for n in names]
        return sorted(p for p in folder.iterdir() if p.is_file() and p.suffix.lower() == ".txt"
                      and p.name.lower().startswith(("license", "licence")))

    def add(self, row: dict[str, str], folder: Path, kind: str, origin: str, details: str) -> None:
        where = f"{origin}: {row['asset']}"
        files = self.licence_files(row, folder)
        missing = [p for p in files if not p.is_file()]
        if missing:
            self.errors.append(f"{where}: 원문 파일 없음 {', '.join(p.name for p in missing)}")
            return
        if not files and row["license"].lower() != OWN_WORK:
            self.errors.append(f"{where}: 라이선스 원문 파일(LICENSE*.txt 나 License file 칸)이 없음")
        if not row["source"].startswith(("https://", "http://")):
            self.errors.append(f"{where}: 출처가 http(s) 주소가 아님 {row['source']}")
        url = license_url(row)
        if row["license"].upper().startswith("CC BY") and not (url and row.get("changes")):
            self.errors.append(f"{where}: CC BY 는 라이선스 주소와 Changes 칸(바꾼 것, 없으면 None)이 필요함")
        kind = row.get("kind", "").lower() or kind
        if kind not in KINDS:
            self.errors.append(f"{where}: 모르는 Kind {kind}")
        keys = [self.text_key(p) for p in files]
        copyright: list[str] = []
        for key in keys:
            copyright += [c for c in copyright_lines(self.texts[key]) if c not in copyright]
        self.entries.append({
            "kind": kind,
            "asset": row["asset"],
            "author": row["author"],
            "license": row["license"],
            "license_url": url,
            "source": row["source"],
            "changes": row.get("changes", ""),
            "ai": row.get("ai", ""),
            "copyright": copyright if kind == "font" else [],
            "texts": keys,
            "credits": origin,
        })
        self.table.append((row["asset"], row["author"], row["license"], row["source"], row.get("details") or details))

    def media_folders(self) -> set[Path]:
        """출처 표가 있어야 하는 폴더. assets 아래는 모든 아셋 파일, resources 아래는 그림·모델·소리 파일이 든 곳."""
        folders = {p.parent for p in self.assets.rglob("*") if is_asset_file(p)}
        folders |= {p.parent for p in (self.project / RESOURCES).rglob("*")
                    if is_asset_file(p) and p.suffix.lower() in MEDIA_EXT}
        return folders

    def collect(self) -> None:
        credits = credits_files(self.project)
        covered: set[Path] = set()
        for path in credits:
            rows = parse_summary(path)
            if not rows:
                continue
            covered.add(path.parent)
            kind = infer_kind(path.parent, self.assets)
            details = path.relative_to(self.project).as_posix()
            for row in rows:
                self.add(row, path.parent, kind, details, details)
        # 글꼴은 resources/fonts/README.md 의 표가 덮는다
        covered.add((self.project / FONT_README).parent)
        for folder in sorted(self.media_folders()):
            if not any(c == folder or c in folder.parents for c in covered):
                self.errors.append(f"{folder.relative_to(self.project).as_posix()}: 출처 표가 없음"
                                   " (이 폴더나 위 폴더에 `## Summary` 표가 든 CREDITS.md 가 필요함)")
        fonts = self.project / FONT_README
        for row in parse_summary(fonts):
            self.add(row, fonts.parent, "font", FONT_README.as_posix(), row.get("license file", ""))
        order = {kind: i for i, kind in enumerate(KINDS)}
        self.entries.sort(key=lambda e: order.get(e["kind"], len(KINDS)))

    def credits_json(self) -> str:
        data = {"format": 1, "entries": self.entries, "texts": self.texts}
        return json.dumps(data, ensure_ascii=False, indent=1) + "\n"

    def third_party_md(self) -> str:
        lines = [
            "# Third-party assets",
            "",
            "This build includes the following third-party assets. The files named in the last column",
            "(relative to this folder) hold the full credits and licence texts.",
            "",
            "| Asset | Author | Licence | Source | Details |",
            "|---|---|---|---|---|",
        ]
        for cells in self.table:
            lines.append("| " + " | ".join(md_cell(c) for c in cells) + " |")
        return "\n".join(lines) + "\n"


def write_package(project: Path, out: Path, collector: Collector) -> None:
    assets = project / "assets"
    sources = {p for p in assets.rglob("*") if p.is_file() and is_source_file(p)}
    # resources 아래는 CREDITS 가 있는 폴더의 출처 파일만(글꼴 원문은 package.sh 가 따로 복사한다)
    for credits in credits_files(project):
        if assets not in credits.parents:
            sources |= {p for p in credits.parent.iterdir() if p.is_file() and is_source_file(p)}
    for src in sorted(sources):
        dst = out / src.relative_to(project)
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(src, dst)
    out.mkdir(parents=True, exist_ok=True)
    (out / "THIRD_PARTY.md").write_text(collector.third_party_md(), encoding="utf-8", newline="\n")


def main(argv: list[str]) -> int:
    # Windows 콘솔 기본 인코딩(cp949)으로 쓰면 Git Bash 에서 한글이 깨진다
    sys.stderr.reconfigure(encoding="utf-8")
    mode = argv[0] if argv and argv[0] in ("--write", "--check") else ""
    args = argv[1:] if mode else argv
    if (mode and len(args) > 1) or (not mode and len(args) != 2):
        print(__doc__, file=sys.stderr)
        return 2
    project = Path(args[0]) if args else DEFAULT_PROJECT
    collector = Collector(project)
    try:
        collector.collect()
    except CreditsError as error:
        collector.errors.append(str(error))
    if collector.errors:
        print("FAIL 아셋 출처:", file=sys.stderr)
        for line in collector.errors:
            print(f"  {line}", file=sys.stderr)
        return 1

    target = project / CREDITS_JSON
    text = collector.credits_json()
    if mode == "--write":
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(text, encoding="utf-8", newline="\n")
        return 0
    current = target.read_text(encoding="utf-8") if target.is_file() else ""
    if current != text:
        print(f"FAIL {CREDITS_JSON.as_posix()} 가 출처 파일과 다릅니다. "
              "python scripts/collect-licenses.py --write 로 다시 만듭니다", file=sys.stderr)
        return 1
    if not mode:
        write_package(project, Path(args[1]), collector)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
