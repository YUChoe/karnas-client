#!/usr/bin/env bash
#
# 해시를 붙인 웹 산출물을 /play/ 폴더에 올리는 순서를 강제한다(spec.client.client-distribution R6, R8, tasks 2.4).
# 호스트에서 돌린다(웹 서버가 서빙하는 폴더에 쓴다). 운영 폴더에 쓰는 것은 owner 승인 뒤에만 한다.
#
#   bash scripts/web-publish.sh build/web /var/www/mud/play               # 해시 파일 → version.json → index.html
#   bash scripts/web-publish.sh --assets-only build/web /var/www/mud/play # 해시 파일만(점검 전 미리 올리기)
#   bash scripts/web-publish.sh --rollback 0.1.0 /var/www/mud/play        # 보관한 이전 index.html·version.json 으로
#   bash scripts/web-publish.sh --list /var/www/mud/play                  # 보관 목록과 지금 버전
#
# 순서: 해시 파일(.js .wasm .pck .worklet.js)과 아이콘·licenses → version.json → index.html. 마지막 두 파일이
# 전환점이고 그 전까지 옛 index.html 은 옛 해시 파일을 가리킨다. 옛 해시 파일은 지우지 않는다(열린 탭과 롤백).
# 올릴 때마다 index.html·version.json 사본을 <대상>/.releases/<client_version>/ 에 둔다. 롤백은 그 사본을 같은
# 순서로 되돌린다. 오래된 해시 파일·사본 정리는 최근 3개 릴리스를 남기고 손으로 한다(DEPLOYMENT.md 11장).

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PYTHON_BIN="${PYTHON_BIN:-$(command -v python3 || command -v python)}"
mode="publish"
args=()
while [ $# -gt 0 ]; do
  case "$1" in
    --assets-only) mode="assets" ;;
    --rollback) mode="rollback"; version="${2:-}"; shift ;;
    --list) mode="list" ;;
    -h|--help) sed -n '2,16p' "$0"; exit 0 ;;
    -*) echo "모르는 옵션: $1" >&2; exit 2 ;;
    *) args+=("$1") ;;
  esac
  shift
done

field() { tr -d '\r\n' < "$1" | sed -n "s/.*\"$2\": *\"\([^\"]*\)\".*/\1/p"; }
exe_of() { grep -o '"executable":"[^"]*"' "$1/index.html" | head -1 | cut -d'"' -f4; }

# index.html 이 가리키는 해시 파일이 <폴더>에 모두 있는지
check_refs() {
  local dir="$1" exe ext
  exe="$(exe_of "$dir")"
  [[ "$exe" =~ ^index\.[0-9a-f]{12}$ ]] || { echo "해시 이름이 아닙니다: '$exe' ($dir/index.html)" >&2; return 1; }
  for ext in js wasm pck audio.worklet.js audio.position.worklet.js; do
    [ -f "$2/$exe.$ext" ] || { echo "없습니다: $2/$exe.$ext" >&2; return 1; }
  done
}

# version.json → index.html 순서로 바꾸고 사본을 남긴다
switch_to() {
  local from="$1" dest="$2" ver
  ver="$(field "$from/version.json" client_version)"
  cp "$from/version.json" "$dest/version.json.tmp" && mv -f "$dest/version.json.tmp" "$dest/version.json" || return 1
  cp "$from/index.html" "$dest/index.html.tmp" && mv -f "$dest/index.html.tmp" "$dest/index.html" || return 1
  echo "전환: $ver ($(exe_of "$dest"))"
}

case "$mode" in
  list)
    dest="${args[0]:?대상 폴더를 주세요}"
    echo "지금: $(field "$dest/version.json" client_version 2>/dev/null) ($(exe_of "$dest" 2>/dev/null))"
    ls -1 "$dest/.releases" 2>/dev/null | sed 's/^/보관: /'
    exit 0 ;;
  rollback)
    dest="${args[0]:?대상 폴더를 주세요}"
    [ -n "${version:-}" ] || { echo "--rollback 에 버전을 주세요" >&2; exit 2; }
    saved="$dest/.releases/$version"
    [ -f "$saved/index.html" ] && [ -f "$saved/version.json" ] || { echo "보관본이 없습니다: $saved" >&2; exit 1; }
    check_refs "$saved" "$dest" || { echo "롤백 대상의 해시 파일이 지워졌습니다" >&2; exit 1; }
    switch_to "$saved" "$dest" || exit 1
    exit 0 ;;
esac

src="${args[0]:-}" dest="${args[1]:-}"
[ -n "$src" ] && [ -n "$dest" ] || { echo "사용법: web-publish.sh [--assets-only] <build/web> <대상 폴더>" >&2; exit 2; }
[ -d "$dest" ] || { echo "대상 폴더가 없습니다: $dest" >&2; exit 2; }
"$PYTHON_BIN" "$SCRIPT_DIR/web-hash.py" --verify "$src" || { echo "해시 검증 실패. web-hash.py 를 거친 폴더인가요" >&2; exit 1; }

# 1. index.html·version.json 을 뺀 모든 파일
(cd "$src" && find . -type f ! -name index.html ! -name version.json ! -name SHA256SUMS) | while read -r rel; do
  mkdir -p "$dest/$(dirname "$rel")"
  cp "$src/$rel" "$dest/$rel.tmp" && mv -f "$dest/$rel.tmp" "$dest/$rel" || exit 1
done || { echo "해시 파일 복사 실패" >&2; exit 1; }
check_refs "$src" "$dest" || exit 1
echo "해시 파일 올림: $(exe_of "$src")"
[ "$mode" = "assets" ] && { echo "index.html·version.json 은 그대로입니다(점검 중에 web-publish.sh 를 다시 돌리세요)"; exit 0; }

# 2. 지금 판과 새 판의 사본을 남기고 전환
for dir in "$dest" "$src"; do
  [ -f "$dir/version.json" ] && [ -f "$dir/index.html" ] || continue
  ver="$(field "$dir/version.json" client_version)"
  [ -n "$ver" ] || continue
  mkdir -p "$dest/.releases/$ver"
  cp "$dir/version.json" "$dir/index.html" "$dest/.releases/$ver/"
done
cp "$src/SHA256SUMS" "$dest/SHA256SUMS" 2>/dev/null || true
switch_to "$src" "$dest" || exit 1
