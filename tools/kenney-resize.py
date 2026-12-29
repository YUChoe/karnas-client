#!/usr/bin/env python3
"""Kenney 아이소 미니어처 팩(서재·농장)에서 등록표에 쓰는 그림만 192x384 로 줄여 넣는다.

등록표(godot/scripts/room/kenney_art.gd, wall_sets.gd)의 "팩/파일" 참조를 읽어
`Isometric/<파일>_<N|E|S|W>.png` 를 godot/assets/kenney/<팩>/ 에 만든다. 원본은 256x512 다.

사용법:
  python tools/kenney-resize.py --library <library zip 또는 폴더> --farm <farm zip 또는 폴더> \
      --dungeon <dungeon zip 또는 폴더>
"""

import argparse
import io
import re
import sys
import zipfile
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
REGISTRY_FILES = [
    ROOT / "godot/scripts/room/kenney_art.gd",
    ROOT / "godot/scripts/room/wall_sets.gd",
    ROOT / "godot/scripts/room/ground_tiles.gd",
    ROOT / "tools/road-art.py",
]
OUT = ROOT / "godot/assets/kenney"
TARGET = (192, 384)
DIRECTIONS = "NESW"
REF = re.compile(r'"(library|farm|dungeon)/(\w+)"')


def wanted_refs() -> dict[str, set[str]]:
    refs: dict[str, set[str]] = {"library": set(), "farm": set(), "dungeon": set()}
    for path in REGISTRY_FILES:
        for pack, name in REF.findall(path.read_text(encoding="utf-8")):
            refs[pack].add(name)
    return refs


def open_source(source: Path):
    """name -> bytes 를 돌려주는 함수. zip 이나 압축을 푼 폴더를 받는다."""
    if source.is_file():
        archive = zipfile.ZipFile(source)
        names = {Path(n).as_posix(): n for n in archive.namelist()}

        def read(rel: str) -> bytes:
            return archive.read(names[rel])

        return read

    def read_dir(rel: str) -> bytes:
        return (source / rel).read_bytes()

    return read_dir


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--library", type=Path, required=True)
    parser.add_argument("--farm", type=Path, required=True)
    parser.add_argument("--dungeon", type=Path, required=True)
    args = parser.parse_args()

    sources = {"library": open_source(args.library), "farm": open_source(args.farm),
               "dungeon": open_source(args.dungeon)}
    refs = wanted_refs()
    failed = 0
    for pack, names in refs.items():
        folder = OUT / pack
        folder.mkdir(parents=True, exist_ok=True)
        for name in sorted(names):
            for direction in DIRECTIONS:
                rel = f"Isometric/{name}_{direction}.png"
                try:
                    data = sources[pack](rel)
                except KeyError:
                    print(f"없음: {pack}/{rel}", file=sys.stderr)
                    failed += 1
                    continue
                image = Image.open(io.BytesIO(data)).convert("RGBA")
                if image.size != (256, 512):
                    print(f"크기 {image.size}: {pack}/{rel}", file=sys.stderr)
                image.resize(TARGET, Image.LANCZOS).save(
                    folder / f"{name}_{direction}.png", optimize=True)
        print(f"{pack}: {len(names)}종")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
