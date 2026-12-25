# 클라이언트 배포

Godot 클라이언트의 빌드, 제공, 확인, 롤백 절차입니다. 서버, 게이트웨이, 웹사이트의
배포는 각 저장소의 문서를 봅니다. 결정과 배경은 기획 위키의
`spec.client.client-distribution`(requirements, design, tasks)에 있습니다.

## 1. 플랫폼과 채널

| 채널 | 플랫폼 | 제공 | 프리셋 | 폴더 | 접속 대상 |
|---|---|---|---|---|---|
| `windows-dev` | Windows | 로컬 시험용. itch.io 에 올리지 않음 | `Windows Desktop Dev` | `build/windows-dev/` | `wss://mud.noizze.net/ws` |
| `windows-stable` | Windows | itch.io `windows-stable`, 점검(릴리스) 때 | `Windows Desktop` | `build/windows/` | `wss://mud.noizze.net/ws` |
| `web` | 브라우저(iPad 는 Safari) | nginx `/play/` 정적 파일 | `Web` | `build/web/` | `wss://mud.noizze.net/ws` |

클라이언트에는 관리 기능이 없습니다. 예전 Godot 어드민 패널과 관리자용 빌드(`windows-admin`)는 지웠고
관리는 웹 관리 화면(karnas.noizze.net/admin/)에서 합니다(owner 결정 item 99, 2026-12-06).

owner e2e 시험은 웹 `/play/` 와 `windows-stable` 로 합니다. `windows-dev` 는 로컬 시험용이며 itch.io 에
올리지 않습니다(owner 규칙 2026-12-15, 6장).

지원하지 않는 플랫폼: macOS, Linux, Android, iOS 네이티브. GitHub Releases 는 쓰지 않습니다.
Windows 실행 파일은 코드 서명을 하지 않습니다. SmartScreen 안내문(`README.txt`)과 체크섬으로 대응합니다.

## 2. 준비

- Godot 4.7.1. 빌드 스크립트는 `GODOT_BIN` 환경 변수, 없으면 `PATH` 의 `godot`(`godot4`)를 씁니다.
  사용자 홈 경로를 기본값으로 두지 않습니다. 이 PC 에서는:

  ```bash
  export GODOT_BIN="/c/Users/USER/Documents/Godot_v4.7.1-stable_win64/Godot_v4.7.1-stable_win64_console.exe"
  ```

- 내보내기 템플릿 4.7.1. 엔진 `--version` 에서 만든 이름(`4.7.1.stable`)의 디렉터리가 있어야 하고 프리셋이
  쓰는 템플릿 파일(`windows_release_x86_64.exe`, `web_nothreads_release.zip`, `--debug` 때만 `windows_debug_x86_64.exe`)이
  있어야 합니다. 템플릿 안에 `version.txt` 가 있으면 내용도 대조합니다. `GODOT_TEMPLATES_DIR` 로 위치를 덮습니다.

  | OS | 기본 위치 |
  |---|---|
  | Windows | `%APPDATA%/Godot/export_templates/` |
  | Linux | `~/.local/share/godot/export_templates/` |
  | macOS | `~/Library/Application Support/Godot/export_templates/` |

- Python 3.10 이상(zip 묶기, 계약 대조).
- 계약 대조(`--check`)에는 서버 저장소 사본이 필요합니다. `SERVER_REPO` 또는 형제 디렉터리 `karnas-server`.
- itch.io 업로드에는 `butler` 와 로그인이 필요합니다(7장).

## 3. 빌드

```bash
bash scripts/godot-build.sh --platform windows --channel dev       # windows-dev
bash scripts/godot-build.sh --platform windows --channel stable    # windows-stable. 검사와 태그 검사
bash scripts/godot-build.sh --platform web                         # web. 검사 기본 실행
```

| 인자 | 뜻 |
|---|---|
| `--platform web\|windows` | 플랫폼 |
| `--channel dev\|stable` | Windows 채널. 기본 `stable`. 웹은 받지 않음 |
| `--check` | 빌드 전 `godot-check.sh`, `godot-test.sh`, `check-contract-coverage.py`. stable 과 web 은 기본 실행 |
| `--allow-dirty` | 커밋하지 않은 변경이 있어도 빌드. 버전에 `-dirty` 가 붙고 `version.json` 의 `dirty` 가 `true` |
| `--push` | 빌드 뒤 `scripts/itch-push.sh` 로 업로드(Windows 만). `windows-dev` 에는 쓰지 않음(6장) |
| `--yes` | `windows-stable` 업로드의 확인 질문을 건너뜀 |

기존 인자는 그대로 동작합니다. 로컬 확인용이라 깨끗한 트리 검사와 기본 검사를 하지 않고, `--push` 를 받지 않습니다.

```bash
bash scripts/godot-build.sh              # = windows stable, 로컬
bash scripts/godot-build.sh --dev        # = windows dev, 로컬
bash scripts/godot-build.sh --web        # = web, 로컬
bash scripts/godot-build.sh --debug      # 상용 프리셋 디버그
bash scripts/godot-build.sh --pack-only  # .pck 만. 템플릿 불필요
```

스크립트가 멈추는 경우: Godot 를 찾지 못함, 템플릿 버전 불일치, 작업 트리가 더러움(배포용), `windows-stable` 인데
HEAD 에 `client-v<N>` 태그가 없음, HEAD 의 `client-v*` 태그가 `project.godot` 의 버전과 다름, 검사 실패, 내보내기 오류.

빌드 때마다 산출물 폴더를 비우고 다시 만듭니다. 지난 빌드의 파일이 함께 올라가지 않게 하려는 것입니다.

## 4. 버전

원본은 `godot/project.godot` 의 `application/config/version` 이고 소수점 없는 양의 정수 `N` 입니다(owner 결정
2026-12-11 item 130). 첫 정수 판은 `2` 이며, 그 전에 나간 `0.1.0` 을 `1` 로 봅니다.

| 채널 | 버전 | 예 |
|---|---|---|
| `web`, `windows-stable` | `N` | `2` |
| `windows-dev` | `N-dev.<yyyymmddHHMM>.<커밋 7자>` | `2-dev.202612021530.a7d2df0` |

- 시각은 UTC 입니다. 분 단위라 같은 날 빌드도 순서가 정해지고, 선행 릴리스라 같은 `N` 보다 낮습니다.
- 비교(서버 게이트, `scripts/lib/semver.sh`): `N` 과 `N-선행` 은 `N.0.0` 과 같게 읽고 선행 릴리스는 SemVer 규칙
  그대로입니다. 옛 형식 `X.Y.Z[-선행]` 도 계속 받습니다. 그래서 `0.1.0 < 1 < 2-dev.* < 2 < 3` 입니다.
- `--allow-dirty` 빌드는 끝에 `-dirty` 가 붙습니다. `windows-stable` 에는 올리지 않습니다.
- 릴리스는 `project.godot` 의 버전을 올리는 커밋과 태그 `client-v<N>`(예: `client-v2`)로 표시합니다. `windows-stable` 빌드는
  그 태그가 HEAD 에 있어야 합니다. 웹은 태그가 없으면 경고만 합니다.

빌드 정보 파일: 스크립트가 내보내기 직전에 `godot/build_info.cfg`(gitignore)를 쓰고 내보낸 뒤 지웁니다.
프리셋의 `include_filter` 로 pck 에 들어갑니다. 클라이언트(`scripts/net/build_info.gd`)가 읽어 `client_info`
의 `client_version`, `channel` 로 보내고 기동 로그와 로그인 화면 오른쪽 아래(작은 글씨 `v2 · web`)에 보입니다.
파일이 없으면(편집기) `application/config/version` 과 채널 `dev` 이고 `client_info` 에 `channel` 을 싣지 않습니다.

```
클라이언트 버전: 2-dev.202612021530.a7d2df0 (채널 windows-dev, build_info.cfg)
접속 대상: wss://mud.noizze.net/ws (production)
```

`version.json`(산출물 폴더):

```json
{
  "client_version": "2-dev.202612021530.a7d2df0",
  "channel": "windows-dev",
  "commit": "<전체 커밋>",
  "godot": "4.7.1.stable.official.a13da4feb",
  "built_at": "2026-12-02T15:30:00Z",
  "dirty": false,
  "platform": "windows",
  "protocol_versions": [1]
}
```

## 5. 산출물

Windows 폴더(`build/windows-dev/` 의 예):

| 파일 | 내용 |
|---|---|
| `The Karnas Chronicles.exe` | 실행 파일 |
| `The Karnas Chronicles.pck` | 리소스(dev 만. stable 은 exe 에 포함) |
| `README.txt` | 실행, SmartScreen 경고 대응, 체크섬 확인, 접속 대상 변경(한국어, 영어) |
| `SHA256SUMS.txt` | 폴더 안 모든 파일의 sha256 |
| `version.json` | 4장 |
| `licenses/` | 글꼴 OFL 라이선스(`OFL-*.txt`), `godot/assets` 아래 출처 파일(`assets/<원래 경로>/CREDITS.md`, `LICENSE.txt` 등), 한 장 요약 `THIRD_PARTY.md` |

실행 파일 이름은 프로젝트 이름(`config/name`)을 따른다. 'Echoes of the Fallen Age' 에서
'The Karnas Chronicles' 로 바꾼 뒤(item 59, 2026-12-02) 첫 itch 업로드에서 butler 가 옛
exe·pck 를 지우고 새 이름의 파일을 올린다. 사용자 데이터 폴더도 바뀌며, 첫 실행 때 옛
폴더의 설정·자동 로그인 열쇠·지도 기억을 새 폴더로 복사한다(`scripts/state/legacy_user_data.gd`).

폴더를 묶은 `build/karnas-client-<채널>-<버전>.zip` 과 `.zip.sha256` 이 함께 나옵니다. itch.io 없이 전달할 때
이 zip 을 씁니다. 웹 폴더에는 `version.json`, `licenses/`, `SHA256SUMS` 가 더해집니다.

아이콘(세리프 K, 원본 `icon.svg`·작은 벌 `icon-small.svg`)은 `godot/resources/icon/` 에 있고
`scripts/build-icon.py` 로 다시 그립니다. 48px 이하는 작은 벌에서, 그보다 크면 큰 벌에서 그 크기로 바로 그립니다.
`icon.ico` 는 Windows 프리셋의 `application/icon`(실행 파일 아이콘, `modify_resources=true`)과
`config/windows_native_icon`(창·작업 표시줄)에, `icon-512.png` 는 `config/icon` 으로 웹의 favicon
(`index.icon.png`)과 `index.apple-touch-icon.png` 에 쓰입니다.

4.7.1 크기(2026-12-02, 이 PC):

| 산출물 | 크기(B) |
|---|---:|
| `windows-stable` 단일 exe(`embed_pck=true`) | 110,297,424 |
| `windows-dev` exe | 103,122,944 |
| `windows-dev` pck | 1,087,220 |
| `web` wasm(2026-12-01 웹 배포 묶음) | 39,513,091 |

## 6. windows-dev 채널 운영

- 용도: 로컬 시험용 빌드입니다. itch.io 에 올리지 않습니다(owner 규칙 2026-12-15). owner 의 e2e 시험은
  웹 `/play/` 와 `windows-stable` 로 합니다. 테스터 배포도 이 채널로 하지 않습니다.
- 접속 대상: 기본은 운영 서버(`wss://mud.noizze.net/ws`)입니다(빌드 스크립트 동작은 그대로). 같은 PC 의 개발
  서버(`ws://localhost:3000/ws`)에 붙으려면 명령줄에 `--profile=dev` 를 줍니다. 그 밖의 대상은 `client.cfg` 의
  `profile="custom"` 과 `host`, `port`, `secure` 로 바꿉니다(README.txt 4번).
- 내보내기: 상용과 같은 릴리스 템플릿입니다(owner 결정 2026-12-02). 창 제목에 `(DEBUG)` 가 붙지 않고 디버그 기능도
  빠집니다. 개발 빌드임은 `devbuild` 기능 태그와 `version.json` 의 채널로 압니다. 디버그 빌드가 필요하면 로컬에서
  `--debug` 를 씁니다.
- 편집기가 남긴 `client.cfg`(`flavour="dev"`, `profile="dev"`)는 개발 빌드가 따르지 않습니다. 빌드 종류가
  다르기 때문이며(`flavour="devbuild"`), 첫 실행에 운영 대상으로 덮어 씁니다. 명령줄 `--profile=` 은 그
  실행에만 쓰고 저장하지 않습니다.
- 어떻게: `bash scripts/godot-build.sh --platform windows --channel dev` 로 만들어 로컬에서 실행합니다. `--push` 는
  쓰지 않습니다. 버전은 4장의 dev 규칙으로 자동으로 정해집니다.
- itch.io 의 기존 `windows-dev` 채널(2026-12-02 첫 푸시, 7장 기록)은 더 올리지 않습니다.
- 서버 버전 게이트(13장)는 최저 버전만 봅니다. dev 빌드 버전은 선행 릴리스라 같은 `N` 보다 낮으므로, 서버의
  `min_version` 이 `3` 이면 `3-dev.*` 도 거부됩니다. dev 빌드를 운영에 붙이려면 `3-0` 처럼 둡니다.

로컬 개발 서버 띄우기(예):

```bash
# 서버(karnas-server). 운영 DB 사본을 작업 공간 안에 둔다
TELNET_HOST=127.0.0.1 DATABASE_URL=sqlite:///data/<사본>/mud_engine.db python -m src.mud_engine.main
# 게이트웨이(karnas-gateway). ws://localhost:3000 → TCP 4000/4001
WS_PORT=3000 TELNET_HOST=127.0.0.1 node dist/server/server/start.js
```

## 7. itch.io 업로드

`scripts/itch-push.sh <폴더>` 가 폴더의 `version.json` 에서 버전과 채널을 읽어
`butler push <폴더> <계정>/<게임>:<채널> --userversion <버전>` 을 실행합니다.

```bash
bash scripts/itch-push.sh build/windows                                   # 확인만. 올리지 않음
ITCH_TARGET=noizzegame/karnas bash scripts/itch-push.sh build/windows --push   # 업로드(windows-stable)
```

- `--push` 가 없으면 체크섬 확인, 실행할 명령, 가능하면 `butler push-preview` 만 보입니다.
- `--push` 때 순서: 체크섬 확인 → itch 의 현재 최신 조회(`wharf/latest`, 응답할 때만) → `push-preview` →
  (`windows-stable` 은 확인 질문, `--yes` 로 생략) → `push` → 보관(8장).
- 올릴 버전이 itch 의 최신과 같거나 낮으면 경고합니다. 롤백 때는 의도한 것이므로 막지 않습니다.
- `--hidden` 은 새 채널의 첫 푸시에만 씁니다.
- `windows-stable` 은 점검 중(서버를 내린 뒤)에만 올립니다. 점검 전에 미리 올리지 않습니다.
- 처리 상태: `butler status <계정>/<게임>:<채널>`.
- 대상: `noizzegame/karnas`(https://noizzegame.itch.io/karnas, Restricted + 비밀번호). 비밀번호는 암호 관리 도구에만
  두고 저장소와 문서에 쓰지 않습니다. 올리는 채널은 `windows-stable` 뿐입니다(`windows-dev` 는 6장).
- itch.io 계정의 이메일 인증이 끝나야 빌드를 올릴 수 있습니다. 안 됐으면 `butler push` 가
  `itch.io API error (400): /wharf/builds: Please verify your account's email address` 로 실패합니다.
- `wharf/latest` 는 Restricted 페이지에서 응답하지 않습니다(spec tasks 0.4 결론). 2026-12-02 에 빌드가 없을 때와
  첫 빌드가 처리된 뒤 모두 HTTP 400 `{"errors":["invalid game"]}` 였습니다. 그래서
  - 앱의 새 버전 알림(spec 5단계)은 넣지 않습니다. 버전이 맞지 않으면 서버의 거부 안내만 씁니다.
  - 서버의 `windows-dev` 최신은 itch 조회가 아니라 서버 설정 파일로 관리합니다(서버 spec 의 대체안).
  - `itch-push.sh` 의 최신 비교 경고는 동작하지 않습니다. 최신 확인은 `butler status` 로 합니다.
  - 페이지를 공개로 바꾸면 다시 확인합니다.

첫 푸시 기록

| 날짜 | 채널 | 버전 | 업로드 | 빌드 | 비고 |
|---|---|---|---|---|---|
| 2026-12-02 | `windows-dev` | `0.1.0-dev.202612020741.b4db604` | #21018386 | #2570101 | `--hidden` 없음, 99.58 MiB(패치 36.75 MiB) |

시크릿: 자격 증명은 `butler login` 이 `%USERPROFILE%\.config\itch\butler_creds` 에 둡니다. CI 는
`BUTLER_API_KEY` 환경 변수(GitHub 시크릿)를 씁니다. 스크립트는 그 값을 읽거나 출력하지 않습니다. 키가 로그에
나오면 itch.io 의 API keys 페이지에서 즉시 폐기합니다.

## 8. 보관

- 위치: `CLIENT_RELEASE_ARCHIVE`(기본 `~/karnas-client-releases`)`/<채널>/<버전>/`. 저장소 밖입니다.
- 내용: 올린 묶음 zip 과 `.zip.sha256`, `version.json`, `SHA256SUMS.txt`. `itch-push.sh --push` 가 업로드에
  성공한 뒤 복사합니다(`--no-archive` 로 생략).
- 정리: 채널마다 최근 3개를 남깁니다. 스크립트는 그 밖의 폴더를 `rm -rf` 명령으로 출력만 하고 지우지 않습니다.
  `windows-stable` 은 롤백에 쓰므로 직전 릴리스를 지우지 않았는지 확인하고 지웁니다.

## 9. 배포 확인(Windows)

1. `butler status noizzegame/karnas:<채널>` 의 VERSION 이 기대 버전이고 BUILD 가 처리 완료(√).
   Restricted 동안 `wharf/latest` 는 쓰지 않습니다(7장).
2. 받은 파일의 체크섬이 `SHA256SUMS.txt` 와 같다(`certutil -hashfile <파일> SHA256`).
3. 실행해 SmartScreen 안내대로 열리고, 기동 로그에 `클라이언트 버전: ... (채널 <채널>, build_info.cfg)` 와
   `접속 대상:` 줄, `연결 상태: READY` 가 나온다. 로그는
   `%APPDATA%\Godot\app_userdata\The Karnas Chronicles\logs\godot.log`(`user://logs/godot.log`)에 남는다.
4. 서버 로그에 `클라이언트 정보: version=<버전>, channel=<채널>, platform=windows` 가 남는다.

## 10. 롤백(Windows)

이전 릴리스의 보관 zip 을 풀어 그 폴더를 다시 올립니다. itch.io 의 최신은 마지막에 올린 빌드입니다.

```bash
unzip ~/karnas-client-releases/windows-stable/<이전 버전>/karnas-client-windows-stable-<이전 버전>.zip -d /tmp/rollback
bash scripts/itch-push.sh /tmp/rollback/karnas-client-windows-stable-<이전 버전> --push
```

서버 버전 게이트(13장)의 최저 버전을 이번 릴리스로 올렸다면 같은 점검에서 이전 값으로 되돌립니다. 판단은 owner 가 합니다.

## 11. 웹

웹 빌드(`--platform web`, `--web`)는 내보낸 뒤 `scripts/web-hash.py` 가 로더·wasm·pck 이름에 내용 해시를 붙입니다.
nginx 의 wasm 캐시(1시간)와 브라우저 캐시 때문에 새 pck 와 옛 wasm 이 섞여 로드되는 일을 막습니다.

Godot 4.7.1 웹 로더는 `index.html` 의 `GODOT_CONFIG.executable` 하나로 `<exe>.wasm`, `<exe>.pck`,
`<exe>.audio.worklet.js`, `<exe>.audio.position.worklet.js` 를 찾고, 로더 자신은 `<script src="index.js">` 입니다.
그래서 바꾸는 참조는 `executable`, `fileSizes` 의 키, `<script src>` 셋입니다(2026-12-06 확인).

| 단계 | 내용 |
|---|---|
| 해시 | `index.js`, `.wasm`, `.pck`, 두 worklet 의 내용을 이어 sha256 앞 12자. 같은 입력이면 같은 해시 |
| 이름 | `index.<해시>.js`, `.wasm`, `.pck`, `.audio.worklet.js`, `.audio.position.worklet.js` |
| 그대로 | `index.html`, `version.json`(캐시하지 않음, 마지막에 올림), 아이콘 `index*.png`, `licenses/` |
| 기록 | `version.json` 의 `web_hash`, `web_files`(이름 → 크기), `SHA256SUMS` 는 바꾼 이름으로 |
| 검증 | `index.html` 이 가리키는 파일이 모두 있고 크기가 `fileSizes` 와 같다(`web-hash.py --verify`) |

올리기(호스트에서, 운영 폴더에 쓰는 것은 owner 승인 뒤):

```bash
bash scripts/web-publish.sh --assets-only build/web /var/www/mud/play   # 점검 전 미리(옛 index.html 은 그대로)
bash scripts/web-publish.sh build/web /var/www/mud/play                 # 점검 중: 해시 파일 → version.json → index.html
bash scripts/verify-web.sh https://mud.noizze.net/play/ --expect-version 0.2.0
```

- `web-publish.sh` 는 해시 파일을 먼저, `version.json` 과 `index.html` 을 마지막에 올립니다. 마지막 두 파일이
  전환점이고 그 전까지 열린 탭과 새로고침은 옛 해시 파일을 씁니다. 옛 해시 파일은 지우지 않습니다.
- 올릴 때마다 지금 판과 새 판의 `index.html`·`version.json` 을 `<대상>/.releases/<client_version>/` 에 남깁니다.
  지금 판과 직전 2개(모두 3개)만 남기고 그보다 오래된 해시 파일과 보관본은 손으로 지우지 않고 서버 저장소의
  `python -m scripts.deploy prune`(미리 보기) → `prune --yes` 로 지웁니다. 반영 마지막 단계이고 `verify` 가 통과한 뒤에 합니다.
  규칙(`/play` 백업 최근 2개, DB·콘텐츠 백업, 게임 로그 포함)은 카르나스 서버 저장소 `docs/deploy.md` 의 '보관 규칙과 prune' 표에
  있습니다. 남은 판은 `web-publish.sh --list` 로 봅니다.
- 롤백: `bash scripts/web-publish.sh --rollback <이전 버전> /var/www/mud/play`. 보관본이 가리키는 해시 파일이
  남아 있는지 확인한 뒤 같은 순서로 되돌립니다. 서버 최저 버전(13장)도 같은 점검에서 되돌립니다.
- `verify-web.sh` 는 읽기 전용입니다. `index.html` 200, 해시 이름, 다섯 파일의 200, wasm 의 `application/wasm`,
  wasm·pck 크기, `version.json` 의 `web_hash` 와 기대 버전을 봅니다. `index.html`·`version.json` 의
  `Cache-Control: no-cache` 가 없으면 경고(`--strict` 면 실패)합니다.
- 웹사이트 저장소(nginx) 요청: `/play/index.html`, `/play/version.json` 에 `Cache-Control: no-cache`, 해시 파일에
  긴 `max-age`(선택). 적용 전에는 `index.html` 이 브라우저 휴리스틱 캐시에 남을 수 있어 해시 방식이 반쪽입니다.

## 12. 릴리스 체크리스트(초안)

사전(영향 없음)
1. 작업 트리가 깨끗하고 검사가 통과한다.
2. `project.godot` 의 버전(정수)을 하나 올리고 태그 `client-v<N>` 을 만든다.
3. `--platform web`, `--platform windows --channel stable` 로 빌드한다. `windows-stable` 은 올리지 않는다.
4. (선택) `web-publish.sh --assets-only` 로 웹 해시 파일을 미리 올린다.

점검
5. 공지 → 서버 종료 → 서버 패치 준비(서버 쪽). 서버 `configs/client_versions.json` 의 `min_version` 을 새 버전으로(13장).
6. `bash scripts/itch-push.sh build/windows --push` 와 `butler status` 로 처리 완료 확인. `web-publish.sh` 로 웹 교체.
7. 서버 기동. 기동 로그의 `클라이언트 버전 게이트: on, min_version=...` 확인.

확인
8. 9장, `verify-web.sh`, 옛 버전 클라이언트가 안내 화면을 받는지. 문제가 있으면 owner 가 판단해 10장·11장으로 롤백한다.

## 13. 서버 버전 게이트(최소판)

서버(`karnas-server` `server/client_gate.py`)는 인증 전 `client_info` 의 `client_version` 을 서버 설정 파일
`configs/client_versions.json` 의 `min_version` 과 4장의 규칙으로 비교합니다(owner 결정 2026-12-06 item 54, 최저 버전과
안내 화면만. 정수 판은 2026-12-11 item 130). 채널별 최신 일치, itch 최신 조회, 점검 공지는 아직 없습니다.

| 경우 | 서버 | 클라이언트 |
|---|---|---|
| 같거나 높음 | 통과(`content_manifest`) | 그대로 로그인 |
| 낮음, 버전 없음, 형식 아님(`N[-선행]`·`X.Y.Z[-선행]` 이 아님) | `error` `CLIENT_VERSION_MISMATCH`(`message` 안내 키, `data` 의 `client_version`·`channel`·`min_version`) 후 연결 닫음 | 재연결을 멈추고 안내 화면만. 웹은 새로고침 버튼, Windows 는 itch 페이지(`https://noizzegame.itch.io/karnas`, 빌드 상수) |
| `client_info` 전에 `login`·`register` | `error` `CLIENT_INFO_REQUIRED`, 연결 유지 | 경고 로그(클라이언트 버그). 클라이언트는 READY 전에 `client_info` 를 먼저 보낸다 |

- 선행 릴리스(`3-dev.*`)는 `3` 보다 낮습니다. dev 빌드까지 받으려면 `min_version` 을 `3-0` 처럼 씁니다.
  `min_version` 은 두 형식 모두 쓸 수 있습니다. 정수 판 2 를 낼 때는 `0.1.0-0` 그대로 둡니다(옛 클라이언트도 통과).
- 정수 버전을 읽지 못하는 서버(item 130 이전)는 `2` 를 형식 아님으로 거부합니다. 정수 판 클라이언트는 두 형식을
  모두 받는 서버를 먼저 반영한 뒤에 올립니다.
- 끄기: 서버 환경 `CLIENT_VERSION_CHECK=off` 로 재기동(롤백 수단). 값은 기동 때 한 번 읽습니다.
- 이 기능이 들어가기 전의 클라이언트(`6f9f787` 까지)는 `CLIENT_VERSION_MISMATCH` 를 몰라 경고 로그만 남기고
  재연결을 되풀이합니다. 그 클라이언트를 막으려면 이 판을 먼저 배포한 뒤 최저 버전을 올립니다.
