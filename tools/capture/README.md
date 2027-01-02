# 화면 캡처 도구

로컬 서버·게이트웨이·Godot 클라이언트를 한 명령으로 띄우고, 장면 파일대로 조작해 화면을 찍은 뒤 정리한다.

```bash
python tools/capture/run.py --scenario tools/capture/scenarios/nell-ring.json --out <폴더>
python tools/capture/run.py --server origin/feat/x --scenario <파일> --out <폴더>      # 서버 브랜치·커밋
python tools/capture/run.py --server C:/path/to/server-worktree --scenario <파일> --out <폴더>
python tools/capture/run.py --scenario tools/capture/scenarios/nell-ring.json tools/capture/scenarios/journal.json --out <폴더>   # 서버 한 번에 여러 장면
```

| 인자 | 뜻 |
|---|---|
| `--scenario` | 장면 파일(JSON. PyYAML 이 있으면 `.yaml` 도). 여러 개를 주면 아래 "여러 장면" 대로 서버를 함께 쓰고 `<out>/<장면 이름>/` 에 찍는다 |
| `--out` | PNG 를 둘 폴더 |
| `--server` | 서버 작업 트리 폴더, 또는 커밋·브랜치(기본 `origin/mvp`). 커밋이면 `KARNAS_SERVER_REPO`(기본 `C:/Users/USER/src/karnas-server`)를 fetch 해 임시 worktree 로 풀고 끝나면 지운다 |
| `--python` | 서버 venv python. 기본은 서버 작업 트리 자신의 `.venv`, 없으면(임시 worktree 등) 캐시 venv |
| `--web` | 웹 서비스도 띄운다(장면에 `"web": true` 도 같다) |
| `--movie` | 영상으로도 남길 파일(`.avi` MJPEG+PCM, `.ogv` Theora+Vorbis, `.png` 그림 묶음+WAV). 아래 "녹화" |
| `--fps` | `--movie` 의 초당 프레임(기본 30) |
| `--keep` | 임시 폴더(local_up·게이트웨이·클라이언트 로그, 시험 DB)를 남긴다. 실패하면 늘 남긴다 |

하는 일

1. 서버 저장소의 `python -m scripts.harness.local_up --serve` 로 빈 포트·새 시험 DB·`KARNAS_ENV=test` 게임 서버를 띄운다.
   장면의 `setup` 은 `server_prep.py` 가 서버 기동 전에 DB 에 넣는다
2. 게이트웨이(`KARNAS_GATEWAY`, 기본 `C:/Users/USER/src/karnas-gateway` 의 dist)를 빈 포트로 띄운다
3. 이 작업 공간의 `godot/` 를 띄운다. 실행 동안만 `godot/override.cfg` 를 만들어 캡처 드라이버
   (`godot/tools/capture/capture_driver.gd`) autoload 와 실행마다 새 user:// 폴더를 지정한다. 접속 포트는 그 폴더의
   client.cfg(`--profile=custom`)에 적고, 언어는 장면의 `locale` 을 `--language=` 로 준다. 저장소 파일과 평소 사용자 설정은 바꾸지 않는다
4. 끝나면 자기가 띄운 프로세스만 끄고 override.cfg·user:// 폴더·worktree·임시 폴더를 지운다. 다른 로컬 서버는 건드리지 않는다

서버 venv: 다른 작업 공간이나 서버 메인 체크아웃의 `.venv` 는 빌리지 않는다. 서버 작업 트리에 `.venv` 가 없으면
`%LOCALAPPDATA%/karnas/capture-venv/<해시>` 를 쓴다. 해시는 `requirements.txt`·`requirements-dev.txt` 내용과 python 이고,
없으면 `scripts/dev/setup-worktree.sh` 와 같이 venv 를 만들고 두 파일을 설치한다(처음 한 번 약 45초). requirements 가
바뀌면 새 해시로 다시 만든다. 쓰지 않는 옛 해시 폴더는 지워도 된다.

`godot/override.cfg` 가 이미 있으면 시작하지 않는다(같은 작업 공간에서 캡처를 두 개 동시에 돌리지 않는다).
걸리는 시간은 서버 준비 약 12~18초에 장면 길이를 더한 정도다(예시 셋 27~65초).

### 여러 장면

`--scenario` 에 장면을 여러 개 주면 서버·게이트웨이를 한 번 띄워 장면을 차례로 돌린다. 장면마다 클라이언트와 user://
폴더는 새로 만든다. 서버를 함께 쓰는 묶음은 `time_of_day`·`web` 이 같은 장면들이고, 그 묶음의 `setup` 을 합쳐 서버 기동 전에
넣는다. 다음 장면은 혼자 새 서버를 쓴다.

- `"fresh_server": true` 인 장면. 앞 장면이 남긴 세계 상태(잡은 몬스터, 바닥에 떨어진 물건, 경매 등록 등)에 기대거나, 뒤
  장면의 세계를 바꾸는 장면에 단다. 지금은 바깥 세계에서 싸우거나 줍는 장면(작은 쥐 전투 등)에 달려 있다. 던전 안 전투는
  인스턴스라 달지 않았다
- `setup` 에 `monsters`·`spawn` 이 있는 장면(자동)
- 대화 입력칸에 이름을 넣는 장면(`input` 단계, 자동). 서버는 표시 이름이 겹치면 거절하는데 다른 장면의 계정이 이미 그 이름을 쓴다

한 묶음 안에서 계정 이름이 겹치면 시작하지 않는다. 한 장면이 실패해도 나머지를 돌리고, 끝에 실패한 장면을 적고 종료
코드 1 로 끝난다. 띄운 프로세스는 묶음이 끝날 때마다 끈다.

## 장면 파일

```json
{
  "locale": "ko",
  "settle": 1.0,
  "timeout": 300,
  "window": [1280, 720],
  "setup": {"accounts": [{"username": "capnell01", "password": "capnellpass01", "display_name": "반지손님",
                          "near_npc": "general_store_nell", "items": [{"template": "silver_coin", "quantity": 30}]}]},
  "steps": [{"login": {"username": "capnell01", "password": "capnellpass01"}}, {"talk": "Nell the Shopkeeper"},
            {"shot": "nell-shop"}]
}
```

- `locale`: 클라이언트를 띄울 언어(기본 `ko`). 로그인 전 화면부터 이 언어다
- `settle`: 단계 뒤 상태가 잠잠해질 때까지 기다리는 초(기본 1). 단계마다 `"settle"` 로 바꿀 수 있다
- `timeout`: 전체 제한 초. 단계마다 `"timeout"`(기본 30초)
- `time_of_day`: `day` 또는 `night` 면 서버 낮밤을 고정한다(local_up `--time-of-day`). 없으면 벽시계 낮밤
- `radius`: `cell` 이면 방 안 거리 규칙(자동 접근·걸음 눈치챔)을 켠 서버, `room` 이면 끈 서버(local_up `--radius`). 없으면 서버 설정 그대로
- `privacy`: `on` 이면 개인정보 보관 약관의 동의를 묻는 서버(local_up `--privacy`). 없으면 서버 설정 그대로

`setup.accounts[]`(서버 기동 전에 시험 DB 에 넣는다)

| 키 | 뜻 |
|---|---|
| `username`, `password`, `locale` | 계정(AuthService 로 만든다) |
| `display_name` | 표시 이름. 비우면 마르쿠스가 이름을 묻는다 |
| `room` 또는 `near_npc` | 시작 방 `[x, y]`, 또는 그 NPC(`monsters.npc_key`)가 있는 방 |
| `cell` | 방 안 로그인 칸 `[x, y]`(`players.last_cell_x/y`). 걸을 수 없거나 차 있으면 서버가 가까운 빈 칸에 둔다 |
| `look` | 외형(`player_looks`, 정한 캐릭터가 되어 만들기 화면이 뜨지 않는다). 빠진 키는 카탈로그 기본값 |
| `stats` | `{"strength": 3}` → `players.stat_strength` |
| `items` | `[{"template": "club"}, {"template": "silver_coin", "quantity": 30}]` 소지품에 넣는다. `properties` 로 개체 상태를 덮어쓴다(예 `{"quality": 4, "ench": 1, "k_ench": true}`), `"equipped": true` 면 입은 채로 시작한다(힘 요구를 채우지 못하면 서버가 벗긴다) |
| `quests` | `[{"id": "...", "status": "completed", "stage": "done", "rewards_granted": 1}]` |
| `flags` | `{"unlock.eol_stat_raise": "1"}` |
| `skills` | `{"weapon:club": [1, 25]}` 무기 숙련 [단계, 연습치](nethack-items 서버의 `player_skills`) |

`setup.checkpoints[]`: `{"account": "qa_den_ready", "checkpoint": "den_ready"}` 서버 저장소의 체크포인트(`qa/checkpoints/<id>.json`,
서버 item 182)로 qa 계정을 만들고 그 지점 상태(퀘스트·소지품·장비·스탯·HP·위치·외형)로 맞춘다. 비밀번호는 `qa-local-pass`.
체크포인트가 있는 서버(PR #161 이상)가 필요하다.

`setup.monsters[]`: `{"room": [x, y], "name": "Veteran Guard", "cell": [x, y], "roam": false}` 그 방에서 영어 이름이 같은

`setup.spawn[]`: `{"room": [x, y], "template": "template_square_guard", "cell": [x, y]}` 템플릿 그대로 몬스터 행을 그 방에 더한다(시험 DB 에 서 있는 곳이 없는 템플릿을 찍을 때). `properties.template_id` 가 채워진다. `"aggro": true` 면 템플릿의 감지 거리·리스폰 시간을 넣어 선공 몬스터로 세운다(기본은 선공 없음, 리스폰 0). `"pack": "<id>"`(우두머리 하나에 `"pack_leader": true`)면 몹 무리 표식을 단다(서버 PR 266 이상, 예: `scenarios/lair-packs.json`). 예: `scenarios/npc-templates-all.json`
몬스터·NPC 의 칸을 고정하고 `roam: false` 면 배회하지 않게 한다. 같은 이름이 여럿이면 `"nth": 1`(id 순 0부터)로 고르고,
`"properties": {"pose": "sit", "seat": "long_bench_1"}` 은 그 행 properties 에 덮어쓴다(자세 NPC, 예: `scenarios/npc-poses.json`).

`setup.layouts[]`: `{"room": [x, y], "layout": {...}}` 시험 DB 에서 그 방의 `rooms.layout` 을 바꾼다(`"text": {"ko", "en"}` 를 주면 방 글도)(새 사물 그림을 실제 방
화면에서 찍을 때). 이 장면은 혼자 새 서버를 쓴다. 예: `scenarios/prop-render.json`

`setup.objects[]`: `{"room": [x, y], "template": "common_well", "cell": [x, y]}` 고정 사물을 그 칸에 둔다. 같은 템플릿 행이 그 방에
있으면 칸만 바꾸고, 없으면 템플릿으로 행을 더한다. 템플릿 정의가 없는 사물은 `name`·`description`(`{"ko", "en"}`)을 준다.
이 장면도 혼자 새 서버를 쓴다

`steps[]`(이름은 한국어·영어 이름이나 id 를 모두 받는다. 엔티티 이름은 `"A|B"` 로 쓰면 방에 있는 첫 이름이다. 같은 이름이 여럿이면 `"초소 용병#2"` 처럼 id 순 몇째인지 붙인다)

| 단계 | 하는 일 |
|---|---|
| `{"register": {"username", "password", "email"?}}` | 로그인 화면 → 계정 만들기 → 만 14세 확인 칸을 켜고 가입 → 로그인 화면으로 돌아올 때까지. `email` 은 이메일 칸을 숨긴 동안 서버로 가지 않는다 |
| `{"login": {"username", "password"}}` | 로그인하고 첫 화면이 그려질 때까지(2초). `"show": 0.3` 으로 줄이면 뒤에 `{"wait_for": "baked"}` 를 둔다 |
| `{"move": "east"}` | 방 이동. 방이 바뀔 때까지 |
| `{"talk": "Brother Marcus"}`, `{"attack": "Small Rat"}` | 방의 엔티티에게 |
| `{"equip": "Club"}`, `{"unequip": "Club"}`, `{"use": "Health Potion"}` | 소지품 아이템 |
| `{"action": "<verb>", "target": "<이름 또는 id>", "params": {}}` | 그 밖의 행동 |
| `{"choose": 1}`, `{"buy": "Brass Ring"}`, `{"end_dialogue": true}` | 대화 선택지 번호, 상점 선택지(아이템 이름), 대화 끝내기 |
| `{"input": "하얀서리"}` | 대화 입력칸(이름 묻기 등)에 쓰고 확인 |
| `{"fill": "<노드 이름>", "text": "..."}`, `{"press": "<버튼 노드 이름>"}` | 보이는 입력칸·버튼 |
| `{"spin": "<SpinBox 노드 이름>", "value": 3}` | 보이는 수량 상자의 값을 바꾼다(바치기 모달의 `OfferQty_<종류>`) |
| `{"inventory": true}`, `{"select_slot": "ring"}`, `{"status": true}` | 인벤토리 모달 열기·닫기, 장착 칸 고르기(`{"select_slot": "", "item": "Club"}` 이면 소지품 격자의 그 아이템), 상태 화면 열기·닫기 |
| `{"wait": 2.0}` | 초 |
| `{"wait_for": "dialogue"}` | `dialogue`, `no_dialogue`, `dialogue_input`, `combat`, `combat_over`, `my_turn`, `baked`(화면의 3D 외형 굽기가 모두 끝나 0.6초 잠잠), `login`(로그인 화면이 보이고 연결된 지 1초) |
| `{"reconnect": true}` | 네트워크가 끊긴 것처럼 소켓만 닫는다. 연결이 스스로 다시 붙고 로그인 화면이 뜬다. 뒤에 `{"wait_for": "login"}`, `login` 을 둔다 |
| `{"locale": "en"}` | 언어만 바꾼다(같은 화면을 다른 언어로 찍을 때) |
| `{"wait_event": "combat.victory"}` | 직전 단계가 시작된 뒤 받은 이벤트 키가 이것으로 시작할 때까지(직전 단계 동안 이미 왔으면 바로 넘어간다) |
| `{"seek": "Small Rat", "path": ["south", "south"]}` | 경로를 한 칸씩 가며 그 엔티티가 보이면 멈춘다. 경로가 끝나면 그 방에서 기다린다 |
| `{"fight": "Small Rat"}` | 전투가 끝날 때까지 내 차례마다 공격. 그 적이 쓰러지면 살아 있는 다른 적을, 끝난 직후(2초 안) 다른 적이 덤비면 이어 싸운다 |
| `{"descend": "Crested Kobold Chieftain"}` | 던전 인스턴스에서 온 길이 아닌 출구로 방을 옮겨 그 우두머리가 있는 방까지 가고, 길을 막는 전투와 우두머리를 쓰러뜨려 `dungeon.cleared` 를 받고 2초 잠잠할 때까지(`capture_walk.gd`) |
| `{"advance": 1, "calm": 6}` | `descend` 와 같은 걷기로 던전 방을 n 개 더 들어가 전투 없이 `calm` 초(기본 1.5) 잠잠할 때까지(방마다 찍을 때). 고른 출구는 다음 `advance`·`{"descend": ..., "continue": true}` 로 이어진다 `"until_combat": true` 면 전투가 열리는 순간 멈춘다(싸우지 않는다. 방에 들어서자마자 열린 전투를 찍을 때) |
| `{"step_on": "Kobold Snare"}` | 이 방의 그 사물 칸으로 걸어 들어갔다가(올무가 발동한다) 처음 칸으로 돌아와 1초 잠잠할 때까지. 길을 막는 전투는 쓰러뜨린다 |
| `{"click": "Small Rat"}`, `{"click": "Small Rat", "double": true}`, `{"click": "...", "right": true}` | 아이소 화면의 그 엔티티를 마우스로 누른다(더블클릭, 우클릭). `"lift": 60` 이면 발에서 그만큼 위(화면 px)를 누른다(키 큰 사물 그림의 누름 영역) |
| `{"list_click": "Small Rat"}`, `{"list_click": "...", "double": true}` | 목록 패널의 그 행을 누른다(더블클릭) |
| `{"panel": true}` | 목록 패널을 열고 닫는다 |
| `{"verb": "examine"}` | 대상 팝오버의 그 동사 버튼을 누른다 |
| `{"key": "1"}` | 키를 한 번 눌렀다 뗀다(`1`, `Enter`, `Escape`, `Down`, `L` 등 `OS.find_keycode_from_string` 이름). 전투 화면 조작에 쓴다. `WheelDown`·`WheelUp` 은 대화 대사 칸 위의 마우스 휠, `DragUp`·`DragDown` 은 그 위의 터치 끌기다 |
| `{"key": "Pad:a"}`, `{"key": "Stick:0.894,0.447:5200"}` | 패드 버튼을 한 번 눌렀다 뗀다(a, b, x, y, lb, rb, back, start, up, down, left, right). `Stick:x,y:ms` 는 왼쪽 스틱을 화면 좌표(아래가 +y)로 ms 동안 기울였다가 놓는다. 스틱은 바로 다음 단계로 넘어가므로 뒤에 `wait` 를 둔다. 실행 기록에 `CAP pad <ms> sent`·`step`·`room` 줄이 남아 걸음 간격을 잴 수 있다. `Hold:start:1300` 은 버튼을 ms 동안 누르고 있기(`Hold:lt:2000`·`Hold:rt:2000` 은 트리거), `LT+B` 는 LT 를 누른 채 B, `PadTarget:Small Rat` 은 그 엔티티가 고른 대상이 될 때까지 RB, `PadFight:90` 은 전투가 끝날 때까지 내 차례마다 X·A, `PadFocus:Club` 은 열린 창에서 그 이름의 물건 칸(없으면 그 이름의 컨트롤, 예 `PadFocus:LogoutButton`)으로 포커스를 옮기고, `Pad:lt`·`Pad:rt` 는 트리거를 당겼다 놓고, `RStick:0.9:700` 은 오른쪽 스틱을 위아래(아래가 +)로 ms 동안 민다(모두 바로 넘어가므로 뒤에 `wait`·`wait_for` 를 둔다) |
| `{"fake": {"type": "approach", "seq": 1, "state": "started", "target": "Small Rat", "goal": [3, 4]}}` | 서버가 보낸 것처럼 프레임 하나를 디스패처에 넣는다. 아직 서버가 보내지 않는 메시지의 화면을 찍을 때만 쓴다. `target` 이 방 엔티티 이름이면 id 로 바꾼다. 프레임 안 어디든 `"@me"` 는 내 id, `"@Small Rat#2"` 는 그 이름의 방 엔티티 가운데 id 순 둘째의 id 다(가짜 `combat_state`, 예: `scenarios/combat-multi.json`) |
| `{"market": {"op": "tab", "tab": "sell"}}` | 경매장 창 조작(item 235). `op`: `watch`, `tab`, `select`, `press_key`, `code`(TOTP 비밀이 든 환경 변수 이름과 `offset`), `spin`, `mode`, `log`, `browser_stub`, `code_submit`, `buy_units`, `star`, `filter`. 자세한 표는 `godot/tools/capture/capture_market.gd`. 가짜 메시지는 쓰지 않고 단추를 눌러 서버에 보낸다. 인증 코드는 기록에 남지 않는다 |
| `{"point": <곳>}`, `{"tap": <곳>, "double": false, "right": false}` | 그린 마우스 커서(장면 `"cursor": true`)를 그곳으로 사람처럼 옮긴다. `tap` 은 멈칫한 뒤 진짜 마우스 입력으로 누른다. 곳은 엔티티 이름, `{"cell": [x, y]}`, `{"exit": "west"}`, `{"text": "글자"}`(그 글자인 단추), `{"choice": n}`(대화 선택지 화면 순번), `{"combatant": "작은 쥐"}`(전투 무대), `{"node": "노드 이름"}`, `{"xy": [x, y]}`. `"seconds"` 로 옮기는 시간 |
| `{"type": "글자", "into": "DialogueInput", "cps": 4}` | 입력칸에 글자를 하나씩 넣는다(초당 cps 자) |
| `{"wait_room": [x, y]}` | 방이 그 좌표가 될 때까지 |
| `{"fight_taps": "작은 쥐", "command": "공격"}` | 전투가 끝날 때까지 내 차례마다 명령 단추와 대상을 마우스로 누른다. `"last": "<이름>"` 은 다른 적이 모두 쓰러진 뒤에야 고른다 |
| `{"qa": "<일>", ...}` | 의뢰를 화면 조작만으로 진행하는 되풀이 일(`capture_quest.gd`). 아래 "의뢰 진행" |
| `{"shot": "파일 이름"}` | `<out>/<파일 이름>.png` |

### 녹화

```bash
python tools/capture/run.py --scenario <장면.json> --out <폴더> --movie <폴더>/take.avi --fps 15
```

Godot 편집기판의 `--write-movie <파일> --fixed-fps <fps>` 를 붙여 띄운다(Movie Maker, 프레임 단위 저장). 엔진은 프레임마다
1/fps 초를 흘리지만 서버는 실제 시계로 움직이므로, 드라이버(`capture_movie.gd`)가 프레임마다 실제 시계가 그 프레임 시각에 닿을
때까지 기다린다(`KARNAS_CAPTURE_REALTIME=0` 이면 기다리지 않는다). 그리는 쪽이 fps 보다 느리면 기다릴 수 없어 서버 쪽 움직임이
빨라 보인다. 0.5초 넘게 밀리면(로그인·굽기) 따라잡지 않고 그 시각부터 다시 맞춘다. 실행 기록의 `CAP movie rate` 가 실제 초당
프레임, `CAP movie step|swing video <영상 초> real <실제 초>` 가 내 걸음·공격 알림의 두 시각이다. 둘의 간격이 같으면 속도가 맞다.
그리는 속도가 fps 보다 넉넉한 값을 고른다(AMD 내장 그래픽 노트북에서 720p 가 녹화 중 초당 약 18 프레임이라 15 를 썼다).

장면의 `"cursor": true` 는 화살표 커서를 그리고(운영체제 커서는 영상에 찍히지 않는다) `point`·`tap`·`fight_taps` 가 그것을 움직인다.
`"cursor_start": [x, y]` 는 처음 자리다. 소리는 게임이 내는 것만 들어간다.

### 기다리기 규칙

고정 `wait` 는 그 시간만큼 늘 걸린다. 기다리는 까닭이 상태라면 조건으로 쓴다. 조건이 차면 바로 넘어가고, 늦으면 단계 `timeout` 까지 기다린다.

| 기다리는 까닭 | 쓰는 단계 |
|---|---|
| 로그인·외형 확정·장착·던전 입장과 나가기 뒤 화면이 다 그려지기 | `{"wait_for": "baked"}`(3D 외형 굽기가 끝나 0.6초 잠잠) |
| 서버가 보내는 알림·외침 | `{"wait_event": "<키 앞부분>"}` |
| 대화·전투·내 차례·로그인 화면 | `{"wait_for": "dialogue" \| "combat" \| "combat_over" \| "my_turn" \| "login"}` |

모든 단계는 끝난 뒤 `settle`(기본 1.0초) 동안 잠잠하기를 기다린다. 그 뒤에 같은 목적의 `wait` 를 또 두지 않는다.

조건이 없어 `wait` 로 둔 것(2026-12 기준 저장소 장면)

| 경우 | 까닭 |
|---|---|
| 전투 화면에 들어선 뒤, 내 차례가 된 뒤, 전투가 끝난 뒤의 1~4초(`combat-*`, `look*`, `equip-look`, `dungeon-art`, `dead-rat`, `ch1-pack`) | 차례 띠·승리 알림·부활 같은 연출이 끝나는 시점을 알리는 상태가 없다. `settle` 을 0.5 로 줄여 본 시험에서 전투 첫 사진이 띠가 바뀌는 중간에 찍혔다 |
| `combat-turn-timeout` 의 19초, `combat-turn-banner` 의 5초 | 차례 제한 시간이 흐르는 것 자체를 찍는다 |
| 확인 창·보상 패널을 열고 닫은 뒤(`dungeon-bar`, `dungeon-clear`, `dungeon-art`) | 창이 보이는지 보는 조건이 없다 |
| 기록 창 탭·언어를 바꾼 뒤(`journal-dialogue`) | 다시 그리기를 알리는 상태가 없다 |
| 도구 밖 봇을 기다리기(`look-create`, `look3d`, `combat-duo`) | 봇의 동작은 이 도구가 알 수 없다 |
첫 장 화면 묶음(서버 item 182 E): `scenarios/ch1-pack.json` 이 체크포인트 qa 계정 여섯으로 첫 장 갈림 장면 14장
(마르쿠스 첫 인사·이름 입력, 광장·인벤토리, 마지막 퀘스트 제안, 알바 돌상·바치기 모달, 제단지기 마무리, 고블린 전투·부활)을 찍는다(약 1.5분).
`python tools/capture/sheet.py <--out 폴더>` 가 그 폴더의 PNG 를 대조표 `sheet.png` 와 목록 `index.md` 로 묶는다.
대사 대본(한·영)은 서버 첫 장 하니스가 만든다(`KARNAS_TRANSCRIPT_DIR=<폴더> local_up --only chapter1`).

실패하면 그 화면을 `<out>/_fail-<단계 번호>.png` 로 남기고 실행 기록(`CAP` 줄: 단계(비밀번호는 가림), 받은 이벤트와 번역 문장)과 로그
폴더를 보여 준다. 예시: `scenarios/tutorial-first-fight.json`(가입 → 마르쿠스 이름 입력 → 첫 전투),
`scenarios/inventory-equip.json`(인벤토리 모달 장착), `scenarios/status-cosmetics.json`(상태 창의 치장 입기·바꾸기·벗기), `scenarios/nell-ring.json`(넬 상점 반지 사기),
`scenarios/look-tailor.json`(첫 로그인 외형 만들기 → 재단사 브리타에서 은화 내고 바꾸기),
`scenarios/look-create.json`(외형 만들기 → 방 → 장비 가림 → 무료 바꾸기 → 전투. 두 번째 계정 capluxb 는 도구 밖에서
외형을 정하고 방에 머물다가 내 감정 표현을 보면 작은 쥐를 공격하게 한다).
`scenarios/look3d.json`(외형 2단계 3D: 만들기 실시간 미리보기 → 방 여럿(굽기 그림) → 장비 가림 → 무료 바꾸기 → 전투.
계정 capl3b~f 다섯은 도구 밖 봇이 로그인해 무작위 외형을 정하고 방에 머물게 한다).
`scenarios/equip-look.json`(외형은 신체만, 옷은 입은 장비: 만들기 → 맨몸 누더기 방·초상·전투 → 리넨 상·하의를 입은 뒤
방·초상·전투. 서버는 equip-look 브랜치(`--server`)가 필요하다).
`scenarios/nethack-items.json`(클라이언트 8: 강화값만 다른 곤봉 묶음·강화 모름 정보 줄·짐 단계 → 전투 굴림 내역 줄 →
상태 화면 무기 숙련. 서버는 nethack-items 브랜치(`--server`)가 필요하다).
`scenarios/nethack-skill-absorb.json`(교회 성소에서 무기 숙련 줄·흡수 버튼 → 곤봉 숙련 흡수 → EoL 부족 거절, 한·영.
서버는 nethack-items 60d4d76 이상).
`scenarios/combat-rejoin.json`(전투 중 재접속 복귀: 평소 전투 시작과 복귀 직후 전투 화면을 같은 조건(내 차례)에서 찍어 흐린 방 배경을 비교, item 169).
`scenarios/dungeon-offer.json`(코볼드 굴 C2: 알바의 돌상 팝오버 → 재물 바치기 모달 → 수량 → 확인 → 바치고 입장)과
`scenarios/dungeon-offer-empty.json`(바칠 것이 없을 때 안내 → 장착을 풀면 목록에 선다),
`scenarios/dungeon-bar.json`(코볼드 굴 C3: 입장 뒤 던전 표시줄과 미니맵 숨김 → 새벽빛 기둥 팝오버 → 나가기 확인 창 →
돌상 앞, 서버 S4 e76f24a 이상),
`scenarios/dungeon-clear.json`(코볼드 굴 C4: 입장 중앙 알림 → 다섯 방을 걸어 우두머리 처치 → 보상 패널 → 표시줄 "돌상 앞으로" →
우두머리 방 새벽빛 기둥으로 나가기 → 다시 바치고 끊었다 이어 하기 → 나가기 확인 → 포기 실패 문구, 서버 S5 e7d8f44 이상).
넷 다 서버 작업 트리의
`configs/dungeon.json` `enabled` 를 로컬에서만 `on` 으로 바꿔 `--server <그 폴더>` 로 준다(커밋하지 않는다).
`scenarios/dungeon-art.json`(코볼드 굴 C5 그림: 알바 돌상 → 입구 방 새벽빛 기둥 → 방마다 찍기 → 올무를 밟고 돌아와 풀린 올무 →
코볼드 전투 화면 → 우두머리 방 → 보상 패널 아이콘 → 우두머리 방 새벽빛 기둥)과 `scenarios/cave-before-after.json`(첫 장 동굴 (8,-3),
돌상 방, 코볼드 굴 입구 방을 C5 전·후 클라이언트에서 같은 장면으로). 둘 다 서버 작업 트리의 dungeon `enabled` 를 로컬에서만 on 으로,
`scripts/kobold_den/plan.json` 의 돌상 장식 `prop/stone_pillar_s` 를 `prop/alva_table` 로 바꿔 `--server` 로 준다(커밋하지 않는다).
`scenarios/prop-scale.json`(방 사물 크기 비율 전·후 비교, item 176: 교회 마당 (2,0)·소탕대 집결지 (-1,2)·(-9,4)·넬 상점·코볼드 굴
첫 방을 다시 접속하며 낮으로 찍는다. 코볼드 굴 때문에 dungeon `enabled` 를 로컬에서만 on 으로 바꾼 서버 작업 트리를 `--server` 로 준다).
`scenarios/body-skills.json`(체형 스킬 K1, item 179: 튜토리얼 전 만들기 화면 체형 안내(확정 전, 한·영) → 상태 화면 잠정 힘 보정·일반 스킬 →
무료 바꾸기 체형 탭 → 튜토리얼을 마친 계정(로그인 소급 확정)의 상태 화면 → 재단사 체형 탭 타고난 몸(한·영). 서버는 karnas-server PR #158 이상).
`scenarios/dead-rat.json`(죽은 쥐, item 184: 소지품 죽은 쥐 아이콘 → 폐허 넝마주이 교환 대화 → 근처 방을 돌며 작은 쥐를 잡아
바닥에 남은 죽은 쥐 → 골라 이름표 → 줍기 → 소지품. 서버는 1242d9c 이상).
`scenarios/signup-age.json`(가입 화면의 만 14세 이상 확인 칸: 꺼진 채 누른 까닭(한·영) → 키보드·패드·마우스로 켜기 → 가입 → 로그인).
`scenarios/privacy-consent.json`(개인정보 보관 약관의 동의 칸: 가입에서 켜지 않고 누른 까닭 → 켜고 가입 → 이미 있는 계정의 로그인에서 묻기 →
자동 로그인에서 다시 묻기 → 켜고 들어가기, 한·영). 휴대폰 크기는 `privacy-consent-phone.json`, 패드는 `privacy-consent-pad.json`.
셋 다 item 316 의 서버가 필요하다.
`scenarios/combat-turn-timeout.json`(차례 제한 시간: 내 차례 남은 시간 칩 → 10초 이하 붉은 칩 → 30초 뒤 넘김 안내 줄 →
다음 내 차례의 새 30초, item 170. 서버는 5b53b97 이상).

이 도구는 클라이언트 하나만 띄운다. 2인 전투 장면 `scenarios/combat-duo.json` 은 두 번째 계정(capduob)을 도구 밖에서
움직여야 한다. 실행 출력의 `(게임 <포트>)` 로 같은 로컬 서버에 서버 저장소 하니스 클라이언트(`scripts/harness/client.py`)를
붙여 로그인하고, 작은 쥐를 공격한 뒤 자기 차례마다 공격하게 한다. 이 저장소에는 그 봇을 두지 않는다.

서버 없이 방 레이아웃만 찍는 도구는 `godot/tools/room_capture` 다. 랜딩페이지 그림은 이 도구를 쓰는
`tools/landing-shots/` 로 만든다(봇·낮밤 고정·언어 전환·자르기까지 한 명령).

## 의뢰 진행(`qa` 단계)

메시지를 바로 보내지 않고 그린 마우스와 키 입력으로만 진행한다. `"cursor": true` 와 장면의 `graph`(방 그래프
`{"x,y": {"north": [x, y]}}`)가 필요하다. 한 일은 실행 기록에 `CAP qa <영상 초> (<방>) <한 일>` 로 남는다.

| 일 | 매개변수 | 하는 것 |
|---|---|---|
| `note` | `text` | 기록만 남긴다 |
| `keys` | `text`, `cps` | 초점이 있는 입력칸에 한 글자씩 친다 |
| `goto` | `to`, `avoid` | 출구 단추로 그 방까지 걷는다. 싸움이 나면 싸우고 기력이 떨어지면 쉰다 |
| `talk` | `name` | NPC 를 눌러 말을 걸고 대사를 읽을 만큼 멈춘다 |
| `pick` | `choice`, `optional` | 글 키가 정규식과 맞는 선택지를 누른다. `optional` 이면 없을 때 넘어간다 |
| `answer` | `text` | 대화 입력칸에 쳐서 보낸다 |
| `bye` | | 대화를 끝낸다 |
| `equip` | `template` | 템플릿 접두어가 맞는 소지품을 모두 장착한다 |
| `hunt` | `name`, `item`, `label`, `count`, `rooms` | 방을 돌며 사냥해 물건을 그 수만큼 모은다. HP 가 70% 아래면 90% 까지 쉰다 |
| `rest` | `hp` | HP 가 그 비율이 될 때까지 쉰다 |
| `absorb` | `order` | 상태 창에서 능력치 순서대로 정수를 흡수한다 |
| `status` | | 위치·HP·능력치·소지품을 기록에만 남긴다 |
| `loot_hunt` | `name`, `item`, `label`, `count`, `rooms` | 사냥하고 시체를 [열기] 로 열어 그 물건을 꺼내 모은다 |
| `den` | `keep`, `boss` | 돌상에 재물을 바치고 굴을 지나 우두머리를 쓰러뜨린 뒤 나온다. 우두머리 방에서는 문 안쪽에 서서 걸어오는 부하부터 치고 우두머리를 마지막에 친다. 쓰러지면 시체에서 되찾아 다시 하고, 세 번째면 실패로 멈춘다. `keep` 은 마지막에야 바칠 템플릿 |

방이 어두우면(`capture_sight.gd`) 사람처럼 한다. `goto`·`talk`·`hunt`·`loot_hunt`·`den` 은 소지품에 횃불이 있으면 [횃불 켜기] 로 켜고, 불빛에 들어와
보이는 엔티티만 누르며, 찾는 것이 보이지 않으면 방 안을 걸어 다닌다. 낮밤이 바뀐 때, 몹이 걸어온 때, 횃불이 켜지고 꺼진 때도
실행 기록에 남는다.
