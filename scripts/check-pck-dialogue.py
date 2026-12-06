#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""내보낸 .pck 에 NPC 대사 문장이 없는지 본다(content-download 5.4, item 54).

NPC 대사는 실행 파일에 두지 않고 접속할 때 서버 대사 묶음으로 내려받는다. 이 스크립트는
두 가지를 본다.

1. .pck 파일 목록에 옛 `resources/translations/dialogue.json` 이 없다
2. 콘텐츠 루트를 찾으면 그 `translations/dialogue.json`(서버 묶음 원본)의 문장이 .pck
   바이트에 없다. UTF-8 24바이트 미만 문장, JSON 에서 이스케이프되는 문자가 든 문장,
   클라이언트 화면 문구에 똑같이 있는 문장(상점 안내처럼 같은 말을 쓰는 것)은 뺀다

콘텐츠 루트는 `--content-root`, `KARNAS_CONTENT_DIR`, `SERVER_REPO/configs`, 형제
`karnas-server/configs` 순으로 찾는다. 못 찾으면 2 는 건너뛰고 그렇다고 출력한다.

인자로 .pck, 실행 파일(.pck 를 품은 것), 또는 산출물 폴더를 받는다.

사용법:
  python scripts/check-pck-dialogue.py build/web
  SERVER_REPO=../karnas-server python scripts/check-pck-dialogue.py build/windows-dev
  python scripts/check-pck-dialogue.py --content-root ../karnas-server/configs "build/windows/The Karnas Chronicles.exe"

종료 코드: 0 대사 없음, 1 대사 있음, 2 읽지 못함
"""

from __future__ import annotations

import argparse
import json
import os
import struct
import sys
from pathlib import Path

PROJECT_DIR = Path(__file__).resolve().parent.parent / "godot"
MAGIC = b"GDPC"
DIALOGUE_FILE = "resources/translations/dialogue.json"
BUNDLE_SOURCE = Path("translations") / "dialogue.json"
# 짧은 문장("Bye." 같은)은 다른 파일에도 우연히 있을 수 있어 뺀다
MIN_SENTENCE_BYTES = 24
# core/io/file_access_pack.h
PACK_DIR_ENCRYPTED = 1 << 0


class PackError(Exception):
    pass


def pack_start(data: bytes) -> int:
    """독립 .pck 면 0, 실행 파일에 붙은 것이면 그 시작 위치."""
    if data[:4] == MAGIC:
        return 0
    if len(data) >= 12 and data[-4:] == MAGIC:
        (size,) = struct.unpack_from("<Q", data, len(data) - 12)
        start = len(data) - 12 - size
        if start >= 0 and data[start:start + 4] == MAGIC:
            return start
    raise PackError("Godot .pck 가 아닙니다(GDPC 없음)")


def pack_paths(data: bytes) -> list[str]:
    """.pck 안의 파일 경로(res:// 없이)."""
    start = pack_start(data)
    fmt, major, minor, _patch, flags = struct.unpack_from("<5I", data, start + 4)
    if fmt < 2:
        raise PackError(f"지원하지 않는 pack 형식 {fmt} (Godot {major}.{minor})")
    if flags & PACK_DIR_ENCRYPTED:
        raise PackError("디렉터리가 암호화된 pack 은 읽지 못합니다")
    if fmt >= 3:
        (dir_offset,) = struct.unpack_from("<Q", data, start + 32)
        offset = start + dir_offset
    else:
        offset = start + 32 + 16 * 4
    (count,) = struct.unpack_from("<I", data, offset)
    offset += 4
    paths = []
    for _ in range(count):
        (length,) = struct.unpack_from("<I", data, offset)
        offset += 4
        paths.append(data[offset:offset + length].rstrip(b"\0").decode("utf-8").removeprefix("res://"))
        offset += length + 16 + 16 + 4  # offset·size, md5, flags
    return paths


def targets_of(path: Path) -> list[Path]:
    if path.is_file():
        return [path]
    if path.is_dir():
        packs = sorted(path.glob("*.pck"))
        return packs or sorted(path.glob("*.exe"))
    raise PackError(f"없는 경로입니다: {path}")


def content_root(given: Path | None) -> Path | None:
    """대사 묶음 원본이 있는 콘텐츠 루트. 못 찾으면 None."""
    candidates = [given] if given else []
    env = os.environ.get("KARNAS_CONTENT_DIR", "").strip()
    if env:
        candidates.append(Path(env))
    server = os.environ.get("SERVER_REPO", "").strip()
    if server:
        candidates.append(Path(server) / "configs")
    candidates.append(PROJECT_DIR.parent.parent / "karnas-server" / "configs")
    for root in candidates:
        if (root / BUNDLE_SOURCE).is_file():
            return root
    return None


def texts_of(path: Path) -> set[str]:
    raw = json.loads(path.read_text(encoding="utf-8"))
    return {text for by_locale in raw.values() for text in by_locale.values() if isinstance(text, str)}


def dialogue_sentences(root: Path) -> list[bytes]:
    ui: set[str] = set()
    for path in sorted((PROJECT_DIR / "resources" / "translations").glob("*.json")):
        ui |= texts_of(path)
    out = set()
    for text in texts_of(root / BUNDLE_SOURCE) - ui:
        data = text.encode("utf-8")
        if len(data) >= MIN_SENTENCE_BYTES and '"' not in text and "\\" not in text:
            out.add(data)
    return sorted(out)


def hits_of(data: bytes, sentences: list[bytes]) -> list[str]:
    hits = [p for p in pack_paths(data) if p == DIALOGUE_FILE or p.startswith(DIALOGUE_FILE + ".")]
    found = [s for s in sentences if s in data]
    hits += [f"문장: {s[:40].decode('utf-8', 'replace')}…" for s in found[:5]]
    if len(found) > 5:
        hits.append(f"문장 {len(found) - 5}개 더")
    return hits


def main() -> int:
    parser = argparse.ArgumentParser(description="배포 .pck 의 NPC 대사 포함 여부 검사")
    parser.add_argument("paths", nargs="+", type=Path)
    parser.add_argument("--content-root", type=Path, default=None,
                        help="대사 묶음 원본이 있는 콘텐츠 루트(서버 configs)")
    args = parser.parse_args()

    root = content_root(args.content_root)
    sentences = dialogue_sentences(root) if root else []
    if root:
        print(f"대사 문장 검사: {root / BUNDLE_SOURCE} 의 문장 {len(sentences)}개")
    else:
        print("대사 문장 검사 건너뜀: 콘텐츠 루트를 찾지 못함(파일 목록만 봄)")

    failed = False
    for given in args.paths:
        try:
            targets = targets_of(given)
            if not targets:
                raise PackError(f".pck 나 .exe 가 없습니다: {given}")
            for target in targets:
                hits = hits_of(target.read_bytes(), sentences)
                print(f"{'FAIL' if hits else 'OK  '} {target} NPC 대사 {len(hits)}건(없어야 함)")
                for hit in hits:
                    print(f"     {hit}")
                failed |= bool(hits)
        except (PackError, OSError, struct.error, UnicodeDecodeError, json.JSONDecodeError) as error:
            print(f"ERROR {given}: {error}", file=sys.stderr)
            return 2
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
