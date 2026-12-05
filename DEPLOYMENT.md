# 클라이언트 배포

Godot 클라이언트의 빌드, 제공, 확인, 롤백 절차입니다. 서버, 게이트웨이, 웹사이트의
배포는 각 저장소의 문서를 봅니다. 결정과 배경은 기획 위키의
`spec.client.client-distribution`(requirements, design, tasks)에 있습니다.

## 1. 플랫폼과 채널

| 채널 | 플랫폼 | 제공 | 프리셋 | 폴더 | 접속 대상 |
|---|---|---|---|---|---|
| `windows-dev` | Windows | itch.io `windows-dev`, 수시 | `Windows Desktop Dev` | `build/windows-dev/` | `wss://mud.noizze.net/ws` |
| `windows-stable` | Windows | itch.io `windows-stable`, 점검(릴리스) 때 | `Windows Desktop` | `build/windows/` | `wss://mud.noizze.net/ws` |
| `web` | 브라우저(iPad 는 Safari) | nginx `/play/` 정적 파일 | `Web` | `build/web/` | `wss://mud.noizze.net/ws` |
| `windows-admin` | Windows | 배포하지 않음. 관리자 PC 에서만 | `Windows Desktop Admin` | `build/windows-admin/` | `wss://mud.noizze.net/ws` |

어드민 패널(서버 `admin` 채널을 쓰는 관리 화면, `scenes/admin/`, `scripts/admin/`)은 배포 빌드
(`windows-dev`, `windows-stable`, `web`)에 싣지 않습니다(owner 결정 item 86, 2026-12-04). 세 프리셋의
`exclude_filter` 가 두 디렉터리를 빼고, 클라이언트는 기능 태그로 진입점(설정 화면의 어드민 버튼)을 감춥니다
(`scenes/boot/admin_entry.gd`). 권한은 서버가 확인하지만 공개 빌드에 관리 화면과 어드민 접속 경로를 둘
이유가 없습니다. 관리자는 편집기 실행이나 `windows-admin` 빌드로 패널을 씁니다. 이 빌드는 기능 태그 `admin`
으로 패널을 싣고, 어디에도 올리지 않습니다(`--push` 를 받지 않고 `itch-push.sh` 도 채널을 거부합니다).
빌드 스크립트는 내보낸 뒤 `scripts/check-release-pck.py` 로 .pck 의 파일 목록을 보고, 배포 빌드에 어드민
파일이 있거나 관리자용 빌드에 없으면 실패합니다.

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
bash scripts/godot-build.sh --platform windows --channel admin     # windows-admin. 관리자용, 올리지 않음
```

| 인자 | 뜻 |
|---|---|
| `--platform web\|windows` | 플랫폼 |
| `--channel dev\|stable\|admin` | Windows 채널. 기본 `stable`. 웹은 받지 않음 |
| `--check` | 빌드 전 `godot-check.sh`, `godot-test.sh`, `check-contract-coverage.py`. stable 과 web 은 기본 실행 |
| `--allow-dirty` | 커밋하지 않은 변경이 있어도 빌드. 버전에 `-dirty` 가 붙고 `version.json` 의 `dirty` 가 `true` |
| `--push` | 빌드 뒤 `scripts/itch-push.sh` 로 업로드(Windows 만) |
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
HEAD 에 `client-vX.Y.Z` 태그가 없음, HEAD 의 `client-v*` 태그가 `project.godot` 의 버전과 다름, 검사 실패, 내보내기 오류.

빌드 때마다 산출물 폴더를 비우고 다시 만듭니다. 지난 빌드의 파일이 함께 올라가지 않게 하려는 것입니다.

## 4. 버전

원본은 `godot/project.godot` 의 `application/config/version`(`X.Y.Z`)입니다.

| 채널 | 버전 | 예 |
|---|---|---|
| `web`, `windows-stable` | `X.Y.Z` | `0.1.0` |
| `windows-dev` | `X.Y.Z-dev.<yyyymmddHHMM>.<커밋 7자>` | `0.1.0-dev.202612021530.a7d2df0` |
| `windows-admin` | `X.Y.Z-admin.<yyyymmddHHMM>.<커밋 7자>` | `0.1.0-admin.202612041530.a7d2df0` |

- 시각은 UTC 입니다. 분 단위라 같은 날 빌드도 순서가 정해지고, SemVer 선행 릴리스라 같은 `X.Y.Z` 보다 낮습니다.
- `--allow-dirty` 빌드는 끝에 `-dirty` 가 붙습니다. `windows-stable` 에는 올리지 않습니다.
- 릴리스는 `project.godot` 의 버전을 올리는 커밋과 태그 `client-vX.Y.Z` 로 표시합니다. `windows-stable` 빌드는
  그 태그가 HEAD 에 있어야 합니다. 웹은 태그가 없으면 경고만 합니다.

빌드 정보 파일: 스크립트가 내보내기 직전에 `godot/build_info.cfg`(gitignore)를 쓰고 내보낸 뒤 지웁니다.
프리셋의 `include_filter` 로 pck 에 들어갑니다. 클라이언트(`scripts/net/build_info.gd`)가 읽어 `client_info`
의 `client_version` 으로 보내고 기동 로그에 남깁니다. 파일이 없으면(편집기) `application/config/version` 과
채널 `dev` 입니다.

```
클라이언트 버전: 0.1.0-dev.202612021530.a7d2df0 (채널 windows-dev, build_info.cfg)
접속 대상: wss://mud.noizze.net/ws (production)
```

`version.json`(산출물 폴더):

```json
{
  "client_version": "0.1.0-dev.202612021530.a7d2df0",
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

아이콘(임시, noizze games 타이틀 스타일)은 `godot/resources/icon/` 에 있고 `scripts/build-icon.py` 로 다시 그립니다.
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

- 용도: 개발 중인 클라이언트를 owner 가 Windows 에서 받아 쓰는 채널입니다. 처음에는 owner 혼자 씁니다.
  테스터 배포는 공개 개발 서버를 두고 그 주소를 빌드에 넣은 뒤에 합니다(spec tasks 8.1).
- 접속 대상: 운영 서버(`wss://mud.noizze.net/ws`). 서비스 오픈 전에는 운영 서버를 개발 서버로 보고, 이 채널의
  빌드는 그곳에서 최종 e2e 시험을 하는 버전입니다(owner 지시 2026-12-02). 같은 PC 의 개발 서버
  (`ws://localhost:3000/ws`)에 붙으려면 명령줄에 `--profile=dev` 를 줍니다. 그 밖의 대상은 `client.cfg` 의
  `profile="custom"` 과 `host`, `port`, `secure` 로 바꿉니다(README.txt 4번).
- 내보내기: 상용과 같은 릴리스 템플릿입니다(owner 결정 2026-12-02). 창 제목에 `(DEBUG)` 가 붙지 않고 디버그 기능도
  빠집니다. 개발 빌드임은 `devbuild` 기능 태그와 `version.json` 의 채널로 압니다. 디버그 빌드가 필요하면 로컬에서
  `--debug` 를 씁니다.
- 편집기가 남긴 `client.cfg`(`flavour="dev"`, `profile="dev"`)는 개발 빌드가 따르지 않습니다. 빌드 종류가
  다르기 때문이며(`flavour="devbuild"`), 첫 실행에 운영 대상으로 덮어 씁니다. 명령줄 `--profile=` 은 그
  실행에만 쓰고 저장하지 않습니다.
- 언제 올리나: 수시. 확인하고 싶은 변경이 `dev-phase3` 에 머지된 뒤 그 커밋에서 빌드합니다. 점검과 무관합니다.
- 어떻게: 깨끗한 트리에서 `bash scripts/godot-build.sh --platform windows --channel dev --push`.
  버전은 4장의 dev 규칙으로 자동으로 정해집니다. `--allow-dirty` 빌드는 올리지 않는 것을 원칙으로 합니다.
- 접근: itch.io 페이지는 Restricted + 비밀번호입니다. 비밀번호는 암호 관리 도구에만 두고 저장소와 문서에 쓰지 않습니다.
- 서버 버전 게이트(서버 spec `client-version-gate`)가 켜진 개발 서버에서는, 새 dev 빌드를 올리면 서버가 최대
  60초 안에 새 최신을 알고 그때부터 옛 dev 빌드의 새 접속을 거부합니다(접속 중인 세션은 유지). 게이트는 아직
  구현 전이라 지금은 거부가 없습니다.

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
bash scripts/itch-push.sh build/windows-dev                                   # 확인만. 올리지 않음
ITCH_TARGET=noizzegame/karnas bash scripts/itch-push.sh build/windows-dev --push   # 업로드
```

- `--push` 가 없으면 체크섬 확인, 실행할 명령, 가능하면 `butler push-preview` 만 보입니다.
- `--push` 때 순서: 체크섬 확인 → itch 의 현재 최신 조회(`wharf/latest`, 응답할 때만) → `push-preview` →
  (`windows-stable` 은 확인 질문, `--yes` 로 생략) → `push` → 보관(8장).
- 올릴 버전이 itch 의 최신과 같거나 낮으면 경고합니다. 롤백 때는 의도한 것이므로 막지 않습니다.
- `--hidden` 은 새 채널의 첫 푸시에만 씁니다.
- `windows-stable` 은 점검 중(서버를 내린 뒤)에만 올립니다. 점검 전에 미리 올리지 않습니다.
- 처리 상태: `butler status <계정>/<게임>:<채널>`.
- 대상: `noizzegame/karnas`(https://noizzegame.itch.io/karnas, Restricted + 비밀번호).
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
4. 서버 로그에 `클라이언트 정보: version=<버전>, platform=windows` 가 남는다.

## 10. 롤백(Windows)

이전 릴리스의 보관 zip 을 풀어 그 폴더를 다시 올립니다. itch.io 의 최신은 마지막에 올린 빌드입니다.

```bash
unzip ~/karnas-client-releases/windows-stable/<이전 버전>/karnas-client-windows-stable-<이전 버전>.zip -d /tmp/rollback
bash scripts/itch-push.sh /tmp/rollback/karnas-client-windows-stable-<이전 버전> --push
```

서버 버전 게이트가 생긴 뒤에는 같은 점검에서 서버의 클라이언트 최신 값도 이전 값으로 되돌립니다. 판단은 owner 가 합니다.

## 11. 웹

웹은 아직 수동 업로드입니다(해시 파일 이름과 올리는 순서는 spec 2단계). `build/web/` 을 묶어 호스트의 `/play/`
로 옮기며 절차는 웹사이트 저장소의 `DEPLOYMENT.md` 를 따릅니다. 2026-12-01 배포 때 손으로 만든 `version.json`,
`licenses/`, `SHA256SUMS` 는 이제 빌드 스크립트가 만듭니다.

## 12. 릴리스 체크리스트(초안)

사전(영향 없음)
1. 작업 트리가 깨끗하고 검사가 통과한다.
2. `project.godot` 의 버전을 올리고 태그 `client-vX.Y.Z` 를 만든다.
3. `--platform web`, `--platform windows --channel stable` 로 빌드한다. `windows-stable` 은 올리지 않는다.

점검
4. 공지 → 서버 종료 → 서버 패치 준비(서버 쪽).
5. `bash scripts/itch-push.sh build/windows --push` 와 `butler status` 로 처리 완료 확인. 웹 파일 교체.
6. 서버 기동.

확인
7. 9장과 웹 확인. 문제가 있으면 owner 가 판단해 10장으로 롤백한다.
