#!/usr/bin/env bash
#
# Godot 클라이언트 정적 검사
#
# GDScript 런타임 오류는 프로세스를 죽이지 않고 해당 함수만 버린다. 종료 코드도
# 신뢰할 수 없다. `--editor --quit` 은 정상 프로젝트에서도 1을 돌려주고, 런타임
# 오류가 난 실행은 0을 돌려주거나 아예 멈춘다. 그래서 두 층으로 검사한다.
#
#   1. 프로젝트 전체 임포트. 미참조 스크립트와 씬·리소스 참조를 훑는다.
#      종료 코드를 무시하고 출력에서 오류를 찾는다.
#   2. 스크립트별 `--check-only`. 종료 코드가 신뢰할 수 있는 유일한 경로다.
#
# 순서가 중요하다. `class_name` 등록은 임포트가 만드는
# `.godot/global_script_class_cache.cfg` 에 들어간다. 임포트를 먼저 돌리지
# 않으면 `--check-only` 가 새 전역 클래스를 미선언 식별자로 본다.
#
# 그 캐시가 아직 없으면(새로 클론했거나 `.godot` 를 지웠을 때) `--import` 로
# 먼저 만든다. `--editor --quit` 은 첫 프레임에 종료하므로 파일 시스템 스캔이
# 중간에 끊기고("Scan thread aborted") 캐시가 만들어지지 않는다. 그 상태에서는
# autoload 스크립트가 전역 클래스를 못 찾아 실제와 무관한 파스 오류가 쏟아진다.
# 이 준비 단계의 출력은 판정에 쓰지 않는다. 캐시가 없는 상태의 파스 결과라
# 신뢰할 수 없다.
#
# 두 층 모두 외부 타임아웃을 걸어 멈춘 프로세스를 회수한다.
#
# `addons/` 는 검사하지 않는다. 내려받은 코드이며 우리 규칙(정적 타입 강제, 500행
# 상한)을 따르지 않는다. 그것 때문에 우리 코드의 문제가 묻히면 안 된다.
#
# 사용법:
#   bash scripts/godot-check.sh
#   GODOT_BIN=/path/to/godot bash scripts/godot-check.sh
#   CHECK_JOBS=4 bash scripts/godot-check.sh   # 동시 프로세스 수(기본 8)

set -uo pipefail

GODOT_BIN="${GODOT_BIN:-/c/Users/USER/Documents/Godot_v4.7.1-stable_win64/Godot_v4.7.1-stable_win64_console.exe}"
PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../godot" && pwd)"
CHECK_TIMEOUT="${CHECK_TIMEOUT:-30}"
IMPORT_TIMEOUT="${IMPORT_TIMEOUT:-120}"
CHECK_JOBS="${CHECK_JOBS:-8}"

if [ ! -x "$GODOT_BIN" ]; then
  echo "Godot 실행 파일을 찾을 수 없습니다: $GODOT_BIN" >&2
  echo "GODOT_BIN 환경 변수로 경로를 지정하세요." >&2
  exit 2
fi

echo "Godot: $("$GODOT_BIN" --version)"
echo "프로젝트: $PROJECT_DIR"
echo

failed=0

# 0층. 전역 클래스 캐시나 임포트 결과가 없으면 먼저 만든다. 판정에는 쓰지 않는다.
# 첫 `--import` 가 깨지면 캐시를 지우고 한 번 더 돌린다(lib/godot-import.sh).
# shellcheck source=lib/godot-import.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib/godot-import.sh"
if godot_import_incomplete "$PROJECT_DIR"; then
  echo "== 임포트 캐시 생성 =="
  if godot_ensure_import "$GODOT_BIN" "$PROJECT_DIR" "$IMPORT_TIMEOUT"; then
    echo "OK      캐시를 만들었습니다"
  else
    echo "FAIL    두 번 임포트해도 전역 클래스 캐시나 임포트 결과가 빠졌습니다"
    failed=$((failed + 1))
  fi
  echo
fi

tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

# 1층. 프로젝트 전체 임포트. 종료 코드를 쓰지 않고 출력으로 판정한다.
# class_name 전역 캐시를 여기서 갱신하므로 스크립트 검사보다 먼저 돌린다.
# Godot 출력은 $(...) 나 파이프가 아니라 파일로 받는다(받는 쪽이 느려진다).
echo "== 프로젝트 임포트 =="
timeout "$IMPORT_TIMEOUT" "$GODOT_BIN" --headless --path "$PROJECT_DIR" \
  --editor --quit > "$tmp_dir/import.out" 2>&1
import_status=$?

if [ "$import_status" -eq 124 ]; then
  echo "TIMEOUT 임포트가 ${IMPORT_TIMEOUT}초 안에 끝나지 않았습니다"
  failed=$((failed + 1))
else
  # godot-mcp 애드온은 편집기가 이미 떠 있으면 6550 을 잡지 못한다. 임포트와
  # 무관하고 우리 코드의 문제도 아니므로 판정에서 뺀다.
  raw_errors=$(grep -E "SCRIPT ERROR|ERROR:" "$tmp_dir/import.out")
  errors=$(echo "$raw_errors" | grep -v "godot-mcp.*Failed to start server")
  if [ -n "$errors" ]; then
    echo "FAIL"
    echo "$errors" | sed 's/^/        /'
    failed=$((failed + 1))
  else
    echo "OK      오류 없음"
  fi
fi

echo

# 2층. 스크립트별 파스와 타입 검사. 스크립트마다 `--check-only` 를 따로 돌린다.
# 프로세스를 CHECK_JOBS 개까지 동시에 돌리고, 출력은 스크립트별 파일에 모아
# 정렬 순서대로 보여 준다. 실패한 스크립트는 `<번호>.fail` 표식을 남긴다.
check_one() {
  local idx="$1" rel="$2" out="$tmp_dir/$1" status
  timeout "$CHECK_TIMEOUT" "$GODOT_BIN" --headless --path "$PROJECT_DIR" \
    --check-only --script "res://$rel" > "$out.log" 2>&1
  status=$?

  if [ "$status" -eq 124 ]; then
    echo "TIMEOUT $rel" > "$out.txt"
    : > "$out.fail"
  elif [ "$status" -ne 0 ]; then
    {
      echo "FAIL    $rel"
      grep -E "SCRIPT ERROR|ERROR:" "$out.log" | sed 's/^/        /'
    } > "$out.txt"
    : > "$out.fail"
  else
    echo "OK      $rel" > "$out.txt"
  fi
}

echo "== 스크립트 검사 =="
script_count=0
while IFS= read -r path; do
  rel="${path#"$PROJECT_DIR"/}"
  script_count=$((script_count + 1))
  check_one "$(printf '%05d' "$script_count")" "$rel" &
  if [ "$(jobs -rp | wc -l)" -ge "$CHECK_JOBS" ]; then
    wait -n
  fi
done < <(find "$PROJECT_DIR" -name '*.gd' -not -path '*/.godot/*' -not -path '*/addons/*' | sort)
wait

for out in "$tmp_dir"/[0-9]*.txt; do
  [ -e "$out" ] || continue
  cat "$out"
  [ -e "${out%.txt}.fail" ] && failed=$((failed + 1))
done

echo "스크립트 $script_count개"
echo
if [ "$failed" -eq 0 ]; then
  echo "전체 통과"
  exit 0
fi
echo "실패 ${failed}건"
exit 1
