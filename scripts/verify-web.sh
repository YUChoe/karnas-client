#!/usr/bin/env bash
#
# 웹 /play/ 배포 확인(spec.client.client-distribution R9, tasks 2.6). 읽기 전용 요청만 보낸다.
#
#   bash scripts/verify-web.sh https://mud.noizze.net/play/ --expect-version 0.2.0
#   bash scripts/verify-web.sh http://127.0.0.1:8765/ --expect-hash abf725cbf4ae
#
# 보는 것
#   - index.html 200, Cache-Control 에 no-cache(없으면 경고, --strict 면 실패)
#   - index.html 의 GODOT_CONFIG.executable 이 해시 이름(index.<12자>)이고, 로더 js·wasm·pck·worklet 두 개가
#     200, wasm 의 Content-Type 이 application/wasm, wasm·pck 의 Content-Length 가 fileSizes 와 같다
#   - version.json 200, Cache-Control no-cache(경고/실패는 위와 같다), web_hash 가 executable 의 해시와 같고
#     --expect-version / --expect-hash 를 주면 그 값과 같다
#
# 종료 코드: 0 통과, 1 실패, 2 사용법

set -uo pipefail

url="" expect_version="" expect_hash="" strict=false
while [ $# -gt 0 ]; do
  case "$1" in
    --expect-version) expect_version="${2:-}"; shift ;;
    --expect-hash) expect_hash="${2:-}"; shift ;;
    --strict) strict=true ;;
    -h|--help) sed -n '2,17p' "$0"; exit 0 ;;
    -*) echo "모르는 옵션: $1" >&2; exit 2 ;;
    *) url="$1" ;;
  esac
  shift
done
[ -n "$url" ] || { echo "확인할 /play/ 주소를 주세요" >&2; exit 2; }
command -v curl > /dev/null || { echo "curl 이 없습니다" >&2; exit 2; }
url="${url%/}/"

failures=0
ok() { echo "OK   $*"; }
fail() { echo "FAIL $*"; failures=$((failures + 1)); }
warn_or_fail() { if [ "$strict" = true ]; then fail "$*"; else echo "WARN $*"; fi; }

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# GET 하고 상태 코드를 돌려준다. 머리는 $tmp/<이름>.h, 본문은 $tmp/<이름>.b
fetch() {
  curl -sS -o "$tmp/$2.b" -D "$tmp/$2.h" -w '%{http_code}' "$url$1" 2> "$tmp/$2.err" || echo "000"
}
# HEAD. 상태 코드
head_only() {
  curl -sS -I -o /dev/null -D "$tmp/$2.h" -w '%{http_code}' "$url$1" 2> "$tmp/$2.err" || echo "000"
}
header() { tr -d '\r' < "$tmp/$1.h" | grep -i "^$2:" | tail -1 | cut -d: -f2- | sed 's/^ *//'; }

# index.html
status="$(fetch "index.html" index)"
[ "$status" = "200" ] || { fail "index.html $status $(cat "$tmp/index.err" 2>/dev/null)"; echo "판정: 실패"; exit 1; }
ok "index.html 200"
cache="$(header index Cache-Control)"
case "$cache" in *no-cache*|*no-store*) ok "index.html Cache-Control: $cache" ;;
  *) warn_or_fail "index.html 에 Cache-Control no-cache 가 없다('$cache'). nginx 요청(DEPLOYMENT.md 11장)" ;; esac

config="$(grep -o 'const GODOT_CONFIG = {.*};' "$tmp/index.b" | head -1)"
exe="$(printf '%s' "$config" | sed -n 's/.*"executable":"\([^"]*\)".*/\1/p')"
script="$(grep -o '<script src="[^"]*"></script>' "$tmp/index.b" | head -1 | sed 's/<script src="\([^"]*\)".*/\1/')"
size_of() { printf '%s' "$config" | sed -n "s/.*\"$1\":\([0-9]*\).*/\1/p"; }

if [[ "$exe" =~ ^index\.([0-9a-f]{12})$ ]]; then
  web_hash="${BASH_REMATCH[1]}"
  ok "executable $exe"
else
  fail "executable '$exe' 이 해시 이름(index.<12자>)이 아니다. scripts/web-hash.py 를 거치지 않은 빌드다"
  web_hash=""
fi
[ "$script" = "$exe.js" ] && ok "로더 <script src=\"$script\">" || fail "로더 script src '$script' 가 $exe.js 가 아니다"
[ -z "$expect_hash" ] || [ "$expect_hash" = "$web_hash" ] || fail "해시 $web_hash 가 기대값 $expect_hash 와 다르다"

for ext in js wasm pck audio.worklet.js audio.position.worklet.js; do
  name="$exe.$ext"
  code="$(head_only "$name" f)"
  [ "$code" = "200" ] || { fail "$name $code"; continue; }
  detail=""
  if [ "$ext" = "wasm" ]; then
    type="$(header f Content-Type)"
    case "$type" in application/wasm*) detail=" $type" ;; *) fail "$name Content-Type '$type' (application/wasm 이어야 한다)"; continue ;; esac
  fi
  want="$(size_of "$name")"
  have="$(header f Content-Length)"
  if [ -n "$want" ] && [ "$have" != "$want" ]; then
    fail "$name 크기 $have != fileSizes $want"; continue
  fi
  ok "$name 200$detail${want:+ $have B}"
done

# version.json
status="$(fetch "version.json" version)"
if [ "$status" != "200" ]; then
  fail "version.json $status"
else
  vcache="$(header version Cache-Control)"
  case "$vcache" in *no-cache*|*no-store*) ok "version.json Cache-Control: $vcache" ;;
    *) warn_or_fail "version.json 에 Cache-Control no-cache 가 없다('$vcache')" ;; esac
  field() { tr -d '\r\n' < "$tmp/version.b" | sed -n "s/.*\"$1\": *\"\([^\"]*\)\".*/\1/p"; }
  version="$(field client_version)"
  vhash="$(field web_hash)"
  [ "$vhash" = "$web_hash" ] && ok "version.json web_hash $vhash, client_version $version" \
    || fail "version.json web_hash '$vhash' 가 index.html 의 $web_hash 와 다르다(올리는 순서를 보세요)"
  [ -z "$expect_version" ] || [ "$expect_version" = "$version" ] \
    || fail "client_version $version 이 기대값 $expect_version 과 다르다"
fi

if [ "$failures" -eq 0 ]; then echo "판정: 통과"; exit 0; fi
echo "판정: 실패 $failures건"
exit 1
