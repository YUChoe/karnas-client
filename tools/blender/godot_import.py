#!/usr/bin/env python3
"""look3d 자산의 Godot `.import` 파일을 만들고 가져오기 설정을 형식(asset-format.md 1장)대로 맞춘다.

사용법: python -I tools/blender/godot_import.py <godot 실행 파일>

1. 원본이 없는 `.import` 를 지운다(빠진 부위).
2. `godot --headless --path godot --import` 로 새 파일의 `.import` 를 만든다.
3. [params] 를 고친다. 부위 glb: 동작 가져오기 끔, LOD·그림자 메시·빛 굽기 끔. rig.glb: 동작 가져오기 켬.
   텍스처: 밉맵 만듦(굽기에서 줄여 그릴 때 깨끗하게).
4. 고친 설정으로 다시 가져온다.
"""

import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PROJECT = ROOT / "godot"
ASSETS = PROJECT / "assets/look3d"
MESH_OFF = {"meshes/generate_lods": "false", "meshes/create_shadow_meshes": "false", "meshes/light_baking": "0"}
PARAMS = {
    "parts": {"animation/import": "false", **MESH_OFF},
    "rig": {"animation/import": "true", **MESH_OFF},
    "tex": {"mipmaps/generate": "true"},
}


def kind(path: Path) -> str:
    if path.name == "rig.glb.import":
        return "rig"
    return path.parent.name


def patch(path: Path, params: dict[str, str]) -> bool:
    text = path.read_text(encoding="utf-8")
    new = text
    for key, value in params.items():
        pattern = re.compile(rf"^{re.escape(key)}=.*$", re.M)
        if not pattern.search(new):
            raise KeyError(f"{path.name}: [params] 에 {key} 가 없다")
        new = pattern.sub(f"{key}={value}", new)
    if new != text:
        path.write_text(new, encoding="utf-8", newline="\n")
    return new != text


def missing() -> list[Path]:
    return [p for p in ASSETS.rglob("*") if p.suffix in (".glb", ".png") and not Path(f"{p}.import").exists()]


def run_import(godot: str) -> None:
    """첫 `--import` 는 가끔 결과를 다 남기지 못하고 끝난다(scripts/lib/godot-import.sh). 한 번 더 돌린다."""
    for _ in range(2):
        subprocess.run([godot, "--headless", "--path", str(PROJECT), "--import"], check=False,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=900)
        if not missing():
            return


def main() -> int:
    sys.stdout.reconfigure(encoding="utf-8")
    godot = sys.argv[1]
    for imp in ASSETS.rglob("*.import"):
        if not imp.with_suffix("").exists():
            imp.unlink()
    run_import(godot)
    changed = False
    for imp in sorted(ASSETS.rglob("*.import")):
        changed |= patch(imp, PARAMS[kind(imp)])
    if changed:
        subprocess.run([godot, "--headless", "--path", str(PROJECT), "--import"], check=False,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=900)
    if missing():
        print("`.import` 가 없는 파일:", *missing(), sep="\n  ", file=sys.stderr)
        return 1
    print("import 파일", len(list(ASSETS.rglob("*.import"))))
    return 0


if __name__ == "__main__":
    sys.exit(main())
