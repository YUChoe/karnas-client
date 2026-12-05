# shellcheck shell=bash
#
# 배포 폴더 구성: 글꼴·에셋 라이선스, README.txt, 체크섬, zip.
#
# `scripts/godot-build.sh` 가 source 한다. REPO_DIR, PROJECT_DIR, PYTHON_BIN 이 필요하다.

# licenses/ 에 글꼴(Noto, Anton, SIL OFL 1.1) 라이선스, godot/assets 아래 에셋 출처 파일
# (licenses/assets/<원래 경로>), 한 장짜리 THIRD_PARTY.md 를 둔다
copy_licenses() {
  local dir="$1"
  mkdir -p "$dir/licenses"
  cp "$PROJECT_DIR"/resources/fonts/OFL-*.txt "$dir/licenses/"
  "$PYTHON_BIN" -I "$REPO_DIR/scripts/collect-licenses.py" "$PROJECT_DIR" "$dir/licenses"
}

# Windows 배포 폴더의 안내문. 채널에 따라 접속 대상 문구가 다르다
#   $1 폴더  $2 버전  $3 채널  $4 실행 파일 이름
write_windows_readme() {
  local dir="$1" version="$2" channel="$3" exe="$4"
  local target_ko target_en
  case "$channel" in
    windows-dev)
      target_ko="개발 빌드입니다. 운영 서버(wss://mud.noizze.net/ws)에서 e2e 시험을 하는 버전입니다. 로그는 %APPDATA%\Godot\app_userdata\The Karnas Chronicles\logs\godot.log 에 남습니다. 같은 PC 의 개발 서버(ws://localhost:3000/ws)에 붙으려면 --profile=dev 를 줍니다."
      target_en="Development build for end-to-end testing on the live server (wss://mud.noizze.net/ws). Logs are written to %APPDATA%\Godot\app_userdata\The Karnas Chronicles\logs\godot.log. Pass --profile=dev to connect to a dev server on this PC (ws://localhost:3000/ws)."
      ;;
    windows-admin)
      target_ko="관리자용 빌드입니다. 어드민 패널(설정 화면)이 들어 있으므로 배포하지 않습니다. 운영 서버(wss://mud.noizze.net/ws)에 접속합니다."
      target_en="Administrator build with the admin panel (Settings). Do not distribute. Connects to the live server (wss://mud.noizze.net/ws)."
      ;;
    *)
      target_ko="운영 서버(wss://mud.noizze.net/ws)에 접속합니다."
      target_en="Connects to the live server (wss://mud.noizze.net/ws)."
      ;;
  esac

  # 치환 값에 / 와 & 가 없으므로 구분자는 | 를 쓴다. 경로의 \ 는 sed 용으로 겹친다
  target_ko="${target_ko//\\/\\\\}"
  target_en="${target_en//\\/\\\\}"
  sed -e "s|@VERSION@|$version|g" \
      -e "s|@CHANNEL@|$channel|g" \
      -e "s|@EXE@|$exe|g" \
      -e "s|@TARGET_KO@|$target_ko|g" \
      -e "s|@TARGET_EN@|$target_en|g" \
      "$REPO_DIR/scripts/templates/README-windows.txt" > "$dir/README.txt"
}

# 폴더 안 모든 파일의 sha256 을 $2 이름으로 쓴다(그 파일 자신은 뺀다)
#   $1 폴더  $2 체크섬 파일 이름
write_checksums() {
  local dir="$1" name="$2"
  (
    cd "$dir" || exit 1
    rm -f "$name"
    find . -type f ! -name "$name" | sed 's|^\./||' | LC_ALL=C sort \
      | while IFS= read -r file; do sha256sum "$file"; done > "$name.tmp"
    # Windows 의 sha256sum 은 이름 앞에 * 를 붙인다. 형식을 하나로 맞춘다
    sed 's/ \*/  /' "$name.tmp" > "$name"
    rm -f "$name.tmp"
  )
}

# 폴더를 zip 으로 묶는다. 압축 안 최상위 디렉터리 이름은 $3 이다
#   $1 폴더  $2 zip 경로  $3 최상위 이름
make_zip() {
  rm -f "$2"
  "$PYTHON_BIN" -I - "$1" "$2" "$3" <<'EOF'
import os, sys, zipfile
src, out, prefix = sys.argv[1], sys.argv[2], sys.argv[3]
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as z:
    for root, dirs, files in os.walk(src):
        dirs.sort()
        for name in sorted(files):
            path = os.path.join(root, name)
            rel = os.path.relpath(path, src).replace(os.sep, "/")
            z.write(path, prefix + "/" + rel)
EOF
}

# zip 옆에 <zip>.sha256 을 쓴다
write_zip_checksum() {
  (
    cd "$(dirname "$1")" || exit 1
    sha256sum "$(basename "$1")" | sed 's/ \*/  /' > "$(basename "$1").sha256"
  )
}
