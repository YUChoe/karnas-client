#!/usr/bin/env bash
#
# 새 작업 공간(git worktree) 준비. Orca 가 작업 공간을 만들 때 orca.yaml 의
# scripts.setup 으로 돌린다. 손으로 돌려도 된다.
#
# Godot `--headless --import` 를 한 번 돌려 .godot 임포트 캐시(전역 클래스 캐시,
# 글꼴 .fontdata 등)를 만든다. 첫 `--import` 는 간헐적으로 세그폴트로 끝나며 일부
# 결과를 남기지 않는다. scripts/lib/godot-import.sh 가 있으면 그 회복 로직을 쓰고,
# 없으면 비정상 종료 때 임포트 캐시를 지우고 한 번 더 돌린다.
#
# 실패해도 작업 공간 생성을 막지 않도록 늘 0 으로 끝난다. 출력은
# setup-worktree.log 에도 남는다(git 이 무시한다).
#
# 사용법:
#   bash scripts/dev/setup-worktree.sh
#   GODOT_BIN=/path/to/godot bash scripts/dev/setup-worktree.sh

set -uo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)" || exit 0
PROJECT_DIR="$REPO_DIR/godot"
LOG="$REPO_DIR/setup-worktree.log"
exec > >(tee -a "$LOG") 2>&1

GODOT_BIN="${GODOT_BIN:-/c/Users/USER/Documents/Godot_v4.7.1-stable_win64/Godot_v4.7.1-stable_win64_console.exe}"
IMPORT_TIMEOUT="${IMPORT_TIMEOUT:-180}"
CLASS_CACHE="$PROJECT_DIR/.godot/global_script_class_cache.cfg"
start=$SECONDS

run_import() {
  timeout "$IMPORT_TIMEOUT" "$GODOT_BIN" --headless --path "$PROJECT_DIR" \
    --import > /dev/null 2>&1 && [ -f "$CLASS_CACHE" ]
}

ensure_import() {
  if [ -f "$REPO_DIR/scripts/lib/godot-import.sh" ]; then
    # shellcheck source=/dev/null
    . "$REPO_DIR/scripts/lib/godot-import.sh"
    godot_ensure_import "$GODOT_BIN" "$PROJECT_DIR" "$IMPORT_TIMEOUT"
    return
  fi
  run_import && return 0
  echo "임포트가 비정상 종료해 임포트 캐시를 지우고 다시 돌립니다"
  rm -rf "$PROJECT_DIR/.godot/imported" "$CLASS_CACHE"
  run_import
}

echo "setup-worktree 시작: $(date '+%F %T') $REPO_DIR"
if [ ! -x "$GODOT_BIN" ]; then
  echo "FAIL    Godot 실행 파일을 찾을 수 없습니다: $GODOT_BIN (GODOT_BIN 으로 지정)"
elif ensure_import; then
  echo "OK      Godot 임포트 ($((SECONDS - start))초)"
else
  echo "FAIL    Godot 임포트 ($((SECONDS - start))초). scripts/godot-check.sh 로 원인을 보세요"
fi
echo "setup-worktree 끝: $((SECONDS - start))초"
exit 0
