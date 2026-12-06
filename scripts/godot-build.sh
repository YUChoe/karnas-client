#!/usr/bin/env bash
#
# Godot 클라이언트 내보내기
#
# 플랫폼과 채널을 고르면 산출물이 build/<폴더>/ 에 나온다. 절차와 채널 운영
# 규칙은 DEPLOYMENT.md 에 있다.
#
#   플랫폼   채널     프리셋                 폴더                 접속 대상
#   windows  stable   Windows Desktop        build/windows/       wss://mud.noizze.net/ws
#   windows  dev      Windows Desktop Dev    build/windows-dev/   wss://mud.noizze.net/ws
#   web      (web)    Web                    build/web/           wss://mud.noizze.net/ws
#   windows  admin    Windows Desktop Admin  build/windows-admin/ wss://mud.noizze.net/ws
#
# 배포 프리셋(stable, dev, web)은 어드민 패널(`scenes/admin/`, `scripts/admin/`)을
# 내보내지 않는다. 내보낸 뒤 scripts/check-release-pck.py 로 .pck 에 그 파일이 없는지
# 본다. 관리자용 빌드(admin)만 패널을 싣고(기능 태그 `admin`) 어디에도 올리지 않는다.
#
# 개발 프리셋은 `custom_features` 가 `devbuild` 라 클라이언트가 자신을 개발
# 빌드로 안다. 서비스 오픈 전에는 운영 서버에서 e2e 시험을 하므로 상용 대상을
# 보고, `--profile=dev` 를 주면 localhost 를 본다. 상용과 같이 릴리스로 내보내므로
# 창 제목에 (DEBUG) 가 붙지 않고 디버그 기능도 빠진다. 콘솔 래퍼(console.exe)는
# 만들지 않는다. 로그는 user://logs/godot.log 에 남는다.
#
# 내보내기 직전에 godot/build_info.cfg 를 써서 클라이언트가 자기 버전과 채널을
# 알게 하고, 끝나면 지운다. 산출물 폴더에는 version.json 과 licenses/ 를 둔다. Windows 는
# README.txt, SHA256SUMS.txt 를 더하고 폴더를 zip 으로도 묶는다.
#
# 내보내기 전에 전역 클래스 캐시를 만든다. `class_name` 등록이 그 캐시에
# 들어가므로, 캐시가 없으면 autoload 스크립트가 전역 클래스를 못 찾고 실제와
# 무관한 파스 오류가 쏟아진다. `--editor --quit` 은 첫 프레임에 종료해 파일
# 시스템 스캔이 끊기므로 캐시를 만들지 못한다. `--import` 를 쓴다.
#
# 사용법(배포용. 작업 트리가 깨끗해야 한다):
#   bash scripts/godot-build.sh --platform windows --channel dev
#   bash scripts/godot-build.sh --platform windows --channel dev --push
#   bash scripts/godot-build.sh --platform windows --channel stable   # 검사 기본 실행
#   bash scripts/godot-build.sh --platform web                         # 검사 기본 실행. 해시 이름(web-hash.py)
#   bash scripts/godot-build.sh --platform windows --channel admin     # 관리자용. 올리지 않는다
#
#   --check        빌드 전에 godot-check.sh, godot-test.sh, check-contract-coverage.py
#                  (stable 과 web 은 기본으로 실행한다)
#   --allow-dirty  커밋하지 않은 변경이 있어도 빌드한다. 버전에 -dirty 가 붙는다
#   --push         빌드 뒤 scripts/itch-push.sh 로 itch.io 에 올린다(Windows 만)
#   --yes          itch-push.sh 의 stable 확인 질문을 건너뛴다
#
# 기존 인자(로컬 빌드. 깨끗한 트리 검사와 기본 검사를 하지 않는다):
#   bash scripts/godot-build.sh              # 상용 릴리스 내보내기
#   bash scripts/godot-build.sh --dev        # 개발 릴리스 내보내기
#   bash scripts/godot-build.sh --web        # 웹(wasm) 내보내기
#   bash scripts/godot-build.sh --debug      # 상용 프리셋으로 디버그 내보내기
#   bash scripts/godot-build.sh --pack-only  # .pck 만. 템플릿이 필요 없다
#
# 환경 변수: GODOT_BIN(없으면 PATH 의 godot), GODOT_TEMPLATES_DIR, SERVER_REPO(계약 대조),
# ITCH_TARGET(--push 때 <계정>/<게임>)

set -uo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT_DIR="$REPO_DIR/godot"
EXE_NAME="${EXE_NAME:-The Karnas Chronicles.exe}"
IMPORT_TIMEOUT="${IMPORT_TIMEOUT:-180}"
EXPORT_TIMEOUT="${EXPORT_TIMEOUT:-300}"

# shellcheck source=lib/build-env.sh
. "$REPO_DIR/scripts/lib/build-env.sh"
# shellcheck source=lib/build-version.sh
. "$REPO_DIR/scripts/lib/build-version.sh"
# shellcheck source=lib/package.sh
. "$REPO_DIR/scripts/lib/package.sh"

usage() { sed -n '2,54p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; }

platform="windows"
channel_arg=""
mode="release"
legacy=false
run_check=""
allow_dirty=false
push=false
assume_yes=false
seen_platform=false

while [ $# -gt 0 ]; do
  case "$1" in
    --platform)
      [ $# -ge 2 ] || { echo "--platform 에 값이 없습니다" >&2; exit 2; }
      platform="$2"; seen_platform=true; shift ;;
    --platform=*) platform="${1#*=}"; seen_platform=true ;;
    --channel)
      [ $# -ge 2 ] || { echo "--channel 에 값이 없습니다" >&2; exit 2; }
      channel_arg="$2"; shift ;;
    --channel=*) channel_arg="${1#*=}" ;;
    --check) run_check=true ;;
    --allow-dirty) allow_dirty=true ;;
    --push) push=true ;;
    --yes) assume_yes=true ;;
    # 기존 인자. 개발 빌드도 릴리스로 낸다(owner 결정 2026-12-02). 디버그가 필요하면 --debug
    --dev) platform="windows"; channel_arg="dev"; legacy=true ;;
    --web) platform="web"; legacy=true ;;
    --debug) mode="debug"; legacy=true ;;
    --pack-only) mode="pack"; legacy=true ;;
    -h|--help) usage; exit 0 ;;
    *) echo "알 수 없는 인자: $1" >&2; exit 2 ;;
  esac
  shift
done

# 인자가 하나도 없으면 기존 기본값(상용 로컬 빌드)이다
[ "$seen_platform" = false ] && [ -z "$channel_arg" ] && legacy=true

case "$platform" in
  windows)
    case "${channel_arg:-stable}" in
      dev) channel="windows-dev" ;;
      stable) channel="windows-stable" ;;
      admin) channel="windows-admin" ;;
      *) echo "알 수 없는 채널: $channel_arg (dev|stable|admin)" >&2; exit 2 ;;
    esac
    ;;
  web)
    if [ -n "$channel_arg" ]; then
      echo "웹은 채널이 web 하나라 --channel 을 받지 않습니다" >&2; exit 2
    fi
    channel="web"
    ;;
  *) echo "알 수 없는 플랫폼: $platform (web|windows)" >&2; exit 2 ;;
esac

case "$channel" in
  windows-dev)
    PRESET="${PRESET:-Windows Desktop Dev}"
    BUILD_DIR="${BUILD_DIR:-$REPO_DIR/build/windows-dev}" ;;
  windows-stable)
    PRESET="${PRESET:-Windows Desktop}"
    BUILD_DIR="${BUILD_DIR:-$REPO_DIR/build/windows}" ;;
  windows-admin)
    PRESET="${PRESET:-Windows Desktop Admin}"
    BUILD_DIR="${BUILD_DIR:-$REPO_DIR/build/windows-admin}" ;;
  web)
    PRESET="${PRESET:-Web}"
    BUILD_DIR="${BUILD_DIR:-$REPO_DIR/build/web}"
    # 웹은 실행 파일이 아니라 로더 HTML 이 진입점이다
    EXE_NAME="index.html" ;;
esac

if [ "$push" = true ]; then
  if [ "$platform" != "windows" ] || [ "$legacy" = true ] || [ "$mode" = "pack" ]     || [ "$channel" = "windows-admin" ]; then
    echo "--push 는 --platform windows --channel dev|stable 빌드에만 씁니다" >&2
    exit 2
  fi
fi

# 검사 기본값: 배포용 stable 과 web 은 실행, dev·admin 과 로컬 빌드는 --check 때만
if [ -z "$run_check" ]; then
  run_check=false
  [ "$legacy" = false ] && [ "$channel" != "windows-dev" ]     && [ "$channel" != "windows-admin" ] && run_check=true
fi

resolve_godot || exit 2
resolve_python || exit 2
export GODOT_BIN

if [ ! -f "$PROJECT_DIR/export_presets.cfg" ]; then
  echo "내보내기 설정이 없습니다: $PROJECT_DIR/export_presets.cfg" >&2
  exit 2
fi
if ! grep -q "^name=\"$PRESET\"$" "$PROJECT_DIR/export_presets.cfg"; then
  echo "'$PRESET' 프리셋이 export_presets.cfg 에 없습니다." >&2
  exit 2
fi

engine="$("$GODOT_BIN" --version | tr -d '\r')"

# 버전
base="$(base_version)"
if ! [[ "$base" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "project.godot 의 application/config/version 이 X.Y.Z 가 아닙니다: '$base'" >&2
  exit 2
fi

dirty=false
if git_is_dirty; then
  dirty=true
  if [ "$legacy" = false ] && [ "$allow_dirty" = false ]; then
    echo "커밋하지 않은 변경이 있습니다. 배포용 빌드는 깨끗한 트리에서 합니다." >&2
    git -C "$REPO_DIR" status --short >&2
    echo "그래도 빌드하려면 --allow-dirty 를 주세요(버전에 -dirty 가 붙습니다)." >&2
    exit 1
  fi
fi

if [ "$dirty" = true ] && [ "$channel" = "windows-stable" ] && [ "$push" = true ]; then
  echo "더러운 트리의 빌드는 windows-stable 에 올리지 않습니다" >&2
  exit 1
fi

tag_policy="warn"
[ "$legacy" = false ] && [ "$channel" = "windows-stable" ] && tag_policy="strict"
if [ "$channel" != "windows-dev" ] && [ "$channel" != "windows-admin" ]; then
  check_release_tag "$base" "$tag_policy" || exit 1
fi

epoch="$(date -u +%s)"
built_at="$(date -u -d "@$epoch" +%Y-%m-%dT%H:%M:%SZ)"
stamp="$(date -u -d "@$epoch" +%Y%m%d%H%M)"
commit="$(git_commit_full)"
client_version="$(make_client_version "$channel" "$base" "$(git_commit_short)" "$stamp" "$dirty")"

echo "Godot: $engine ($GODOT_BIN)"
echo "프리셋: $PRESET ($mode)"
echo "채널: $channel"
echo "버전: $client_version"
echo "접속 대상: 상용 (wss://mud.noizze.net)"
if [ "$channel" = "web" ]; then
  # 4.2 의 웹 빌드는 SharedArrayBuffer 를 쓴다. 교차 출처 격리 헤더가 없으면
  # 브라우저가 그것을 막아 로더에서 멈춘다
  echo "서빙할 때 COOP/COEP 헤더가 필요하다. nginx.conf 의 /play/ 를 보라"
fi

# 테스트 게이트
if [ "$run_check" = true ]; then
  echo
  echo "== 검사: godot-check.sh"
  bash "$REPO_DIR/scripts/godot-check.sh" || { echo "FAIL 정적 검사" >&2; exit 1; }
  echo "== 검사: godot-test.sh"
  bash "$REPO_DIR/scripts/godot-test.sh" | tail -3
  [ "${PIPESTATUS[0]}" -eq 0 ] || { echo "FAIL 단위 테스트" >&2; exit 1; }
  echo "== 검사: check-contract-coverage.py"
  "$PYTHON_BIN" "$REPO_DIR/scripts/check-contract-coverage.py" | tail -3
  [ "${PIPESTATUS[0]}" -eq 0 ] || { echo "FAIL 계약 대조(SERVER_REPO 를 확인하세요)" >&2; exit 1; }
  echo
fi

# 전역 클래스 캐시 준비
if [ ! -f "$PROJECT_DIR/.godot/global_script_class_cache.cfg" ]; then
  echo "전역 클래스 캐시를 만듭니다"
  timeout "$IMPORT_TIMEOUT" "$GODOT_BIN" --headless --path "$PROJECT_DIR" \
    --import > /dev/null 2>&1
  if [ ! -f "$PROJECT_DIR/.godot/global_script_class_cache.cfg" ]; then
    echo "캐시를 만들지 못했습니다. scripts/godot-check.sh 로 원인을 보세요." >&2
    exit 1
  fi
fi

if [ "$mode" != "pack" ]; then
  check_templates "$engine" "$platform" "$mode" "$PROJECT_DIR/export_presets.cfg" || exit 1
fi

# 지난 빌드의 파일이 남아 함께 올라가지 않게 비운다. build/ 아래일 때만.
# --pack-only 는 폴더의 실행 파일 옆에 game.pck 만 더하던 동작을 유지한다
if [ "$mode" != "pack" ]; then
  case "$BUILD_DIR" in
    "$REPO_DIR"/build/*) rm -rf "$BUILD_DIR" ;;
    *) echo "주의: $BUILD_DIR 는 build/ 밖이라 비우지 않습니다" ;;
  esac
fi
mkdir -p "$BUILD_DIR"

write_build_info "$client_version" "$channel" "$commit"
# 내보내기 출력은 $(...) 로 받지 않고 임시 파일로 받는다. 그렇게 받으면 Godot 이
# 느려진다(약 9초).
out_file="$(mktemp)"
trap 'remove_build_info; rm -f "$out_file"' EXIT

if [ "$mode" = "pack" ]; then
  target="$BUILD_DIR/game.pck"
  echo "대상: $target"
  timeout "$EXPORT_TIMEOUT" "$GODOT_BIN" --headless --path "$PROJECT_DIR" \
    --export-pack "$PRESET" "$target" > "$out_file" 2>&1
else
  target="$BUILD_DIR/$EXE_NAME"
  echo "대상: $target"
  flag="--export-release"
  [ "$mode" = "debug" ] && flag="--export-debug"
  timeout "$EXPORT_TIMEOUT" "$GODOT_BIN" --headless --path "$PROJECT_DIR" \
    "$flag" "$PRESET" "$target" > "$out_file" 2>&1
fi
status=$?
remove_build_info

if [ "$status" -eq 124 ]; then
  echo "TIMEOUT 내보내기가 ${EXPORT_TIMEOUT}초 안에 끝나지 않았습니다" >&2
  exit 1
fi

# 종료 코드만으로는 판정하지 않는다. 설정 오류는 코드 0 으로도 나온다
errors=$(grep -E "^ERROR:|Project export .* failed" "$out_file")
if [ -n "$errors" ] || [ ! -e "$target" ]; then
  echo "FAIL 내보내기 실패" >&2
  grep -vE "^\s*savepack" "$out_file" | tail -20 >&2
  exit 1
fi

# 배포 빌드에 어드민 패널이 없는지(관리자용 빌드면 있는지) 산출물로 확인한다
pck_args=("$target")
[ "$mode" != "pack" ] && pck_args=("$BUILD_DIR")
[ "$channel" = "windows-admin" ] && pck_args+=(--expect-admin)
echo
echo "== 검사: check-release-pck.py"
"$PYTHON_BIN" "$REPO_DIR/scripts/check-release-pck.py" "${pck_args[@]}"   || { echo "FAIL 산출물의 어드민 패널 포함 여부가 프리셋과 다릅니다" >&2; exit 1; }

[ "$mode" = "pack" ] && { echo; echo "완료"; ls -la "$BUILD_DIR"; exit 0; }

# 산출물 폴더 구성
write_version_json "$BUILD_DIR/version.json" "$client_version" "$channel" "$commit" \
  "$engine" "$built_at" "$dirty" "$platform"
copy_licenses "$BUILD_DIR" || { echo "FAIL licenses/ 구성" >&2; exit 1; }
# 웹은 로더·wasm·pck 이름에 내용 해시를 붙인다(캐시 무효화, DEPLOYMENT.md 11장). 체크섬은 바꾼 이름으로 만든다
if [ "$platform" = "web" ]; then
  "$PYTHON_BIN" "$REPO_DIR/scripts/web-hash.py" "$BUILD_DIR" || { echo "FAIL 웹 해시 이름" >&2; exit 1; }
fi

if [ "$platform" = "windows" ]; then
  write_windows_readme "$BUILD_DIR" "$client_version" "$channel" "$EXE_NAME"
  write_checksums "$BUILD_DIR" "SHA256SUMS.txt"
  bundle="karnas-client-$channel-$client_version"
  zip_path="$(dirname "$BUILD_DIR")/$bundle.zip"
  make_zip "$BUILD_DIR" "$zip_path" "$bundle" || { echo "FAIL zip" >&2; exit 1; }
  write_zip_checksum "$zip_path"
else
  write_checksums "$BUILD_DIR" "SHA256SUMS"
fi

echo
echo "완료: $client_version ($channel)"
ls -la "$BUILD_DIR"
[ -n "${zip_path:-}" ] && echo "묶음: $zip_path" && cat "$zip_path.sha256"

if [ "$push" = true ]; then
  push_args=("$BUILD_DIR" --push)
  [ "$assume_yes" = true ] && push_args+=(--yes)
  echo
  bash "$REPO_DIR/scripts/itch-push.sh" "${push_args[@]}"
fi
