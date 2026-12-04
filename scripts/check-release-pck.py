#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""내보낸 .pck 에 어드민 패널 파일이 있는지 본다.

배포 빌드(windows-stable, windows-dev, web)는 어드민 패널을 싣지 않는다(owner 결정
item 86). 내보내기 프리셋의 exclude_filter 가 `scenes/admin/*`, `scripts/admin/*` 를
빼는데, 그것이 실제 산출물에 반영됐는지 .pck 의 파일 목록과 전역 클래스 캐시로
확인한다. 관리자용 빌드(windows-admin)는 `--expect-admin` 으로 반대를 확인한다.

인자로 .pck, 실행 파일(.pck 를 품은 것), 또는 산출물 폴더를 받는다. 폴더면 안의
.pck 를 모두 보고, 없으면 .exe 끝에 붙은 .pck 를 본다.

사용법:
  python scripts/check-release-pck.py build/web
  python scripts/check-release-pck.py build/windows-dev
  python scripts/check-release-pck.py "build/windows/The Karnas Chronicles.exe"
  python scripts/check-release-pck.py --expect-admin build/windows-admin
  python scripts/check-release-pck.py --list build/web    # 파일 목록도 출력

종료 코드: 0 기대와 같음, 1 기대와 다름, 2 읽지 못함
"""

from __future__ import annotations

import argparse
import hashlib
import struct
import sys
from pathlib import Path

PROJECT_DIR = Path(__file__).resolve().parent.parent / "godot"
MAGIC = b"GDPC"
ADMIN_PREFIXES = ("scenes/admin/", "scripts/admin/")
CLASS_CACHE = ".godot/global_script_class_cache.cfg"
# core/io/file_access_pack.h
PACK_DIR_ENCRYPTED = 1 << 0
PACK_REL_FILEBASE = 1 << 1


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


def read_entries(data: bytes) -> dict[str, bytes]:
    """경로(res:// 없이) → 내용. 파일 내용은 클래스 캐시만 채운다."""
    start = pack_start(data)
    fmt, major, minor, _patch, flags = struct.unpack_from("<5I", data, start + 4)
    if fmt < 2:
        raise PackError(f"지원하지 않는 pack 형식 {fmt} (Godot {major}.{minor})")
    if flags & PACK_DIR_ENCRYPTED:
        raise PackError("디렉터리가 암호화된 pack 은 읽지 못합니다")

    (file_base,) = struct.unpack_from("<Q", data, start + 24)
    if flags & PACK_REL_FILEBASE:
        file_base += start
    if fmt >= 3:
        (dir_offset,) = struct.unpack_from("<Q", data, start + 32)
        offset = start + dir_offset
    else:
        offset = start + 32 + 16 * 4

    (count,) = struct.unpack_from("<I", data, offset)
    offset += 4
    entries: dict[str, bytes] = {}
    for _ in range(count):
        (length,) = struct.unpack_from("<I", data, offset)
        offset += 4
        path = data[offset:offset + length].rstrip(b"\0").decode("utf-8")
        offset += length
        file_offset, size = struct.unpack_from("<QQ", data, offset)
        offset += 16 + 16 + 4  # md5, flags
        path = path.removeprefix("res://")
        body = b""
        if path == CLASS_CACHE:
            body = data[file_base + file_offset:file_base + file_offset + size]
        entries[path] = body
    return entries


def targets_of(path: Path) -> list[Path]:
    if path.is_file():
        return [path]
    if path.is_dir():
        packs = sorted(path.glob("*.pck"))
        return packs or sorted(path.glob("*.exe"))
    raise PackError(f"없는 경로입니다: {path}")


def exported_markers() -> dict[str, str]:
    """어드민 씬·리소스가 내보내기에서 바뀌어 놓이는 이름 조각 → 원래 경로.

    `.tscn` 같은 텍스트 리소스는 `.godot/exported/<n>/export-<md5(res://경로)>-<이름>.scn`
    으로 들어간다. 원래 경로가 목록에 남지 않으므로 md5 로 찾는다.
    """
    markers: dict[str, str] = {}
    for prefix in ADMIN_PREFIXES:
        for file in sorted((PROJECT_DIR / prefix).glob("**/*")):
            if file.is_file() and file.suffix not in (".gd", ".uid"):
                res = "res://" + file.relative_to(PROJECT_DIR).as_posix()
                markers["export-" + hashlib.md5(res.encode()).hexdigest() + "-"] = res
    return markers


def admin_hits(entries: dict[str, bytes]) -> list[str]:
    hits = [p for p in entries if p.startswith(ADMIN_PREFIXES)]
    for marker, res in exported_markers().items():
        hits += [f"{p} ({res})" for p in entries if marker in p]
    cache = entries.get(CLASS_CACHE, b"")
    for prefix in ADMIN_PREFIXES:
        if ("res://" + prefix).encode() in cache:
            hits.append(f"{CLASS_CACHE} 에 res://{prefix}")
    return hits


def main() -> int:
    parser = argparse.ArgumentParser(description="배포 .pck 의 어드민 패널 포함 여부 검사")
    parser.add_argument("paths", nargs="+", type=Path)
    parser.add_argument("--expect-admin", action="store_true",
                        help="관리자용 빌드. 어드민 파일이 있어야 통과")
    parser.add_argument("--list", action="store_true", help="파일 목록을 출력")
    args = parser.parse_args()

    failed = False
    for given in args.paths:
        try:
            targets = targets_of(given)
            if not targets:
                raise PackError(f".pck 나 .exe 가 없습니다: {given}")
            for target in targets:
                entries = read_entries(target.read_bytes())
                hits = admin_hits(entries)
                if args.list:
                    for name in sorted(entries):
                        print(f"  {name}")
                ok = bool(hits) if args.expect_admin else not hits
                state = "OK  " if ok else "FAIL"
                want = "있어야 함" if args.expect_admin else "없어야 함"
                print(f"{state} {target} 파일 {len(entries)}개, 어드민 {len(hits)}개({want})")
                if not ok and hits:
                    for hit in hits:
                        print(f"     {hit}")
                failed |= not ok
        except (PackError, OSError, struct.error, UnicodeDecodeError) as error:
            print(f"ERROR {given}: {error}", file=sys.stderr)
            return 2
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
