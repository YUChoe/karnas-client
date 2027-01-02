# 랜딩 스크린샷 도구

랜딩페이지(karnas.noizze.net) 게임 화면 12장(영어)을 명령 하나로 다시 만들어 웹사이트 체크아웃의 `public/img/` 에 쓴다.
사람 입력 없이 끝나며, PR·운영 반영은 하지 않는다.

```bash
python tools/landing-shots/shots.py --site C:/path/to/karnas-website             # 웹사이트 그림 전부
python tools/landing-shots/shots.py --site C:/path/to/karnas-website --only church  # 장면 하나(여럿은 공백·쉼표로)
```

| 인자 | 뜻 |
|---|---|
| `--site` | 웹사이트 체크아웃. `public/img/` 의 같은 이름 파일을 덮어쓴다 |
| `--only` | 이 장면만(`scenes.json` 의 `name`). 없으면 `outputs` 가 있는 장면 모두 |
| `--client` | 클라이언트 커밋·브랜치(기본 `origin/mvp`) 또는 저장소 폴더(`.` 이면 이 작업 공간) |
| `--server` | 서버 커밋·브랜치(기본 `origin/mvp`) 또는 서버 작업 트리 폴더 |
| `--out` | 캡처 원본(`raw/`), 대조표(`compare.png`), 보고(`report.txt`), 실패 로그(`logs/`). 기본 `%LOCALAPPDATA%/karnas/landing-shots/runs/<시각>` |
| `--attempts` | 장면마다 시도 횟수(기본 2) |

끝나면 쓴 파일 수, 바뀐 파일 목록, 실패한 장면(`FAIL <장면>: <이유>` 한 줄), 단계별 시간, 대조표 경로를 찍고
`report.txt` 에도 남긴다. 실패한 장면이 있으면 종료 코드 1 이고 나머지 장면의 그림은 그대로 쓴다.

## 하는 일

1. 클라이언트: 커밋별로 `godot/` 를 `git archive` 로 풀고 `--import` 를 한 번 돌린 폴더를 캐시에 둔다(약 25초).
   같은 커밋이면 다시 하지 않는다. 캡처 드라이버는 늘 이 작업 공간의 `godot/tools/capture/capture_driver.gd` 를 붙인다
2. 서버: 커밋별 git worktree 를 캐시에 두고 다시 쓴다. venv 는 `tools/capture/run.py` 의 requirements 해시별 캐시
3. 고른 장면 전부의 계정·이름·외형·스탯·소지품·칸과 몬스터 칸 고정을 시험 DB 에 한 번에 넣고(`tools/capture/server_prep.py`)
   `local_up --serve --time-of-day <낮밤>` 과 게이트웨이를 띄운다. 낮밤이 같은 장면끼리 이어 찍고 낮밤이 바뀔 때만 다시 띄운다
4. 장면마다 봇(`bot.py`, 서버 하니스 클라이언트)을 붙이고 Godot 클라이언트를 띄운다. 드라이버가 로그인 → 장착 → 장면 단계 →
   굽기 대기(`wait_for: baked`) → 캡처. 장면의 `locales` 가 둘 이상이면 언어만 바꿔 더 찍는다
5. 장면이 안 서거나 서버가 내려가면 서버를 새 DB 로 다시 띄워 그 장면만 다시 한다. 끝내 안 되면 한 줄로 남기고 다음 장면으로
6. `crop` 의 자리로 자르고(1280x720 기준) webp quality 82(method 6), og 는 jpg quality 88 로 쓴다.
   바이트가 같으면 쓰지 않는다. 전후 대조표 `compare.png` 를 만든다

캐시: `%LOCALAPPDATA%/karnas/landing-shots/{client,server}/<커밋 12자>` 를 종류마다 최근 3개만 남긴다.
서버 캐시는 서버 저장소(`KARNAS_SERVER_REPO`)의 worktree 이므로 지울 때는 `git worktree remove` 를 쓴다.

필요한 것: `tools/capture/README.md` 와 같다(Godot `GODOT_BIN`, 서버 저장소 `KARNAS_SERVER_REPO`, 게이트웨이 dist
`KARNAS_GATEWAY`, Pillow). 낮밤 고정은 서버 local_up 의 `--time-of-day`(서버 PR) 가 필요하다. 없는 서버 커밋이면
경고 한 줄을 남기고 벽시계 낮밤으로 찍는다.

로컬(127.0.0.1)만 쓴다. 계정 비밀번호는 실행마다 새로 만들고 임시 폴더에만 두며 실행 기록에는 가린다.
임시 폴더(`%TEMP%/karnas-landing-*`, local_up 의 `karnas-local-up-*`, 클라이언트 user:// 폴더)는 끝날 때 지운다.

## 걸리는 시간

2027-01-02 측정(장면 5개, 그림 12장, 빌드 캐시 없음, 저장소 시험을 함께 돌리는 중): 227초. 빌드 캐시가 있으면 클라이언트
준비 52초와 서버 준비 5초가 빠진다.

내역: 서버 기동 42초(낮)와 29초(밤), 장면 church 17초, dungeon 19초, v21-den 35초, v21-owin 12초, square 14초, 자르기·변환
3초. 서버 venv 는 requirements 가 바뀌었을 때만 다시 만든다(약 45초).

같은 입력으로 두 번 돌리면 dialogue 는 자른 영역의 화소가 같다. v21-den·dungeon 은 서버 주사위(전투 기록
문장, 라운드 수)와 동작 프레임이, 나머지는 서 있는 동작 프레임이 다르다.

## 장면 추가

`scenes.json` 에 장면을 하나 더하고 `outputs` 에 출력 파일을 적는다. 웹사이트 `index.html`·`text.js` 의 그림 경로와
alt 는 이 도구가 바꾸지 않는다.

```json
{
 "name": "market",
 "description": "설명",
 "time_of_day": "night",
 "player": {"name": "Eileen", "room": [0, 0], "cell": [3, 3], "look": "eileen",
            "stats": {"strength": 4}, "items": [{"template": "club"}], "equip": ["Club"]},
 "others": [{"name": "Serin", "room": [0, 0], "cell": [4, 3], "look": "serin"}],
 "monsters": [{"room": [0, 0], "name": "Veteran Guard", "cell": [2, 4], "roam": false}],
 "steps": [{"wait": 1.0}, {"shot": "market"}],
 "outputs": [{"shot": "market", "crop": "iso", "file": {"en": "market.webp"}}]
}
```

| 키 | 뜻 |
|---|---|
| `time_of_day` | `day`·`night`. 없으면 파일 맨 위 값 |
| `locales` | 이 장면만 찍을 언어(예 `["ko", "en"]`). 없으면 파일 맨 위 값 |
| `player` | 클라이언트로 찍는 캐릭터. `name`(두 언어 같은 표시 이름), `username`(계정 이름. 없으면 `lshot<장면>u<번호>`. 상태 창처럼 계정 이름이 보이는 장면에 쓴다), `room` 또는 `near_npc`, `cell`(방 안 칸, 걸을 수 없거나 차 있으면 가까운 빈 칸), `look`(맨 위 `looks` 의 이름 또는 외형 객체), `outfit`(맨 위 `outfits` 의 이름. 입은 채로 시작해 장착 문장이 기록에 남지 않는다. 힘 요구만큼 `stats` 를 준다), `stats`, `items`(`"equipped": true` 면 입은 채로), `equip`(로그인 뒤 장착할 아이템 영어 이름) |
| `others` | 봇. `player` 와 같은 키에 `mode`: `idle`(머문다) 또는 `fight`(`target` 몬스터를 먼저 공격해 전투를 연다. 그 id 가 `steps` 의 `@TARGET@` 에 들어간다) |
| `monsters` | 그 방에서 영어 이름이 같은 몬스터·NPC 의 칸 고정, `roam: false` 면 배회하지 않음 |
| `steps` | 캡처 드라이버 단계(`tools/capture/README.md`). `{"shot": "x"}` 는 언어마다 `x-ko.png`·`x-en.png` 로 늘어난다 |
| `outputs` | `shot` 이름, `crop`(맨 위 `crops` 의 이름, 또는 대화 창의 칸 `dialogue`, `dialogue-speech`, `dialogue-replies`), `file`(언어 → 출력 파일 이름. 확장자로 webp·jpg) |

방 안 칸은 아이소 화면에서 `x` 가 오른쪽 아래, `y` 가 오른쪽 위로 한 칸씩 간다(한 칸 = 화면 48·24 화소).
장면 하나를 고칠 때는 `--only <장면>` 으로 돌려 `compare.png` 를 본다.

## 지금 장면

게임이 영어로 나오므로 영어 화면만 찍는다. 이름과 자리는 웹사이트 저장소 README 의 "게임 화면 그림" 표와 같다.

| 장면 | 출력(`crop`) |
|---|---|
| `church` 교회와 사제 대화(낮) | `story-church.webp`(`iso`), `talk-priest.webp`(`dialogue`), `talk-priest-m.webp`(`dialogue-speech`), `talk-replies-m.webp`(`dialogue-replies`) |
| `square` 요새 광장, 경비대장 옆 플레이어 넷(봇 셋, 밤). 기록은 전체 탭 | `hero-square.webp`(`hero`), `og-square.jpg`(`iso`) |
| `dungeon` 동굴 잠복자와 동료 봇(Serin)과 함께 싸우기 | `together-lurker.webp`(`duo`) |
| `v21-den` 코볼드 굴 입구와 굴 안 전투 | `den-entry.webp`(`den`), `combat-kobold.webp`(`fight`), `combat-kobold-m.webp`(`fight-stage`), `combat-log-m.webp`(`fight-log`) |
| `v21-owin` 사냥터지기의 집. 기록은 대화 탭 | `explore-lodge.webp`(`lodge`) |

`outputs` 가 없는 장면은 이름을 주지 않으면 찍지 않는다. itch 그림과 `tools/photo-mode` 의 장면 기록이 쓴다.

기록 탭이 "대화" 면 채팅 줄이 열려 방이 18 화소 위로 올라간다. 같은 광장이라도 `square`(전체 탭)의 자리를
`v21-square`(대화 탭)에 쓸 수 없다.

## 자리를 다시 잴 때

- 대화 창(`dialogue`, `dialogue-speech`, `dialogue-replies`)은 재지 않는다. `crops.py` 가 찍은 그림에서 창의 바탕색과
  칸 사이의 줄을 찾아 자른다. 대사와 선택지를 위아래로 나눈 배치와 좌우로 나눈 배치에서 모두 된다. 찾지 못하면 그
  그림만 실패로 적는다. 그때는 `crops.py` 의 `PANEL`(창 바탕색)과 `LINE`(구분선 색)을 테마와 견준다
- 대화 창의 배치가 바뀌면 그림의 크기도 바뀐다. 웹사이트 `index.html` 의 `width`, `height` 를 새 크기로 고친다
- 나머지는 `scenes.json` 의 `crops` 에 적힌 숫자다. 위 막대, 로그, 전투 화면의 배치가 바뀌면 `raw/` 의 1280x720 그림에서
  다시 재고, 웹사이트 README 의 표도 고친다
