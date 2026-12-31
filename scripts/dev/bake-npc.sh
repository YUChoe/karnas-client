#!/usr/bin/env bash
#
# NPC 그림 굽기(item 174): godot/resources/looks/npc_looks.json 의 NPC 를 플레이어와 같은 3D 굽기로 구워
# godot/assets/npc_sheets/<열쇠>.png 와 godot/scripts/room/npc_sheet_paths.gd 를 만들고 임포트까지 한다.
# 창이 뜬다(헤드리스에서는 그릴 수 없다). 자세한 것은 docs/npc-art.md.
#
# 사용법:
#   bash scripts/dev/bake-npc.sh                  # 데이터의 모든 NPC
#   bash scripts/dev/bake-npc.sh npc/sentry_rolf  # 그 열쇠만 다시(경로 표는 늘 전체를 다시 쓴다)
#   bash scripts/dev/bake-npc.sh --poses monster/template_mercenary  # 자세 그림만(docs/npc-art.md 3단계)
#   bash scripts/dev/bake-npc.sh --faces          # 얼굴 초상만
#   bash scripts/dev/bake-npc.sh --figures        # 배경 인물·판자 가림막 사물 그림(assets/figures)
#
# GODOT_BIN 으로 Godot 위치를 바꾼다. 굽기 출력은 임시 파일에 받았다가 보여 준다.

set -uo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
PROJECT_DIR="$REPO_DIR/godot"
GODOT_BIN="${GODOT_BIN:-/c/Users/USER/Documents/Godot_v4.7.1-stable_win64/Godot_v4.7.1-stable_win64_console.exe}"
BAKE_TIMEOUT="${BAKE_TIMEOUT:-300}"

if [ ! -x "$GODOT_BIN" ]; then
  echo "Godot 실행 파일을 찾을 수 없습니다: $GODOT_BIN (GODOT_BIN 으로 지정)" >&2
  exit 2
fi

# 새 클래스 등록(class_name 캐시)과 .import 가 있어야 도구가 돈다
# shellcheck source=../lib/godot-import.sh
. "$REPO_DIR/scripts/lib/godot-import.sh"
godot_ensure_import "$GODOT_BIN" "$PROJECT_DIR" 180 || echo "임포트가 끝나지 않았습니다. 계속합니다." >&2

out_file="$(mktemp)"
timeout "$BAKE_TIMEOUT" "$GODOT_BIN" --path "$PROJECT_DIR" --resolution 480x360 \
  --script res://tools/npc_bake/npc_bake.gd -- "$@" > "$out_file" 2>&1
status=$?
grep -E "^(npc/|monster/|경로 표|데이터|3D|[a-z0-9_/]+: )" "$out_file" | grep -v "^SCRIPT"
if [ "$status" -ne 0 ]; then
  echo "굽기 실패(종료 코드 $status). 전체 출력: $out_file" >&2
  exit 1
fi
rm -f "$out_file"

# 새 그림과 경로 표를 임포트한다(.png.import, .gd.uid 가 생긴다)
timeout 180 "$GODOT_BIN" --headless --path "$PROJECT_DIR" --import > /dev/null 2>&1
echo "완료. git status 로 assets/npc_sheets 와 npc_sheet_paths.gd 를 확인하세요."
