# shellcheck shell=bash
#
# 빌드 환경: Godot 실행 파일과 내보내기 템플릿을 찾는다.
#
# `scripts/godot-build.sh` 가 source 한다. 단독으로 실행하지 않는다.

# Godot 실행 파일을 정한다. GODOT_BIN → PATH 의 godot, godot4 순서다.
# 사용자 홈 경로를 기본값으로 두지 않는다. 다른 PC 나 CI 에서 조용히 틀린
# 경로를 보지 않게 하려는 것이다.
resolve_godot() {
  if [ -n "${GODOT_BIN:-}" ]; then
    if [ ! -x "$GODOT_BIN" ]; then
      echo "GODOT_BIN 이 가리키는 파일을 실행할 수 없습니다: $GODOT_BIN" >&2
      return 2
    fi
    return 0
  fi

  local name
  for name in godot godot4; do
    if command -v "$name" > /dev/null 2>&1; then
      GODOT_BIN="$(command -v "$name")"
      return 0
    fi
  done

  echo "Godot 실행 파일을 찾을 수 없습니다." >&2
  echo "GODOT_BIN 환경 변수로 경로를 주거나 godot 를 PATH 에 넣으세요. 예:" >&2
  echo "  export GODOT_BIN=\"/c/Users/<사용자>/Documents/Godot_v4.7.1-stable_win64/Godot_v4.7.1-stable_win64_console.exe\"" >&2
  return 2
}

# `--version` 출력에서 템플릿 디렉터리 이름을 만든다.
# 4.7.1.stable.official.a13da4feb → 4.7.1.stable
template_version_of() {
  echo "$1" | sed -E 's/^([0-9]+\.[0-9]+(\.[0-9]+)?\.[a-z0-9]+)(\..*)?$/\1/'
}

# 내보내기 템플릿의 상위 디렉터리. OS 마다 다르다. GODOT_TEMPLATES_DIR 로 덮는다.
templates_root() {
  if [ -n "${GODOT_TEMPLATES_DIR:-}" ]; then
    echo "$GODOT_TEMPLATES_DIR"
    return
  fi
  case "$(uname -s)" in
    MINGW*|MSYS*|CYGWIN*) echo "${APPDATA:-$HOME/AppData/Roaming}/Godot/export_templates" ;;
    Darwin) echo "$HOME/Library/Application Support/Godot/export_templates" ;;
    *) echo "${XDG_DATA_HOME:-$HOME/.local/share}/godot/export_templates" ;;
  esac
}

# 엔진 버전과 같은 이름의 템플릿 디렉터리가 있고, 그 안에 이 프리셋이 쓰는
# 템플릿 파일이 있어야 한다. version.txt 가 있으면 내용도 대조한다.
#   $1 엔진 --version 출력  $2 platform(web|windows)  $3 mode(release|debug)
#   $4 export_presets.cfg 경로
# 성공하면 TEMPLATE_DIR 를 채운다.
check_templates() {
  local engine="$1" platform="$2" mode="$3" presets="$4"
  local want root file
  want="$(template_version_of "$engine")"
  root="$(templates_root)"
  TEMPLATE_DIR="$root/$want"

  if [ ! -d "$TEMPLATE_DIR" ]; then
    echo >&2
    echo "엔진 $engine 에 맞는 내보내기 템플릿이 없습니다: $TEMPLATE_DIR" >&2
    if [ -d "$root" ]; then
      echo "설치된 템플릿: $(ls "$root" 2>/dev/null | tr '\n' ' ')" >&2
    fi
    echo "다음 중 하나로 설치하세요." >&2
    echo "  1. 편집기 > 편집기 > 내보내기 템플릿 관리 > 다운로드" >&2
    echo "  2. Godot_v${want%.stable}-stable_export_templates.tpz 를 받아" >&2
    echo "     위 디렉터리에 압축을 풀기" >&2
    echo "템플릿 없이 리소스 묶음만 확인하려면 --pack-only 를 쓰세요." >&2
    return 1
  fi

  if [ -f "$TEMPLATE_DIR/version.txt" ]; then
    local recorded
    recorded="$(tr -d '\r\n' < "$TEMPLATE_DIR/version.txt")"
    if [ "$recorded" != "$want" ]; then
      echo "템플릿 버전이 엔진과 다릅니다: 템플릿 $recorded, 엔진 $want" >&2
      return 1
    fi
  fi

  case "$platform" in
    windows) file="windows_${mode}_x86_64.exe" ;;
    web)
      # 웹 프리셋이 스레드를 끄면 nothreads 템플릿을 쓴다
      if grep -q '^variant/thread_support=false' "$presets"; then
        file="web_nothreads_${mode}.zip"
      else
        file="web_${mode}.zip"
      fi
      ;;
    *) file="" ;;
  esac

  if [ -n "$file" ] && [ ! -f "$TEMPLATE_DIR/$file" ]; then
    echo "템플릿 파일이 없습니다: $TEMPLATE_DIR/$file" >&2
    echo "템플릿 설치가 불완전합니다. 다시 받으세요." >&2
    return 1
  fi
  return 0
}

# 파이썬 실행 파일. Windows 의 python3 는 스토어 안내 스텁일 수 있어 python 을 먼저 본다
resolve_python() {
  local name
  for name in python python3; do
    if command -v "$name" > /dev/null 2>&1 && "$name" -c "import sys" > /dev/null 2>&1; then
      PYTHON_BIN="$(command -v "$name")"
      return 0
    fi
  done
  echo "python 을 찾을 수 없습니다" >&2
  return 2
}
