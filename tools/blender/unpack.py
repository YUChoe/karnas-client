#!/usr/bin/env python3
"""Quaternius Standard 팩 zip 셋에서 파이프라인이 읽는 파일만 작업 폴더에 푼다.

사용법: python -I tools/blender/unpack.py <zip 보관 폴더> <작업 폴더>
FBX·Unity 판과 새 판 옷(`Exports`)은 풀지 않는다(옷은 무료 몸과 바인드 자세가 같은 `Legacy` 판을 쓴다).
"""

import sys
import zipfile
from pathlib import Path

PACKS = {
    "Universal Base Characters[Standard].zip": "ubc",
    "Modular Character Outfits - Fantasy[Standard].zip": "mco",
    "Universal Animation Library[Standard].zip": "ual",
}
# 풀지 않는 것: FBX·Unity 판, 노멀 맵, 미리보기 그림, 뿌리 이동 동작 판
SKIP = ("FBX", "Unity", "Normals", "Preview", "_Setup.png", "_RM.glb", "Origin at 0")


def wanted(name: str) -> bool:
    if name.endswith("/") or any(s in name for s in SKIP):
        return False
    # 옷은 새 판(`<팩>/Exports/...`)을 빼고 옛 판(`<팩>/Legacy/Exports/...`)만 둔다
    return not name.split("/", 1)[-1].startswith("Exports/")


def main() -> int:
    src, out = Path(sys.argv[1]), Path(sys.argv[2])
    for zname, short in PACKS.items():
        with zipfile.ZipFile(src / zname) as zf:
            for info in zf.infolist():
                if not wanted(info.filename):
                    continue
                rel = info.filename.split("/", 1)[1]
                dest = out / short / rel
                dest.parent.mkdir(parents=True, exist_ok=True)
                dest.write_bytes(zf.read(info))
    print("unpacked", out)
    return 0


if __name__ == "__main__":
    sys.exit(main())
