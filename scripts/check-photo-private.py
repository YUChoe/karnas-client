#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""저장소와 산출물에 포토 모드(tools/photo-mode)의 비공개 자료가 없는지 본다.

1. `launch_gate.gd` 의 해시로 되는 글자열(원문)이 없다
2. 기록한 장면 파일이 없다
3. 포토 폴더의 로컬 경로가 없다

사용법:
  python scripts/check-photo-private.py                 # 저장소(추적 파일과 아직 더하지 않은 파일)
  python scripts/check-photo-private.py build/windows   # 저장소와 산출물(.pck, .exe, 폴더)

종료 코드: 0 없음, 1 있음. 찾은 값은 적지 않고 파일 이름만 적는다.
"""

import hashlib
import re
import subprocess
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
GATE = REPO / "godot/scenes/boot/launch_gate.gd"
TOKEN = re.compile(rb"[A-Za-z0-9_-]{16,256}")
SCENE = re.compile(rb'"frames"\s*:\s*\[\s*\{\s*"d"\s*:')
LOCAL_PATH = re.compile(rb"Users[\\/]+[^\\/\s\"']+[\\/]+karnas-dev[\\/]+photo", re.IGNORECASE)


def problems(data: bytes, digest: str) -> list[str]:
    found = []
    if any(hashlib.sha256(token).hexdigest() == digest for token in set(TOKEN.findall(data))):
        found.append("실행 인자의 원문")
    if SCENE.search(data):
        found.append("기록한 장면")
    if LOCAL_PATH.search(data):
        found.append("포토 폴더의 로컬 경로")
    return found


def repo_files() -> list[Path]:
    listed = subprocess.run(["git", "ls-files", "-z", "--cached", "--others", "--exclude-standard"],
                            cwd=REPO, capture_output=True, check=True).stdout
    return [path for name in listed.decode("utf-8").split("\0") if name and (path := REPO / name).is_file()]


def main() -> int:
    sys.stdout.reconfigure(errors="replace")
    match = re.search(r'DIGEST := "([0-9a-f]{64})"', GATE.read_text(encoding="utf-8"))
    if match is None:
        print(f"FAIL {GATE.name} 에서 해시를 읽지 못했습니다")
        return 1
    files = repo_files()
    for target in map(Path, sys.argv[1:]):
        files += [p for p in target.rglob("*") if p.is_file()] if target.is_dir() else [target]
    failed = 0
    for path in files:
        for problem in problems(path.read_bytes(), match.group(1)):
            failed += 1
            print(f"FAIL {path}: {problem}")
    print(f"파일 {len(files)}개, 비공개 자료 {failed}건")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
