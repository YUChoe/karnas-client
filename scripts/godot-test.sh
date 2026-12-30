#!/usr/bin/env bash
#
# Godot 클라이언트 단위 테스트
#
# `godot/tests/cases/test_*.gd` 를 러너로 돌린다. 서버 없이 검증 가능한 것만
# 다룬다. 통신이 필요한 것은 서버와 게이트웨이를 띄워 확인한다.
#
# `--script` 경로의 종료 코드는 신뢰할 수 있다. 게임 실행이나 `--editor --quit`
# 의 종료 코드는 그렇지 않아 이 경로를 쓴다. 그래도 외부 타임아웃을 건다.
# GDScript 런타임 오류는 해당 함수만 중단시키므로 `quit()` 에 닿지 못하면
# 프로세스가 그대로 멈춘다.
#
# 사용법:
#   bash scripts/godot-test.sh
#   GODOT_BIN=/path/to/godot bash scripts/godot-test.sh

set -uo pipefail

GODOT_BIN="${GODOT_BIN:-/c/Users/USER/Documents/Godot_v4.7.1-stable_win64/Godot_v4.7.1-stable_win64_console.exe}"
PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../godot" && pwd)"
# 다른 시험이나 빌드와 함께 돌면 120초를 넘길 때가 있어 넉넉히 둔다. 멈춘 프로세스는 이 제한이 거둔다
TEST_TIMEOUT="${TEST_TIMEOUT:-400}"

if [ ! -x "$GODOT_BIN" ]; then
  echo "Godot 실행 파일을 찾을 수 없습니다: $GODOT_BIN" >&2
  echo "GODOT_BIN 환경 변수로 경로를 지정하세요." >&2
  exit 2
fi

# 전역 클래스 캐시가 없으면 먼저 만든다. `class_name` 등록이 그 캐시에 들어가며,
# 없으면 러너가 테스트 클래스를 미선언 식별자로 본다. 새로 클론했거나 `.godot`
# 를 지운 뒤 첫 실행이 그렇다.
# 첫 `--import` 가 깨지면 캐시를 지우고 한 번 더 돌린다(lib/godot-import.sh).
# shellcheck source=lib/godot-import.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib/godot-import.sh"
godot_ensure_import "$GODOT_BIN" "$PROJECT_DIR" "$TEST_TIMEOUT" \
  || echo "임포트 캐시를 만들지 못했습니다. godot-check.sh 로 원인을 보세요." >&2

# 출력은 $(...) 나 파이프가 아니라 임시 파일로 받는다. bash 에서 Godot 출력을
# 그렇게 받으면 Godot 이 8~12초 느려진다.
out_file="$(mktemp)"
trap 'rm -f "$out_file"' EXIT

timeout "$TEST_TIMEOUT" "$GODOT_BIN" --headless --path "$PROJECT_DIR" \
  --script res://tests/runner.gd > "$out_file" 2>&1
status=$?

# 종료 시 엔진이 뱉는 정리 관련 잡음은 걸러낸다. 테스트 결과가 아니다.
grep -vE "BUG: Unreferenced|PagedAllocator|ObjectDB instances leaked|Resources still in use|^ *at: " "$out_file"

if [ "$status" -eq 124 ]; then
  echo "TIMEOUT 테스트가 ${TEST_TIMEOUT}초 안에 끝나지 않았습니다" >&2
  # 케이스 파일에 파스 오류가 있으면 load 단계에서 멈춘다. 러너 안에서는
  # 막을 수 없으므로 어디를 봐야 하는지 알린다.
  echo "케이스 파일의 파스 오류일 수 있습니다. godot-check.sh 를 먼저 돌리십시오." >&2
  exit 1
fi

exit "$status"
