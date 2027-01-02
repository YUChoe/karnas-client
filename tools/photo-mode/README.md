# 포토 모드

서버 없이 게임 장면을 열어 배치를 고치고 홍보용 그림을 찍는 개인 도구다. 화면은 모두 게임 코드가 그린다. 여는 방법은 여기 적지 않는다.

| 곳 | 하는 일 |
| --- | --- |
| `tools/photo-mode/` | 장면 기록(`record`)과 명령으로 찍기(`shoot`) |
| `godot/scripts/photo/` | 기록한 메시지를 넣는 연결(`photo_connection.gd`), 방과 인물에 배치 합치기(`photo_layout.gd`), 창에 보이는 값에 배치 합치기(`photo_values.gd`), 파일(`photo_files.gd`) |
| `godot/scenes/photo/` | 무대(`photo_stage.gd`), 창과 전투 화면(`photo_windows.gd`), 찍기(`photo_shooter.gd`), 화면 위 덮개(`photo_canvas.gd`), 조작 창(`photo_panel.gd`) |
| `scripts/check-photo-private.py` | 저장소와 산출물에 비공개 자료가 없는지 검사. `check.sh` 와 `godot-build.sh` 가 돌린다 |

## 장면 기록

```sh
python tools/photo-mode/photo.py record                # 모든 장면
python tools/photo-mode/photo.py record --only square  # 하나만
```

`tools/landing-shots` 의 장면 선언과 시험 DB 준비를 그대로 써서 로컬 시험 서버를 한 번 띄우고, 게이트웨이와 게임 서버 사이에 오간 메시지를 장면 파일로 저장한다. 어떤 장면을 어떤 이름으로 남길지는 `scenes.json` 에 적는다. `--refs <폴더>` 를 주면 같은 실행에서 지금 방식의 그림도 남겨 대조할 수 있다.

엔티티 id 는 `kind/이름` 으로 바꿔 저장한다. 그래서 장면을 다시 기록해도 저장한 배치가 이어진다. 이름이나 수가 바뀐 엔티티의 배치만 적용되지 않는다.

창(소지품, 상태, 경매장)이 열린 장면은 그 창을 연 요청의 이름을 장면 파일의 `windows` 에 남긴다. 열 때 그 요청이 나오면 게임의 창을 열고, 요청은 창이 스스로 보낸다. 대화, 전투, 외형 만들기는 받은 메시지로 열린다. 고른 탭과 물건, 차례 알림의 순간은 `view` 에 담는다. 시간 값은 남은 초로 남겨 찍는 때에 맞춘다.

## 고칠 수 있는 것

| 화면 | 고칠 것 |
| --- | --- |
| 방 | 자리, 방향, 이름, 외형, 옷, 더하기와 빼기, 장식 |
| 내 캐릭터 | HP, 기력, 은화 |
| 전투 | 참가자의 HP 와 기력, 몹의 종류. 사람은 이름, 외형, 옷 |
| 소지품 | 더하기와 빼기, 개수, 입은 것 |
| 경매장 | 줄의 물건과 값, 고른 줄 |

서버가 셈한 글(전투 기록, 짐 단계, 시세, 올릴 수 있는 수)은 기록한 그대로다.

## 명령으로 찍기

```sh
python tools/photo-mode/photo.py shoot                       # 모든 장면, 한국어와 영어
python tools/photo-mode/photo.py shoot square square/모인자리  # 장면, 장면/배치
python tools/photo-mode/photo.py shoot itch website           # 묶음
```

묶음은 `bundles.json` 에 적는다. `itch` 는 자르지 않은 영어 화면 12장, `website` 는 웹사이트 첫 화면의 영어 그림 12장이다. 파일 이름, 언어, 자르는 영역이 정해져 있어 저장한 폴더(`shots/auto/<묶음>/`)의 그림을 그대로 갈아 끼울 수 있다. 자르는 자리와 압축 값은 `tools/landing-shots` 의 것을 쓴다(대화 창의 칸은 그림에서 찾는다. 그곳 README 의 "자리를 다시 잴 때"). 게임은 한 번만 띄우고, 같은 화면은 한 번만 찍는다.

끝나면 저장한 파일을 적고, 하나라도 실패하면 1 로 끝난다.

## 자료

기록한 장면에는 방 글과 대사가 들어 있으므로 커밋하지 않는다. 포토 폴더(`--dir`, `KARNAS_PHOTO_DIR`, `~/karnas-dev/photo` 순)에만 둔다.

| 폴더 | 내용 |
| --- | --- |
| `scenes/` | 기록한 장면, 넣을 수 있는 것의 목록, 콘텐츠 묶음 |
| `layouts/<장면>/` | 손으로 고친 배치 |
| `shots/` | 찍은 그림. `auto/` 는 명령으로 찍은 것 |

포토 모드는 `user://` 를 따로 쓴다. 게임의 설정, 저장한 로그인, 지도 기억을 읽거나 바꾸지 않는다.
