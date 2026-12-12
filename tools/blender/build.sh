#!/usr/bin/env bash
#
# 외형 2단계 3D 자산 전체를 다시 만든다(godot/assets/look3d/).
#
#   1. 보관한 Quaternius Standard zip 셋에서 필요한 파일만 임시 폴더에 푼다(unpack.py)
#   2. Blender 헤드리스로 rig·부위 glb·텍스처·manifest 를 만든다(build_assets.py)
#   3. Godot 로 `.import` 를 만들고 가져오기 설정을 맞춘다(godot_import.py)
#   4. 검수 장면(모든 값 x 체형 2)을 렌더한다(review.py)
#
# 다시 돌리면 같은 파일이 나온다(같은 Blender·Godot 판에서). 임시 폴더는 끝나면 지운다.
#
# 사용법:
#   bash tools/blender/build.sh <zip 보관 폴더> [검수 그림 png]
#   BLENDER_BIN=... GODOT_BIN=... bash tools/blender/build.sh ...
#   SKIP_IMPORT=1 / SKIP_REVIEW=1 로 3·4 단계를 건너뛴다

set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
BLENDER_BIN="${BLENDER_BIN:-/c/Users/USER/tools/blender-5.2.5-windows-x64/blender.exe}"
GODOT_BIN="${GODOT_BIN:-/c/Users/USER/Documents/Godot_v4.7.1-stable_win64/Godot_v4.7.1-stable_win64_console.exe}"
PYTHON="${PYTHON:-$(command -v python3 || command -v python)}"

if [ $# -lt 1 ] || [ ! -d "$1" ]; then
  sed -n '2,16p' "${BASH_SOURCE[0]}"
  exit 2
fi
archive="$1"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
review="${2:-$work/review.png}"
assets="$ROOT/godot/assets/look3d"

"$PYTHON" -I "$HERE/unpack.py" "$archive" "$work/packs"
"$BLENDER_BIN" -b --factory-startup -P "$HERE/build_assets.py" -- "$work/packs" "$assets" "$work/report.json" \
  > "$work/build.log" 2>&1 || { tail -40 "$work/build.log"; exit 1; }
grep -E '^(부위|manifest)' "$work/build.log"

if [ -z "${SKIP_IMPORT:-}" ]; then
  "$PYTHON" -I "$HERE/godot_import.py" "$GODOT_BIN"
fi
if [ -z "${SKIP_REVIEW:-}" ]; then
  "$BLENDER_BIN" -b --factory-startup -P "$HERE/review.py" -- "$assets" "$ROOT/godot/resources/looks/catalog.json" \
    "$review" > "$work/review.log" 2>&1 || { tail -40 "$work/review.log"; exit 1; }
  grep '^검수 장면' "$work/review.log"
fi
