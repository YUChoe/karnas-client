# Requirements Document

## Introduction

카르나스 연대기 Godot 클라이언트의 UI/UX 개선 요구사항이다. 작성 2026-11-29,
owner 결정(Q1~Q13) 반영 2026-11-29.

이 spec 은 조사와 계획만 담는다. 구현은 owner 리뷰 뒤에 한다. 작성 중 코드, 리소스,
설정은 바꾸지 않았고 커밋하지 않았다.

개선의 동기는 넷이다.

- 지금 화면에 실사용을 막는 결함이 있다. 탐험 화면에 HP·기력이 없고, 출구 버튼이
  다른 방향 자리에 그려지고, 대화 화면은 한 번에 한 마디만 보인다.
- 서버에 퀘스트·대화 선택지·NPC 기억(서버 `quest-dialogue-choices` spec)과 Essence of
  Life(EoL) 성장이 들어온다. 지금 화면에는 그것을 받을 자리가 없다.
- iPad 가 주 대상 기기가 된다. 당분간 웹 `/play/`(Safari)로 지원하고 나중에 네이티브
  iOS Godot 앱으로 옮긴다(클라이언트 배포 spec 결정). 화면은 1280×720 가로 고정이고
  터치를 고려하지 않았다.
- 방 하나가 약 9×9 칸의 2D 아이소메트릭 공간이 된다(owner 기획, 서버
  `iso-room-spec/.kiro/specs/isometric-room-space/` 초안). 탐험 화면의 가운데와 왼쪽은
  그 화면으로 바뀐다. 이 spec 은 아이소메트릭 화면을 설계하지 않고, 그 전환에서 버려질
  작업을 줄인다(design.md "아이소메트릭 전환과 작업 분류").

세계관 전제(서버 `docs/world/WorldView.md` 초안 절): 전쟁 뒤 사람들은 자신을 잊고
직업만 기억한다. 기억은 흐려지고 뒤섞인다. 레벨이 없고 정수를 받아들여 능력이 오른다.
화면의 말투와 표현도 이 분위기를 따른다.

## 기준 브랜치

조사 결과와 통합 계획은 design.md "기준 브랜치" 절과 tasks.md 작업 0 에 있다. 요약:

| 브랜치 | 위치 | 내용 | 원격 |
|---|---|---|---|
| `origin/dev-phase3` | 07703f8 | 원격 최신 | 있음 |
| `dev-phase3` | origin +7 (08-28), 뒤처짐 0 | 창 크기 정책, 탐험 화면 분할, iOS 가상 키보드 | `origin/dev-phase3` 추적, 7커밋 미반영 |
| `dev-phase3.1` | +12 (08-29) | Godot 4.7.1, MCP, 어드민 크기, 대화 도구 | 없음 |
| `feat/ui-theme` | 3.1 +1 (10-28) | 중앙 테마 `theme.tres` | 없음 |
| `fix/client-issues` | 3.1 +1 (10-28) | 실서버 점검 문서와 수정 5건. 메인 체크아웃에 구분선 미커밋 작업 | 없음 |
| `feat/admin-spawn-sources` | `fix/client-issues` 와 같은 커밋 | 워크트리에 어드민 `spawn_sources` 미커밋 작업 | 없음 |

owner 결정(Q1): 개발 단계이므로 서버 기준에 맞춰 위 클라이언트 가지 넷
(`dev-phase3.1`, `feat/ui-theme`, `fix/client-issues`, `feat/admin-spawn-sources`)을 모두
합친다. 서버 기준은 `dev-respawn-redesign`(PR #12 로 서버 `dev-phase3` 에 머지 예정)과
`spec/quest-dialogue` 다. 합치는 곳은 새 가지가 아니라 클라이언트 `dev-phase3` 이고(N2),
두 미커밋 작업(구분선, `spawn_sources`)은 먼저 각 가지에 전부 커밋한다(N1). push 는 서버
PR #12 머지와 맞춘다. 합치기는 tasks.md 작업 0 의 순서를 따르며 이 spec 작성 중에는
하지 않았다.

이 문서의 `파일:행` 근거는 `dev-phase3.1` + `feat/ui-theme` + `fix/client-issues` 를
합친 상태(미커밋 작업 제외)의 행 번호다. 경로는 `godot/` 아래 상대 경로다. 구분선
작업은 `main.gd`·`main.tscn` 행 번호를 바꾸므로 통합 뒤 근거를 다시 맞춘다(tasks 0.6).

## Glossary

- Client: Godot 4.7.1 클라이언트. GDScript, GL Compatibility 렌더러.
- Explore_Screen: 탐험 화면(`scenes/main/`). 지금은 목록형이다.
- Iso_View: 방 안 9×9 칸을 그리는 아이소메트릭 화면. 서버 iso spec 소관이다.
- List_Mode: 서버 `welcome.features` 에 `room_cells` 가 없을 때 쓰는 지금의 목록형 탐험 화면(iso spec 요구사항 7.5).
- HUD: 탐험 화면에 늘 보이는 상태 줄. HP, 기력, 시간, 위치를 담는다.
- Dialogue_Modal: 탐험 화면 가운데에 띄우는 큰 대화 창. 뒤의 화면은 남는다.
- Dialogue_Transcript: 한 대화 인스턴스 안에서 오간 발화와 플레이어 선택의 누적 기록.
- Hazy_Line: 서버가 흐릿한 기억으로 표시한 NPC 발화 줄.
- Journal: 기록 화면. 퀘스트 이름과 요약만 보인다.
- Essence_Panel: 캐릭터 화면의 능력치, EoL 보유량, 해금 뒤 상승 버튼 영역.
- Touch_Target: 손가락으로 누를 수 있는 최소 크기의 컨트롤.
- Condition_Text: HP·기력 상태를 수치 대신 말로 나타낸 문장(예 "숨이 차다").

## 심각도

| 등급 | 뜻 |
|---|---|
| 상 | 게임 진행이나 판단을 막거나, 잘못된 정보를 보인다 |
| 중 | 불편하거나 세계관과 어긋나지만 진행은 된다 |
| 하 | 다듬기. 구조 부채 |

## 현재 문제 목록

화면 근거는 `captures/` 의 캡처다(design.md "캡처 방법"). "아이소" 열은 아이소메트릭
전환 뒤 그 문제가 남는지다(남음 / 바뀜: 화면이 대체되어 문제 자체가 사라짐).

| # | 문제 | 심각도 | 아이소 | 근거 |
|---|---|---|---|---|
| U1 | 탐험 화면에 HP·기력이 없다. 기력 고갈은 로그 한 줄로만 알 수 있다 | 상 | 남음 | `scenes/main/main.gd:127-132`, `scenes/main/main.tscn:18-39`, `captures/main_ko.png` |
| U2 | 출구 버튼이 다른 방향 자리에 그려진다. 없는 방향 버튼을 숨기면 GridContainer 칸이 당겨진다. 막힌 동쪽이 서쪽 자리에 그려졌다 | 상 | 바뀜(출구 칸) | `scenes/main/main.gd:171-188`, `scenes/main/main.tscn:116-157`, `captures/main_ko.png`, 메인 체크아웃 `screenshots/fix_layout_separators.png` |
| U3 | 대화 발화가 매 응답마다 통째로 바뀌고, 고른 답이 남지 않고, 선택 버튼이 눌린 뒤에도 살아 있어 중복 전송된다. 숫자 단축키가 없다 | 상 | 남음 | `scenes/dialogue/dialogue.gd:67-70`, `:75-86`, `captures/dialogue_ko.png` |
| U4 | 대화가 전체 화면을 덮어 방 맥락, HP, 로그가 사라진다. 화면 아래 절반이 비어 있다 | 중 | 남음 | `scenes/boot/boot.gd:263-271`, `captures/dialogue_ko.png` |
| U5 | 한글 글꼴을 내장하지 않는다. 데스크톱은 시스템 글꼴로 대체되어 글자 모양이 섞인다(로그인 "계정" 의 "계"). 웹은 시스템 글꼴 대체가 없어 한글이 표시되지 않을 위험이 크다(웹 미확인) | 상 | 남음 | 저장소에 글꼴 파일 0개, `resources/theme/theme.tres:8-9`, `captures/login_ko.png` |
| U6 | 터치를 고려하지 않는다. 1280×720 `keep` 고정이라 iPad 가로(Safari 표시 영역 약 1180×740pt)에서 배율 약 0.92, 버튼 높이 32px 이 약 29pt 다. 세로에서는 약 0.64, 20pt 다. 지형 이름은 툴팁으로만 보인다 | 상 | 남음 | `project.godot` `[display]`, `scripts/ui/window_policy.gd:10-12`, `scenes/main/minimap.gd:102` |
| U7 | 내부 식별자가 화면에 그대로 나온다. 세력 `ash_knights`, 지형 `unknown`, 장비 보너스 키 `strength`, `armor_class` | 중 | 남음 | `scenes/status/status.gd:101-103`, `:136-143`, `scenes/main/action_popover.gd:102-104`, `scenes/main/main.gd:157-161`, `captures/status_ko.png` |
| U8 | 우호 NPC 대상 동사의 첫 버튼이 "공격" 이다 | 중 | 남음 | `scripts/rules/action_rules.gd:65-69`, `captures/main_popover_ko.png` |
| U9 | 생물 목록이 다섯 개 남짓에서 잘리고 스크롤 단서가 약하다 | 중 | 바뀜(아이소 스프라이트) | `scenes/main/main.tscn:52-78`, `captures/main_ko.png` |
| U10 | 로그가 한 색이고 분류 구분이 없다. 새 줄마다 전체를 다시 그리고 맨 아래로 강제 이동한다 | 중 | 남음 | `scenes/main/event_log.gd:137-149`, `scenes/main/event_log.tscn:22` |
| U11 | 채팅 입력이 "대화"·"파티" 탭에서만 보인다. 파티 탭은 채울 것이 없다(파티 보류) | 중 | 남음 | `scenes/main/event_log.gd:25-27`, `:115-116`, `scenes/main/chat_bar.gd:42-44` |
| U12 | 전투 화면의 HP 막대가 행 위에 1~2px 선으로 붙어 그려진다 | 중 | 남음(전투는 방 단위 턴제 유지) | `scenes/combat/combat.gd:149-153`, `captures/combat_ko.png` |
| U13 | 번역 문구에 텔넷 시절 흔적이 남았다. 이모지 접두 키 144개, 명령어 입력 안내 19개 | 중 | 남음 | `resources/translations/system.json` 외 집계 |
| U14 | 캐릭터 화면이 숫자 나열이다. 기본값과 보너스가 따로 원문 키로 나온다. EoL 자리가 없다. 이름 변경 입력이 늘 펼쳐져 있다 | 중 | 남음 | `scenes/status/status.gd:114-131`, `captures/status_ko.png` |
| U15 | 키보드 조작이 전투 숫자키뿐이다. 화면 닫기(Esc), 대화 선택 단축키가 없다 | 하 | 남음 | `scenes/combat/combat.gd:76` 외 입력 처리 없음 |
| U16 | 미니맵 셀이 22px 이고 받은 범위에 따라 열 수가 바뀐다. 지형 데이터는 사본 DB 기준 전부 `unknown` | 하 | 미정(월드 미니맵 존속 여부) | `scenes/main/minimap.gd:53-80` |
| U17 | 로그인 화면에 게임 이름과 분위기가 없다. 프로젝트 이름이 "Echoes of the Fallen Age" 다 | 하 | 남음 | `captures/login_ko.png`, `project.godot` `config/name` |
| U18 | 조립 지점 `boot.gd` 가 494행이다. 화면을 더하면 500행을 넘는다 | 하 | 남음 | `scenes/boot/boot.gd:254-258` |
| U19 | `client_info.client_version` 이 프로젝트 설정의 고정값 "0.1.0" 이다. 웹 캐시로 옛 빌드를 쓰는 사용자를 서버 로그에서 가릴 수 없다 | 하 | 남음 | `scripts/net/connection.gd:255-262`, `project.godot` `config/version` |

## 범위

포함: 위 문제의 개선, 대화 모달·기록·EoL 화면의 자리와 상호작용, iPad 웹 입력, 말투와
시각 톤, 서버 요청 항목 정리, 클라이언트 가지 통합 계획.

제외: 아이소메트릭 화면 설계(서버 iso spec), 파티(보류), EoL 규칙, 서버 구현, 그림 자산
제작, 지형 데이터 채우기, 어드민 화면 개편, 네이티브 iOS 앱(배포 spec), 퀘스트 저널의
단계별 진행 표시(서버 spec 이 다음 단계로 미룸).

## Requirements

### Requirement 1: 상태 표시(HUD, Condition_Text)

User Story: 플레이어로서, 나는 탐험 중에 HP와 기력을 늘 보고 싶다. 그래야 이동과
싸움을 판단할 수 있다.

#### Acceptance Criteria

1. THE Client SHALL HUD 에 HP 와 기력을 막대와 수치로 늘 표시한다.
2. WHEN HP 가 최대치의 30% 이하로 내려가면 "상처가 깊다", 기력이 20% 이하로 내려가면 "숨이 차다" 를, THE Client SHALL HUD 막대 옆에 Condition_Text 로 붙이고 일반 로그에 같은 문장을 한 번 남긴다. 일반 로그에는 수치를 쓰지 않는다.
2a. WHEN 그 값이 문턱 위로 돌아오면, THE Client SHALL Condition_Text 를 지우고 일반 로그에 "숨을 고른다" 를 한 번 남긴다.
3. THE Client SHALL 전투 화면과 전투 로그, Dialogue_Modal 에는 HP·기력을 수치로 표시한다.
4. THE Client SHALL `player_state` 를 받을 때마다 HUD 를 갱신한다. 문턱을 넘나드는 변화에서만 로그 문장을 만든다.
5. THE Client SHALL 시간대와 위치를 HUD 에 둔다. 위치 문구에 지형 원문 id 를 쓰지 않는다.
6. THE Client SHALL HUD 를 탐험 화면의 가운데 영역 밖에 둔다. Iso_View 로 바뀌어도 위치와 동작이 그대로이게 한다.

### Requirement 2: 출구(List_Mode 한정 최소 수정)

#### Acceptance Criteria

1. THE Client SHALL List_Mode 에서 네 방향 출구 버튼을 언제나 같은 자리에 둔다. 없는 방향은 자리만 지키고 다른 버튼의 자리를 차지하지 않는다.
2. THE Client SHALL 이 수정을 출구 처리 함수 안에서 끝낸다. 출구 영역의 배치 개편, 방향키 이동은 하지 않는다. Iso_View 에서는 출구가 가장자리 칸이 된다(iso spec design 3절).

### Requirement 3: 대화 모달

User Story: 플레이어로서, 나는 NPC와 나눈 말과 내가 고른 답을 대화 중에 다시 보고
싶다. 그래야 흐릿한 기억을 가진 NPC의 말이 앞뒤가 맞는지 스스로 판단할 수 있다.

#### Acceptance Criteria

1. THE Client SHALL 대화를 탐험 화면 가운데의 큰 모달(폭 70%·높이 80%, 터치 모드 폭 90%)로 띄운다. 뒤의 탐험 화면(List_Mode 또는 Iso_View), HUD, 로그는 남는다.
2. THE Client SHALL 한 대화 인스턴스 동안 Dialogue_Transcript 를 누적 표시한다. 새 `dialogue` 메시지가 와도 앞의 발화를 지우지 않는다.
3. THE Client SHALL 플레이어가 고른 선택지 문장을 Transcript 에 플레이어 발화로 남긴다.
4. WHEN 대화가 끝나면(`is_active` 거짓 또는 `dialogue_id` 변경), THE Client SHALL Transcript 를 닫고 내용을 로그 "대화" 탭에 남긴다. 그 밖에 저장하지 않는다.
5. WHEN 선택지를 누르면, THE Client SHALL 다음 `dialogue` 메시지나 거절을 받을 때까지 모든 선택지를 비활성화한다.
6. THE Client SHALL 선택지에 1부터 순서 번호를 붙이고 숫자키로 고를 수 있게 한다. 보내는 값은 서버의 `index` 다.
7. THE Client SHALL 긴 선택지 문장을 줄바꿈해 모두 보인다.
8. THE Client SHALL 모달 머리에 화자 이름과 플레이어 HP·기력 수치를 둔다.
9. WHERE 서버가 발화 줄에 흐릿함 표시(design.md 서버 요청 S1)를 보내면, THE Client SHALL 그 줄을 Hazy_Line(기울임 + 투명도)으로 그린다. 표시가 없으면 보통 줄로 그린다.
10. THE Client SHALL 기억 상태를 추정하지 않는다. 잘못된 기억(false)은 서버가 보내지 않으며(서버 spec 요구사항 4.4) 클라이언트도 그 상태를 표시하는 수단을 두지 않는다.
11. THE Client SHALL NPC 외침(`event`, category `dialogue`, `params.speaker`)을 로그에서 화자 이름과 함께 대화 색으로 표시한다.
12. THE Client SHALL 관계 수치(호감도 등)를 표시하지 않는다. 서버는 관계를 기억으로만 표현한다(서버 spec 요구사항 2.9).

### Requirement 4: 기록(Journal)

#### Acceptance Criteria

1. THE Client SHALL 기록 화면에 진행 중과 끝난 퀘스트의 이름과 요약만 표시한다. 번역 키는 `quest.<id>.title`, `quest.<id>.summary` 다.
2. THE Client SHALL 서버가 퀘스트 목록 메시지(서버 요청 S4)를 보내기 전에는 기록 진입점을 감춘다. 서버 spec 은 퀘스트 저널을 다음 단계로 미뤘다(서버 design Q12).
3. THE Client SHALL 퀘스트 상태를 서버가 보낸 값으로만 그린다. NPC 기억과 섞지 않는다.
4. THE Client SHALL 단계별 진행 문구를 표시하지 않는다.

### Requirement 5: 캐릭터 화면과 EoL

User Story: 플레이어로서, 나는 정수를 몇 개 가졌는지 보고, 정수를 받아들이는 법을
배운 뒤에는 어느 능력을 올릴지 한 화면에서 고르고 싶다.

#### Acceptance Criteria

1. THE Client SHALL 능력치 여섯을 기본값과 장비 보너스를 나눠 표시한다. 보너스 키는 번역된 이름으로 보인다.
2. THE Client SHALL EoL 보유량을 표시한다. 인벤토리에서 `template_id` 가 `essence_of_life` 인 묶음의 수량을 쓴다.
3. THE Client SHALL 상승 버튼을 해금(`eol_stat_raise`) 전에는 그리지 않는다. 잠금 표시나 안내 문구도 두지 않는다.
4. WHEN 해금 상태(서버 요청 S2)가 참이 되면, THE Client SHALL 능력치 행마다 상승 버튼을 보이고 해금을 알리는 Condition_Text 수준의 문장을 로그에 한 번 남긴다.
5. WHERE EoL spec 이 상승 verb 를 정하면(서버 요청 S3), THE Client SHALL 그 verb 를 보내고 서버의 비용·거절 응답을 표시한다. 클라이언트가 비용을 계산하지 않는다.
6. THE Client SHALL 레벨을 표시하지 않는다.
7. THE Client SHALL 이름 변경 입력을 접힌 상태로 두고 버튼을 눌러야 펼친다.

### Requirement 6: iPad 웹 입력

#### Acceptance Criteria

1. THE Client SHALL iPad 가로(Safari) 표시 기준으로 Touch_Target 을 44pt 이상으로 맞춘다. 캔버스 축소 배율을 고려해 계산한다.
2. THE Client SHALL 툴팁에만 있는 정보를 누름으로도 볼 수 있게 한다.
3. WHEN 화면이 세로이면, THE Client SHALL 회전 안내를 띄운다.
4. THE Client SHALL iPad Safari 에서 한글 채팅 입력(IME 조합)과 가상 키보드 표시를 확인하고 결과를 기록한다.
5. THE Client SHALL 문자 입력 칸이 초점을 받으면 입력 줄을 가상 키보드에 가려지지 않는 위치에 둔다.
6. THE Client SHALL 터치 판정과 배율 계산을 웹과 네이티브 iOS 에서 같은 코드로 쓴다. 웹 전용 분기는 가상 키보드와 IME 처리에 한정한다.

### Requirement 7: 글꼴, 아이콘, 시각 톤

#### Acceptance Criteria

1. THE Client SHALL 본문 글꼴 Noto Sans KR, 제목 글꼴 Noto Serif KR 을 내장하고 테마에 등록한다. 라이선스 파일(OFL)을 함께 둔다.
2. THE Client SHALL 웹 빌드 크기 변화를 기록하고, 제목 글꼴은 필요한 글자 범위로 줄인 판을 쓸 수 있게 한다.
3. THE Client SHALL UI 아이콘을 CC0 묶음에서 먼저 고르고, 없으면 game-icons.net(CC BY 3.0)을 쓴다. CC BY 자산은 출처를 표기한다.
4. THE Client SHALL 번역 문구와 UI 의 이모지를 단색 아이콘이나 텍스트로 바꾼다. 색을 테마로 제어할 수 있어야 한다.
5. THE Client SHALL 버튼 UI 에 없는 명령어 입력을 안내하는 문구를 쓰지 않는다.
6. THE Client SHALL UI 고정 문구를 서술형("~한다")으로 쓴다. "스태미나" 는 "기력", "퀘스트" 는 "기록" 으로 부른다.
7. THE Client SHALL 로그 줄을 분류별 색으로 구분한다. BBCode 해석은 켜지 않고 `RichTextLabel` 의 push 계열 API 를 쓴다.

### Requirement 8: 정보 노출과 위험 동작

#### Acceptance Criteria

1. THE Client SHALL 세력, 지형, 장비 보너스 키 같은 내부 id 를 화면에 그대로 보이지 않는다. 번역 키가 없으면 읽을 수 있는 대체 문구를 쓴다.
2. THE Client SHALL `faction_id` 의 라벨을 "종족" 으로 유지하고(계약 용어, `docs/protocol/entities.md:55`), 값은 클라이언트 번역 키 `faction.<id>` 로 표시한다. 키가 없으면 값을 숨긴다.
3. THE Client SHALL 우호 대상의 동사 순서에서 "대화" 를 앞에, "공격" 을 맨 뒤에 둔다.
4. WHEN 우호 대상의 "공격" 을 누르면, THE Client SHALL 버튼을 확인 상태로 바꾸고 한 번 더 눌러야 보낸다. 확인 상태는 3초 뒤나 다른 곳을 누르면 풀린다.

### Requirement 9: 로그와 채팅

#### Acceptance Criteria

1. THE Client SHALL 사용자가 로그를 위로 올려 읽는 중이면 자동으로 맨 아래로 내리지 않는다. 새 줄이 있음을 표시한다.
2. THE Client SHALL 파티 탭을 파티 기능이 생기기 전까지 감춘다.
3. THE Client SHALL "전체" 탭에서도 채팅 입력으로 갈 수 있는 수단을 둔다.
4. THE Client SHALL 로그 추가 비용이 기존 줄 수에 비례하지 않게 한다.

### Requirement 10: 아이소메트릭 전환 대비

#### Acceptance Criteria

1. THE Client SHALL HUD, 로그, 채팅, 대화 모달, 화면 전환을 탐험 화면의 가운데 영역과 분리된 노드로 만든다. 가운데 영역이 Iso_View 로 바뀌어도 이것들을 고치지 않게 한다.
2. THE Client SHALL List_Mode 전용 작업(출구 격자, 생물·물건 목록, 설명 칸, 미니맵 격자)은 결함 수정만 하고 배치 개편을 하지 않는다.
3. THE Client SHALL 대상 정보와 동사 버튼(지금의 팝오버)의 내용 규칙(순서, 확인, id 숨김)을 배치와 분리된 규칙 계층(`ActionRules` 등)에 둔다. Iso_View 에서도 같은 규칙을 쓴다.

### Requirement 11: 구조와 검증

#### Acceptance Criteria

1. THE Client SHALL 화면 전환을 조립 지점에서 분리해 `boot.gd` 가 500행 아래에 머물게 한다.
2. THE Client SHALL 새 화면과 배치 변경마다 캡처 기반 확인을 남긴다.
3. THE Client SHALL 새 번역 키를 en·ko 짝으로 추가하고 기존 번역 테스트를 통과한다.
4. THE Client SHALL 한 소스 파일을 500행 이하로 유지한다.
5. THE Client SHALL `client_info.client_version` 에 빌드 식별자(커밋 해시)를 포함한다.
