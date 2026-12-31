#!/usr/bin/env bash
#
# 빠른 시험: 아셋 출처 목록 + 비공개 자료 검사 + godot-check + godot 단위 테스트 + 계약 대조를 한 번에 돌리고 요약만 찍는다.
#
# 각 단계의 전체 출력은 로그 디렉터리에 남기고, 화면에는 단계별 결과·시간과
# 실패한 단계의 실패 줄만 보인다. 하나라도 실패하면 종료 코드 1, 준비가 안 됐으면 2.
#
# 계약 대조는 Python 이라 godot-check 와 동시에 돌린다. godot-check 와 단위 테스트는
# 같은 임포트 캐시(.godot)를 쓰므로 차례로 돌린다.
#
# 사용법:
#   bash scripts/check.sh <서버 저장소 경로>     # 또는 SERVER_REPO 환경 변수
#   bash scripts/check.sh --no-contract          # 계약 대조 없이(GitHub Actions)
#   CHECK_LOG_DIR=/path bash scripts/check.sh ... # 로그 위치(기본: 임시 디렉터리)
#
# GODOT_BIN, CHECK_JOBS 등은 godot-check.sh·godot-test.sh 로 그대로 넘어간다.

set -uo pipefail

SCRIPTS="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
contract=1
server_repo="${SERVER_REPO:-}"

for arg in "$@"; do
  case "$arg" in
    --no-contract) contract=0 ;;
    -h|--help) sed -n '2,17p' "${BASH_SOURCE[0]}"; exit 0 ;;
    -*) echo "알 수 없는 인자: $arg" >&2; exit 2 ;;
    *) server_repo="$arg" ;;
  esac
done

if [ "$contract" -eq 1 ] && [ ! -d "$server_repo/docs/protocol" ]; then
  echo "서버 저장소 경로가 필요합니다(인자나 SERVER_REPO). 계약 대조를 빼려면 --no-contract" >&2
  exit 2
fi

PYTHON="${PYTHON:-$(command -v python3 || command -v python)}"
log_dir="${CHECK_LOG_DIR:-$(mktemp -d)}"
mkdir -p "$log_dir"

# 단계를 돌리고 "<상태> <초>" 를 <로그>.result 에 남긴다
run_step() {
  local name="$1" start status
  shift
  start=$(date +%s)
  "$@" > "$log_dir/$name.log" 2>&1
  status=$?
  echo "$status $(( $(date +%s) - start ))" > "$log_dir/$name.result"
}

total_start=$(date +%s)
steps=(credits photo-private godot-check godot-test)

# 정보 화면 목록(credits.json)이 아셋 출처 파일과 같은지, 출처가 빠진 아셋 폴더가 없는지
run_step credits "$PYTHON" "$SCRIPTS/collect-licenses.py" --check &
# 저장소에 개인 도구의 비공개 자료가 들어가지 않았는지
run_step photo-private "$PYTHON" "$SCRIPTS/check-photo-private.py" &

if [ "$contract" -eq 1 ]; then
  steps+=(contract)
  run_step contract "$PYTHON" "$SCRIPTS/check-contract-coverage.py" "$server_repo" &
fi
run_step godot-check bash "$SCRIPTS/godot-check.sh"
run_step godot-test bash "$SCRIPTS/godot-test.sh"
wait

failed=0
for name in "${steps[@]}"; do
  read -r status secs < "$log_dir/$name.result"
  if [ "$status" -eq 0 ]; then
    printf 'OK    %-12s %4ss\n' "$name" "$secs"
    continue
  fi
  failed=$((failed + 1))
  printf 'FAIL  %-12s %4ss  (종료 코드 %s)\n' "$name" "$secs" "$status"
  # 실패 줄만 보인다. 없으면 로그 끝을 보인다
  lines=$(grep -E "^(FAIL|TIMEOUT)|SCRIPT ERROR|ERROR:" "$log_dir/$name.log" | head -n 40)
  [ -n "$lines" ] || lines=$(tail -n 15 "$log_dir/$name.log")
  echo "$lines" | sed 's/^/      /'
done

summary=$(grep -hE "^(스크립트 [0-9]+개|테스트 [0-9]+개)" "$log_dir"/godot-*.log | awk 'NR > 1 { printf ", " } { printf "%s", $0 }')
echo "합계 $(( $(date +%s) - total_start ))s  ${summary}  로그: $log_dir"
[ "$failed" -eq 0 ] || exit 1
