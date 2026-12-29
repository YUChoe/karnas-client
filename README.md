# The Karnas Chronicles: Divided Dominion — Godot 클라이언트

MUD 서버 `karnas-server` 에 붙는 게임 클라이언트입니다. Godot 4.7.1
로 만들었고 Windows 실행 파일과 웹(wasm)으로 내보냅니다.

서버에 직접 붙지 않습니다. WebSocket 게이트웨이를 거칩니다. 게이트웨이와 랜딩
사이트는 별도 저장소인 `karnas-gateway` 에 있습니다.

```
Godot 클라이언트 ──wss──▶ nginx ──▶ 게이트웨이 :3000 ──TCP──▶ MUD 서버 :4000
```

## 요구 사항

- Godot 4.7.1 (`C:\Users\USER\Documents\Godot_v4.7.1-stable_win64`)
- Python 3.10 이상 (계약 대조 스크립트)
- 내보내려면 같은 버전의 내보내기 템플릿

Node 는 필요하지 않습니다. 스크립트를 직접 부릅니다.

## 검사와 테스트

```bash
bash scripts/godot-check.sh              # 스크립트별 파스와 타입 (73개)
bash scripts/godot-test.sh               # 단위 테스트 (224건)
python scripts/check-contract-coverage.py <서버 저장소 경로>  # 계약·서버 번역 키 대조
```

빠른 시험은 위 셋을 한 명령으로 돌리고 단계별 결과·시간과 실패 줄만 찍습니다. 하나라도 실패하면
종료 코드 1, 서버 저장소 경로가 없으면 2 입니다. 전체 출력은 마지막 줄의 로그 디렉터리에 남습니다.

```bash
bash scripts/check.sh <서버 저장소 경로>   # 또는 SERVER_REPO 환경 변수. 이 PC 에서 약 46초
bash scripts/check.sh --no-contract        # 계약 대조 없이
```

GitHub Actions(`.github/workflows/check.yml`)가 base 가 `mvp` 인 PR 마다 Linux 용 Godot 4.7.1 로
`scripts/check.sh --no-contract` 를 돌립니다. 계약 대조는 비공개 서버 저장소를 읽어야 해서 Actions 에서
돌리지 않으므로, 서버 계약이나 번역 키에 닿는 PR 은 로컬에서 서버 경로를 주어 돌립니다.

`godot/addons/godot_mcp` 는 저장소에 없습니다. 자동 로드 `MCPGameBridge` 는 저장소의
`scripts/dev/mcp_bridge_loader.gd` 를 가리키며, 편집기에서 띄운 실행에서 애드온이 있을 때만
브리지를 붙입니다. 내보내기는 `addons/*` 를 빼므로 배포 빌드에는 들어가지 않습니다.

`check-contract-coverage.py` 는 서버 저장소 경로를 인자로 받습니다. 인자가 없으면
`SERVER_REPO`, 그것도 없으면 형제 디렉터리 `karnas-server` 를 봅니다. 대조하는
서버 브랜치(보통 `dev-phase3`)를 체크아웃한 사본을 주십시오.

다음을 대조합니다.

- 계약 문서(`docs/protocol/`)의 메시지 타입과 `protocol.gd`
- 서버와 클라이언트의 감정 표현·빠른 대화 목록
- 서버 `src/` 의 Python 코드가 보내는 번역 키와 `godot/resources/translations/`

번역 키는 서버 코드를 AST 로 읽어 뽑습니다. `message_key=`·`key=` 인자,
`{"key": ...}` 값, `*_KEY` 상수에 놓인 문자열과, 첫 마디가 번역 파일의
이름공간(`combat.`, `obj.` 등)인 문자열을 키로 봅니다. f-string 은
`emote.*.self` 같은 패턴으로 보이며 번역 키 하나 이상과 맞으면 통과입니다.
번역이 필요 없는 키나 패턴은 `scripts/server-key-allowlist.txt` 에 적습니다.
변수로 넘기는 키(`shown.get("key")` 등)와 Lua·데이터 파일의 키는 보지 않습니다.

서버 저장소는 비공개입니다. 서버 코드나 거기서 뽑은 키 목록을 이 저장소에
커밋하지 않습니다. 검사는 실행할 때마다 로컬 사본을 읽습니다.

## 내보내기

```bash
export GODOT_BIN=".../Godot_v4.7.1-stable_win64_console.exe"   # 또는 PATH 의 godot
bash scripts/godot-build.sh --platform windows --channel dev     # build/windows-dev/
bash scripts/godot-build.sh --platform windows --channel stable  # build/windows/
bash scripts/godot-build.sh --platform web                       # build/web/
bash scripts/godot-build.sh --pack-only                          # 템플릿 없이 리소스 묶음만 확인
```

채널(`windows-dev`, `windows-stable`, `web`), 버전 규칙, 산출물 구성, itch.io 업로드
(`scripts/itch-push.sh`), 보관과 롤백은 [DEPLOYMENT.md](DEPLOYMENT.md) 에 있습니다. 기존 인자
(`--dev`, `--web`, `--debug`, `--pack-only`, 인자 없음)도 로컬 빌드로 그대로 동작합니다.

개발 빌드(`windows-dev`)는 내보내기 프리셋의 `custom_features` 가 `devbuild` 라 클라이언트가
자신을 개발 빌드로 압니다. 로컬 시험용이고 itch.io 에 올리지 않습니다(owner e2e 는 웹 `/play/` 와
`windows-stable`). 기본 대상은 `wss://mud.noizze.net/ws` 이고, 로컬 개발 서버에 붙으려면
`--profile=dev` 를 줍니다. 상용과 같이 릴리스로 내보내므로 창 제목에 `(DEBUG)` 가 없습니다. 콘솔 창은 없고 로그는
`%APPDATA%\Godot\app_userdata\The Karnas Chronicles\logs\godot.log` 에 남습니다.

클라이언트에는 관리 기능이 없습니다. 관리는 웹 관리 화면(karnas.noizze.net/admin/)에서 합니다(item 99).

내보내기 템플릿은 엔진 배포물에 없습니다. 편집기의 `편집기 > 내보내기 템플릿
관리 > 다운로드` 로 받거나 `Godot_v4.7.1-stable_export_templates.tpz` 를
`%APPDATA%/Godot/export_templates/4.7.1.stable/` 에 풉니다. 없거나 엔진과 버전이 다르면
빌드 스크립트가 그 경로를 알려 주고 멈춥니다.

`export_presets.cfg` 는 저장소에 있습니다. 서명 자격 정보를 담지 않습니다.

## 접속 대상

`user://client.cfg` 의 `[network] profile` 이 정합니다.

| 프로파일 | 주소 | 기본으로 쓰이는 때 |
|---|---|---|
| `dev` | `ws://localhost:3000/ws` | 편집기 실행 |
| `production` | `wss://mud.noizze.net/ws` | 개발 빌드, 상용 빌드, 웹 빌드 |
| `custom` | `host`·`port`·`secure` 를 파일에서 읽는다 | 그 밖의 대상 |

우선순위는 명령줄 > `client.cfg` > 위 기본값입니다. `client.cfg` 는 그것을 쓴 빌드와
지금 빌드의 종류(`flavour`: 편집기 `dev`, 개발 빌드 `devbuild`, 상용 `production`, 웹 `web`)가
같을 때만 따릅니다. 명령줄로 고른 프로파일은 그 실행에만 쓰고 저장하지 않습니다.

```bash
"build/windows/The Karnas Chronicles.exe" --profile=dev
godot --path godot -- --profile=production
```

편집기로 한 번 돌린 기계에는 `profile="dev"` 가 적힌 `client.cfg` 가 남지만 종류가 달라
개발 빌드와 상용 빌드는 따르지 않습니다.
Windows 에서 그 파일은 `%APPDATA%/Godot/app_userdata/The Karnas
Chronicles/client.cfg` 입니다. 옛 이름(Echoes of the Fallen Age) 폴더에 설정이
있으면 첫 실행 때 새 폴더로 복사해 옵니다.

접속이 되지 않으면 그 파일과 기동 로그의 `접속 대상:` 줄을 먼저 봅니다.

도메인이나 포트를 바꾸려면 `godot/scripts/net/client_config.gd` 의 `PROFILES`
를 고칩니다. `godot/tests/cases/test_client_config.gd` 가 그 값을 검증하므로
함께 고쳐야 합니다.

## 화면 언어

영어로 뜹니다. 운영체제 언어나 전에 저장된 값은 보지 않습니다. 한국어는 실행 옵션으로만 쓰며 그 실행에만
적용되고 저장하지 않습니다. 모르는 언어를 주면 경고를 남기고 영어로 뜹니다.

```bash
"build/windows/The Karnas Chronicles.exe" --language=ko   # --language ko 도 됩니다
godot --path godot -- --language=ko
```

웹은 주소 뒤에 `?language=ko` 를 붙입니다.

`--language ko` 는 Godot 엔진의 옵션이기도 해서 엔진이 먼저 가져가고, 클라이언트는 엔진 locale 로 그 값을
압니다. `project.godot` 의 `internationalization/locale/test="en"` 이 옵션 없는 실행의 엔진 locale 을 `en` 으로
고정하므로 지우지 않습니다. 값 없이 `--language` 만 주면 엔진이 실행을 멈춥니다.

## 웹 배포

`build/web/` 을 게이트웨이 저장소가 관리하는 nginx 의 `/play/` 로 복사합니다.

```bash
sudo cp build/web/* /var/www/mud/play/
```

웹 빌드가 스레드를 쓰면 `SharedArrayBuffer` 가 필요하고, 그러면 교차 출처 격리
헤더(`Cross-Origin-Opener-Policy`, `Cross-Origin-Embedder-Policy`)가 없는 곳에서
로더가 멈춥니다. `wasm` 형식도 맞아야 합니다. 두 가지 모두 게이트웨이 저장소의
`nginx.conf` 가 처리합니다.

4.3 부터 스레드 없는 변형이 있습니다. 그것으로 내보내면 위 헤더가 필요 없어집니다.
엔진을 4.7 로 올렸으므로 선택할 수 있게 됐고, 내보내기 템플릿을 받은 뒤에 정합니다.

## 개발 도구

`godot/tools/` 는 개발용이며 게임 빌드에 넣지 않습니다(`exclude_filter`).

대화 도구는 NPC 대사를 편집해 서버의 Lua 와 서버 콘텐츠 루트의 대사 묶음 원본을
함께 만듭니다. NPC 대사 문장은 이 저장소와 실행 파일에 두지 않고, 접속할 때 서버
대사 묶음으로 내려받습니다(content-download). 편집기에서
`tools/dialogue/dialogue_tool.tscn` 을 열어 실행합니다. 내보낸 .pck 에 대사가 없는지는
`scripts/check-pck-dialogue.py <산출물 폴더>` 로 봅니다(`SERVER_REPO` 를 주면 문장까지 대조).
자세한 것은 [docs/dialogue-tool.md](docs/dialogue-tool.md) 를 보십시오.

NPC 그림은 godot/resources/looks/npc_looks.json(역할 묶음과 NPC 별 외형)을 굽기 도구가 읽어 godot/assets/npc_sheets/ 에 미리\n구워 둡니다. 새 NPC 는 데이터에 한 줄을 더하고 ash scripts/dev/bake-npc.sh 를 돌립니다(창이 뜹니다).\n자세한 것은 [docs/npc-art.md](docs/npc-art.md) 를 보십시오.\n\n## 랜딩 스크린샷 다시 만들기

랜딩페이지 게임 화면 13장(한·영)은 명령 하나로 다시 만듭니다. 장면(방, 칸, 외형·장비, 봇, 낮밤, 열 화면, 자르기,
출력 파일)은 `tools/landing-shots/scenes.json` 에 선언하고, 같은 화면에서 언어만 바꿔 ko·en 을 찍습니다.

```bash
python tools/landing-shots/shots.py --site C:/path/to/karnas-website              # 전부
python tools/landing-shots/shots.py --site C:/path/to/karnas-website --only combat  # 장면 하나
```

웹사이트 체크아웃의 `public/img/` 에 같은 이름으로 쓰고 바뀐 파일 목록과 전후 대조표(`compare.png`)를 남깁니다.
PR·운영 반영은 하지 않습니다. 빌드 캐시가 있으면 전체 약 2분, 장면 하나 약 40초입니다. 장면 추가 방법과 측정은
[tools/landing-shots/README.md](tools/landing-shots/README.md) 를 보십시오.

## 구조

```
├── godot/
│   ├── scenes/         화면. boot 가 조립 지점이다
│   ├── scripts/
│   │   ├── net/        연결, 디스패처, 액션 송신, 접속 설정
│   │   ├── state/      상태 저장소
│   │   ├── rules/      액션 규칙과 거절 처리
│   │   └── i18n/       번역
│   ├── resources/translations/   번역 파일
│   ├── tools/          개발 도구. 빌드에 들어가지 않는다
│   └── tests/          러너와 케이스
└── scripts/            검사, 테스트, 내보내기
```

## 계약

프로토콜 계약은 서버 저장소의 `docs/protocol/` 이 유일한 기준입니다. 세
저장소가 그것을 기준으로 삼습니다. 계약이 바뀌면
`godot/scripts/net/protocol.gd` 를 먼저 고칩니다.

## 기획 문서

클라이언트 spec(요구사항, 설계, 작업 목록)은 기획 위키 저장소에 있습니다.

- 위키: https://github.com/YUChoe/karnas-codex (비공개)
- 클라이언트 spec: `pages/spec/client/<spec 이름>/`, 캡처 이미지: `pages/_attachments/`

## 저장소

| 저장소 | 내용 |
|---|---|
| `karnas-server` | MUD 서버. 프로토콜 계약 |
| `karnas-gateway` | WebSocket 게이트웨이, 랜딩, nginx 설정, 배포 |
| 이 저장소 | Godot 클라이언트 |

2026-08-18 에 게이트웨이가 이 저장소에서 갈라져 나갔습니다. 그 이전 이력은 여기
남아 있습니다.
