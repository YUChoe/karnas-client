#!/usr/bin/env bash
#
# Windows 배포 폴더를 itch.io 채널에 올린다(butler push).
#
# 폴더는 godot-build.sh 가 만든 것이어야 한다. 버전과 채널은 폴더의 version.json
# 에서 읽고 --userversion 으로 붙인다. 채널은 windows-dev 또는 windows-stable 이다.
#
# --push 가 없으면 아무것도 올리지 않는다. 확인과 실행할 명령, 가능하면
# butler push-preview 결과만 보인다.
#
# windows-stable 은 확인 질문(또는 --yes)을 거친다. itch 의 현재 최신(wharf/latest,
# 응답하는 경우)보다 같거나 낮은 버전이면 경고한다. 롤백은 낮은 버전을 일부러
# 올리는 것이므로 막지는 않는다. 점검 중(서버를 내린 뒤)에만 올린다(DEPLOYMENT.md).
#
# 사용법:
#   bash scripts/itch-push.sh build/windows-dev                 # 확인만
#   ITCH_TARGET=<계정>/<게임> bash scripts/itch-push.sh build/windows-dev --push
#   bash scripts/itch-push.sh build/windows --push --target <계정>/<게임> [--yes]
#
#   --target <계정>/<게임>  없으면 ITCH_TARGET 환경 변수
#   --hidden                새 채널의 첫 푸시에만. 채널을 숨김 상태로 만든다
#   --no-archive            올린 뒤 보관 폴더에 복사하지 않는다
#
# 자격 증명은 butler login(%USERPROFILE%\.config\itch\butler_creds) 또는
# BUTLER_API_KEY 환경 변수다. 이 스크립트는 그 값을 읽거나 출력하지 않는다.
# 올린 묶음은 CLIENT_RELEASE_ARCHIVE(기본 ~/karnas-client-releases)/<채널>/<버전>/ 에
# 보관한다. 채널마다 최근 3개를 남기고 나머지는 정리 대상으로 출력한다.

set -uo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/semver.sh
. "$REPO_DIR/scripts/lib/semver.sh"
# shellcheck source=lib/build-version.sh
. "$REPO_DIR/scripts/lib/build-version.sh"

ARCHIVE_ROOT="${CLIENT_RELEASE_ARCHIVE:-$HOME/karnas-client-releases}"
ARCHIVE_KEEP=3
BUTLER_BIN="${BUTLER_BIN:-butler}"

dir=""
target="${ITCH_TARGET:-}"
push=false
assume_yes=false
hidden=false
archive=true

while [ $# -gt 0 ]; do
  case "$1" in
    --push) push=true ;;
    --yes) assume_yes=true ;;
    --hidden) hidden=true ;;
    --no-archive) archive=false ;;
    --target)
      [ $# -ge 2 ] || { echo "--target 에 값이 없습니다" >&2; exit 2; }
      target="$2"; shift ;;
    --target=*) target="${1#*=}" ;;
    -h|--help) sed -n '2,29p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    -*) echo "알 수 없는 인자: $1" >&2; exit 2 ;;
    *) dir="$1" ;;
  esac
  shift
done

[ -n "$dir" ] || { echo "올릴 폴더를 주세요. 예: build/windows-dev" >&2; exit 2; }
[ -d "$dir" ] || { echo "폴더가 없습니다: $dir" >&2; exit 2; }
dir="$(cd "$dir" && pwd)"

json="$dir/version.json"
[ -f "$json" ] || { echo "version.json 이 없습니다. godot-build.sh 로 만든 폴더인가요: $dir" >&2; exit 2; }

version="$(read_version_field "$json" client_version)"
channel="$(read_version_field "$json" channel)"
dirty="$(read_version_field "$json" dirty)"

case "$channel" in
  windows-dev|windows-stable) ;;
  *) echo "itch.io 에 올리는 채널이 아닙니다: '$channel' ($json)" >&2; exit 2 ;;
esac
semver_valid "$version" || { echo "버전 형식이 N[-선행] 도 X.Y.Z[-선행] 도 아닙니다: '$version'" >&2; exit 2; }

if [ "$channel" = "windows-stable" ] && [ "$dirty" = "true" ]; then
  echo "더러운 트리의 빌드는 windows-stable 에 올리지 않습니다: $version" >&2
  exit 1
fi

# 폴더가 빌드 뒤에 바뀌지 않았는지 본다
if ! (cd "$dir" && sha256sum --quiet -c SHA256SUMS.txt); then
  echo "SHA256SUMS.txt 와 폴더 내용이 다릅니다. 다시 빌드하세요." >&2
  exit 1
fi

shown_target="${target:-<계정>/<게임>}"
push_cmd=("$BUTLER_BIN" push "$dir" "$shown_target:$channel" --userversion "$version")
[ "$hidden" = true ] && push_cmd+=(--hidden)

echo "폴더: $dir"
echo "채널: $channel"
echo "버전: $version"
echo "명령: ${push_cmd[*]}"

have_butler=false
command -v "$BUTLER_BIN" > /dev/null 2>&1 && have_butler=true

# itch 의 현재 최신. 실패하면 빈 문자열(조용히 넘어간다)
latest=""
if [ -n "$target" ] && command -v curl > /dev/null 2>&1; then
  response="$(curl -fsS --max-time 10 \
    "https://api.itch.io/wharf/latest?target=$target&channel_name=$channel" 2>/dev/null)"
  latest="$(echo "$response" | sed -n 's/.*"latest" *: *"\([^"]*\)".*/\1/p')"
  echo "itch 최신($channel): ${latest:-알 수 없음}"
fi

# itch 에 아직 옛 형식(0.1.0)이 있어도 semver_cmp 가 정수 판과 비교한다(0.1.0 < 1 < 2)
if [ -n "$latest" ]; then
  if cmp="$(semver_cmp "$version" "$latest")" && [ "$cmp" -le 0 ]; then
    echo "경고: 올릴 버전 $version 이 itch 의 최신 $latest 보다 같거나 낮습니다(롤백이 아니면 버전을 확인하세요)"
  fi
fi

if [ "$push" = false ]; then
  if [ "$have_butler" = true ] && [ -n "$target" ]; then
    echo
    echo "== butler push-preview"
    "$BUTLER_BIN" push-preview "$dir" "$target:$channel" || echo "push-preview 실패(로그인 상태를 확인하세요)"
  fi
  echo
  echo "올리지 않았습니다(--push 없음)"
  exit 0
fi

[ "$have_butler" = true ] || { echo "butler 가 없습니다. https://itch.io/docs/butler/ 에서 설치하고 butler login 하세요." >&2; exit 2; }
[ -n "$target" ] || { echo "--target 이나 ITCH_TARGET 으로 <계정>/<게임> 을 주세요" >&2; exit 2; }
push_cmd[3]="$target:$channel"

echo
echo "== butler push-preview"
"$BUTLER_BIN" push-preview "$dir" "$target:$channel" || { echo "push-preview 실패" >&2; exit 1; }

if [ "$channel" = "windows-stable" ] && [ "$assume_yes" = false ]; then
  if [ ! -t 0 ]; then
    echo "windows-stable 은 확인이 필요합니다. 대화형으로 실행하거나 --yes 를 주세요." >&2
    exit 1
  fi
  echo
  echo "windows-stable 에 $version 을 올립니다. 점검 중(서버를 내린 뒤)이어야 합니다."
  read -r -p "계속하려면 yes 를 입력하세요: " answer
  [ "$answer" = "yes" ] || { echo "취소했습니다"; exit 1; }
fi

echo
echo "== butler push"
"${push_cmd[@]}" || { echo "FAIL butler push" >&2; exit 1; }
echo "올렸습니다. 처리 상태: $BUTLER_BIN status $target:$channel"

[ "$archive" = true ] || exit 0

# 보관: 묶음 zip, version.json, 체크섬
dest="$ARCHIVE_ROOT/$channel/$version"
mkdir -p "$dest"
zip="$(dirname "$dir")/karnas-client-$channel-$version.zip"
for file in "$zip" "$zip.sha256" "$json" "$dir/SHA256SUMS.txt"; do
  [ -f "$file" ] && cp "$file" "$dest/"
done
echo "보관: $dest"

# 정리 대상: 채널마다 최근 3개(수정 시각 기준)를 남긴다. 지우는 것은 사람이 한다
old="$(ls -1dt "$ARCHIVE_ROOT/$channel"/*/ 2>/dev/null | tail -n +$((ARCHIVE_KEEP + 1)))"
if [ -n "$old" ]; then
  echo "정리 대상(최근 $ARCHIVE_KEEP 개 밖):"
  echo "$old" | sed 's/^/  rm -rf /'
fi
