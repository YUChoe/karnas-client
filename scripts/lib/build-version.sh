# shellcheck shell=bash
#
# 버전 규칙, 빌드 정보 파일, version.json.
#
# `scripts/godot-build.sh` 가 source 한다. REPO_DIR, PROJECT_DIR 가 정해져 있어야 한다.
#
# 버전 규칙(spec.client.client-distribution R3)
#   web, windows-stable  N                                    양의 정수. 예 2
#   windows-dev          N-dev.<yyyymmddHHMM>.<커밋 7자>      시각은 UTC. 예 2-dev.202612111530.abc1234
#   작업 트리가 더러우면 끝에 -dirty 를 붙인다(--allow-dirty 로만 만들어진다)
# N 의 원본은 project.godot 의 application/config/version 이다. dev 빌드는 같은 N 의
# 릴리스보다 낮은 선행 릴리스로 비교된다(scripts/lib/semver.sh, 서버 게이트도 같다).
# 0.1.0 은 정수 판 이전의 옛 형식이며 1 로 본다(비교에서 0.1.0 < 1).

BUILD_INFO_FILE="build_info.cfg"

# project.godot 의 application/config/version
base_version() {
  sed -n 's/^config\/version="\(.*\)"\r\{0,1\}$/\1/p' "$PROJECT_DIR/project.godot" | head -1
}

# protocol.gd 의 SUPPORTED_VERSIONS 를 JSON 배열로. 예: [1]
protocol_versions_json() {
  sed -n 's/^const SUPPORTED_VERSIONS: Array\[int\] = \(\[[0-9, ]*\]\).*/\1/p' \
    "$PROJECT_DIR/scripts/net/protocol.gd" | head -1
}

git_commit_full() { git -C "$REPO_DIR" rev-parse HEAD; }
git_commit_short() { git -C "$REPO_DIR" rev-parse --short=7 HEAD; }

# 작업 트리에 커밋하지 않은 변경이 있으면 참. 무시 파일(build/, build_info.cfg)은 빼고 본다
git_is_dirty() {
  [ -n "$(git -C "$REPO_DIR" status --porcelain)" ]
}

# 채널과 시각으로 클라이언트 버전을 만든다.
#   $1 channel  $2 N  $3 커밋 7자  $4 yyyymmddHHMM  $5 dirty(true|false)
make_client_version() {
  local channel="$1" base="$2" short="$3" stamp="$4" dirty="$5" version
  case "$channel" in
    windows-dev) version="$base-dev.$stamp.$short" ;;
    *) version="$base" ;;
  esac
  [ "$dirty" = "true" ] && version="$version-dirty"
  echo "$version"
}

# 릴리스 태그 client-v<N>(예: client-v2) 과 project.godot 값을 대조한다.
# HEAD 의 client-v* 태그가 다른 값이면 언제나 실패. 태그가 없으면 $2 가 strict 일 때 실패.
check_release_tag() {
  local base="$1" policy="$2" tags tag
  tags="$(git -C "$REPO_DIR" tag --points-at HEAD --list 'client-v*')"
  for tag in $tags; do
    if [ "$tag" != "client-v$base" ]; then
      echo "릴리스 태그 $tag 가 project.godot 의 버전 $base 와 다릅니다" >&2
      return 1
    fi
  done
  if [ -z "$tags" ]; then
    if [ "$policy" = "strict" ]; then
      echo "HEAD 에 릴리스 태그 client-v$base 가 없습니다." >&2
      echo "  git tag client-v$base 로 표시한 커밋에서 빌드하세요." >&2
      return 1
    fi
    echo "주의: HEAD 에 릴리스 태그 client-v$base 가 없습니다"
  fi
  return 0
}

# 클라이언트가 읽는 빌드 정보 파일(godot/build_info.cfg). 내보내기 뒤에 지운다
#   $1 버전  $2 채널  $3 커밋(전체)
write_build_info() {
  cat > "$PROJECT_DIR/$BUILD_INFO_FILE" <<EOF
; scripts/godot-build.sh 가 내보내기 동안만 만든다. 커밋하지 않는다
[build]

client_version="$1"
channel="$2"
commit="$3"
EOF
}

remove_build_info() {
  rm -f "$PROJECT_DIR/$BUILD_INFO_FILE"
}

# 산출물 옆 version.json
#   $1 출력 경로  $2 버전  $3 채널  $4 커밋  $5 엔진 버전  $6 built_at  $7 dirty  $8 platform
write_version_json() {
  local protocols
  protocols="$(protocol_versions_json)"
  [ -z "$protocols" ] && protocols="[]"
  cat > "$1" <<EOF
{
  "client_version": "$2",
  "channel": "$3",
  "commit": "$4",
  "godot": "$5",
  "built_at": "$6",
  "dirty": $7,
  "platform": "$8",
  "protocol_versions": $protocols
}
EOF
}

# version.json 에서 문자열 필드 하나를 읽는다. jq 없이 쓰려고 이 파일의 형식만 가정한다
#   $1 version.json  $2 키
read_version_field() {
  sed -n "s/^ *\"$2\": \"\\{0,1\\}\\([^\",]*\\)\"\\{0,1\\},\\{0,1\\}\r\\{0,1\\}$/\\1/p" "$1" | head -1
}
