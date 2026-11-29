# Implementation Plan

## Overview

design.md "우선순위와 단계" 의 순서를 따른다. 작업 0 은 클라이언트 가지 통합이다(Q1).
단계 1~4 는 서버를 기다리지 않는다. 단계 5·6 은 서버 요청 S2~S5 가 받아들여진 뒤 마무리한다.

모든 작업은 owner 리뷰 뒤에 시작한다. 각 단계 끝에 다음을 돌린다.

- `bash scripts/godot-check.sh`, `bash scripts/godot-test.sh`
- `python scripts/check-contract-coverage.py`(번역 키·감정 표현·프로토콜 상수가 바뀐 경우.
  서버 쪽은 `dev-respawn-redesign` 체크아웃)
- 캡처 도구(작업 0.5)로 바뀐 화면을 찍어 `captures/` 의 이전 캡처와 나란히 둔다

괄호 안은 해결하는 문제(requirements.md U 번호), 요구사항(R), 서버 요청(S) 번호다.
"아이소: 최소" 는 아이소메트릭 전환으로 버려질 작업이라 결함만 고치는 항목이다.

## Tasks

- [ ] 0. 클라이언트 가지 통합(Q1, design.md "기준 브랜치")
  - [ ] 0.1 미커밋 작업 커밋(N1)
    - `C:/Users/USER/src/KarnasChronicles-client-spawn-sources`(`feat/admin-spawn-sources`):
      `admin_resources.gd`, `protocol.gd`, 테스트 둘의 `spawn_sources` 작업을 그 워크트리에서
      검사(`godot-check`, `godot-test`) 뒤 커밋한다
    - 메인 체크아웃(`fix/client-issues`): `main.gd`·`main.tscn` 구분선 넷을 전부 커밋한다.
      아이소 전환 때 사라질 생물/물건 사이·본문 세로 구분선도 일단 커밋한다
    - 메인 체크아웃 `screenshots/` 는 추적하지 않는다(테마 가지의 `.gitignore` 가 막는다).
      필요한 것만 spec `captures/` 로 옮긴다
  - [ ] 0.2 `dev-phase3` 에 합치기(N2)
    - 새 가지를 만들지 않는다. 로컬 `dev-phase3`(36923a0)를 깨끗한 워크트리에 꺼낸다.
      지금 어느 워크트리에도 꺼내져 있지 않다
    - 시작 전 확인: 로컬 `dev-phase3` 는 `origin/dev-phase3`(07703f8)보다 7커밋 앞, 0커밋
      뒤다. `git ls-remote` 로 원격이 07703f8 그대로인지 본다
    - 순서: `dev-phase3.1`(빨리 감기) → `feat/ui-theme`(빨리 감기) →
      `fix/client-issues`(병합, 구분선 커밋 포함) → `feat/admin-spawn-sources`(병합)
    - 파일 충돌은 예상하지 않는다(고친 파일이 서로 겹치지 않음, design.md 표). 충돌이 나면
      멈추고 owner 에게 알린다
  - [ ] 0.3 서버 기준과 대조
    - 서버 `dev-respawn-redesign`(a8f1c90)과 `spec/quest-dialogue` 를 기준으로
      `check-contract-coverage.py` 를 돌린다. 게임 채널 계약 변경은 없고 어드민
      `spawn_sources` 만 차이가 있다
    - `test_admin_codes.gd`, `test_admin_resources.gd` 의 리소스 수 9 확인
  - [ ] 0.4 검증과 push
    - `godot-check`, `godot-test`, 로컬 서버(`dev-respawn-redesign`) 접속으로 로그인·탐험·
      대화·어드민(`spawn_sources` 탭 포함) 확인
    - 테마 아래에서 수정 5건과 구분선 화면을 다시 캡처
    - 이 spec 폴더를 `dev-phase3` 로 옮겨 커밋(owner 허락 뒤)
    - push 는 서버 PR #12 가 서버 `dev-phase3` 에 머지될 때 맞춘다(owner 허락 뒤). 원격보다
      18커밋(spec 커밋 포함 19) 앞서며 원격이 그대로면 빨리 감기다. 머지가 늦으면 로컬에서
      작업을 이어 가고 push 만 미룬다
  - [ ] 0.5 캡처 도구
    - `godot/tools/capture/` 에 화면 씬을 인스턴스하고 가짜 계약 메시지를 넣어 PNG 를 남기는 씬
    - 시나리오: 로그인, 탐험, 대상 팝오버, 대화 3턴(Hazy_Line 포함), 캐릭터(해금 전·후), 전투
  - [ ] 0.6 근거 행 번호 갱신
    - 통합 뒤 requirements.md 문제 표의 `파일:행` 을 다시 맞춘다
  - [ ] 0.7 웹·iPad 확인(U5, U6, R6.4)
    - 웹 빌드 한국어 표시: 데스크톱 브라우저, iPad Safari
    - iPad Safari 의 가상 키보드 표시와 한글 조합
    - 결과를 이 폴더의 `web-check.md` 에 남긴다. 한글이 안 보이면 작업 2.1 을 단계 1 로 당긴다
  - [ ] 0.8 서버 동작 확인(S9)
    - 대화 중(`in_dialogue`) 이동·대상 동작을 서버가 거절하는지
    - 대화 선택 후 응답 전 같은 선택을 다시 보내면 어떻게 되는지

- [ ] 1. 결함 수정
  - [ ] 1.1 HUD 와 Condition_Text(U1, R1, N4)
    - `scenes/main/hud.tscn/.gd`: HP·기력 막대와 수치, 시간, 위치, Condition_Text 꼬리표
    - `scripts/rules/condition.gd`: 문턱 판정. HP 30% 이하 "상처가 깊다", 기력 20% 이하
      "숨이 차다", 문턱 위로 돌아오면 "숨을 고른다". 직전 값과 비교해 넘나들 때만 로그 한 줄
    - 번역 `ui.condition.*`, `system.stamina_exhausted` 서술형으로
    - 머리줄 버튼을 HUD 오른쪽으로. `Minimap.set_room_info` 의 시간·좌표는 HUD 로
    - 테스트: 문턱 경계값, 같은 구간 안 변화에서 로그가 늘지 않음
  - [ ] 1.2 대화 선택 안전장치(U3, R3.5~R3.7)
    - 선택 후 다음 `dialogue` 또는 거절까지 선택지 비활성. 번호와 숫자키 1~9. 줄바꿈
    - 지금 전체 화면 `dialogue.gd` 에 넣는다. 모달 전환(3.3) 때 그대로 옮긴다
  - [ ] 1.3 내부 id 숨김(U7, R8.1, R8.2, N3)
    - `resources/translations/terrain.json` 22종 + `unknown`
    - 클라이언트 번역 키 `faction.<id>`(N3). 라벨 "종족" 유지, 키가 없으면 값을 숨긴다
    - 캐릭터 화면 장비 보너스 키 번역(`status.gd:136-143`)
  - [ ] 1.4 우호 대상 동사 순서와 공격 확인(U8, R8.3, R8.4)
    - `action_rules.gd:65-69` 에서 friendly 면 `[TALK, ATTACK]`
    - `scenes/common/confirm_button.gd`: 두 번 눌러 확인, 3초 또는 다른 곳 누름에 해제
    - 팝오버의 공격 버튼에 적용. 팝오버 배치는 바꾸지 않는다
    - `test_action_rules.gd` 갱신, 확인 버튼 상태 테스트
  - [ ] 1.5 전투 HP 막대(U12)
    - `combat.gd:149-153` 막대 최소 높이 14px, 세로 가운데 정렬
  - [ ] 1.6 출구 자리 고정(U2, R2) — 아이소: 최소
    - `main.gd:171-188` 의 `visible = false` 를 자리 유지(`modulate.a = 0`, `disabled`)로.
      함수 밖 변경, 분리, 모양 개편은 하지 않는다
  - [ ] 1.7 생물·물건 칸(U9) — 아이소: 최소
    - 넘칠 때 스크롤 막대가 보이게만 한다. 칸 비율 개편은 하지 않는다

- [ ] 2. 글꼴, 로그, 말투
  - [ ] 2.1 글꼴(U5, R7.1, R7.2)
    - `resources/fonts/`: Noto Sans KR(전체판), Noto Serif KR(제목 축소판), OFL
    - `theme.tres` `default_font`, 제목 타입 변형. 웹 빌드 크기 변화 기록
  - [ ] 2.2 로그 색과 스크롤(U10, R7.7, R9.1, R9.4)
    - 줄 덧붙이기, `push_color`·`push_italics`, BBCode 끔 유지
    - 위로 올려 읽는 중 자동 스크롤 중단, "새 줄 n" 단추
    - 외침 줄(`params.speaker`) 대화 색(R3.11)
  - [ ] 2.3 채팅 접근과 파티 탭(U11, R9.2, R9.3)
    - 파티 탭 감춤(`FILTERS` 에서 빼고 상수는 남김), 관련 테스트 조정
    - "말하기" 버튼으로 빠른 대화 줄과 채팅 줄 전환, 열면 "대화" 탭
  - [ ] 2.4 말투(U13, R7.5, R7.6)
    - 이모지 접두 144키, 명령어 안내 19키 목록. 서버 송신 키와 대조(서버 저장소 읽기만)
    - 서술형 문구표를 owner 에 제출하고 승인분 반영. 스태미나→기력, 퀘스트→기록
  - [ ] 2.5 클라이언트 버전(U19, R11.5, S7)
    - 빌드 스크립트가 커밋 해시를 넣어 `client_info.client_version` 을 `0.1.0+<hash>` 로
    - S7 을 서버에 전달

- [ ] 3. 대화 모달과 구조
  - [ ] 3.1 화면 라우터(U18, R11.1)
    - `scenes/boot/screen_router.gd` 로 `boot.gd:254-282` 이동. Esc 로 하위 화면 닫기
  - [ ] 3.2 `main.tscn` 4분할(R10.1)
    - HUD / MainArea / 로그 / 말하기 줄. 지금 Body 를 `ListModeView` 로 통째 옮긴다
    - 내부 배치는 바꾸지 않는다. Iso_View 가 MainArea 의 다른 자식으로 들어올 자리
  - [ ] 3.3 Transcript 와 대화 모달(U3, U4, R3.1~R3.4, R3.8)
    - `dialogue_transcript.gd`(RefCounted): idle/open/waiting/closed
    - `dialogue_modal.tscn/.gd`: MainArea 위 막과 모달(폭 70%·높이 80%), 머리에 HP·기력 수치
    - 닫힐 때 Transcript 를 로그 "대화" 탭으로. 기존 전체 화면 전환 제거
    - 테스트: 같은 `dialogue_id` 누적, 새 id 에서 비움, 거절 시 open 복귀, 닫힘 이관
  - [ ] 3.4 Hazy_Line(R3.9, R3.10, S1, N5)
    - `lines[].tone == "hazy"` 인 줄을 기울임 + 투명도로(N5). 필드가 없으면 보통
    - S1 을 서버에 전달. false 기억 줄에 표시를 붙이지 않는다는 조건 포함
    - 테스트: tone 없음·hazy·모르는 값(보통으로 처리)
  - [ ] 3.5 외침 규약(S6)
    - 서버 spec 확정본의 외침 키와 번역 문구 대조
  - [ ] 3.6 키보드(U15)
    - `InputMap`: 대화 선택 1~9, 닫기, 말하기. 문자 입력 초점 중 무시

- [ ] 4. iPad 입력(U6, R6, Q7)
  - [ ] 4.1 `scripts/ui/touch_metrics.gd`: 배율과 44pt 하한 계산, 테스트
  - [ ] 4.2 터치 모드: `TouchButton` 타입 변형(최소 높이 48px), 대화 모달 폭 90%(N6, 그 밖에는 폭 70%·높이 80%)
  - [ ] 4.3 툴팁 대체: 누르면 알림 줄
  - [ ] 4.4 세로 화면 회전 안내 막
  - [ ] 4.5 입력 줄과 가상 키보드: 초점 때 말하기 줄 위치 조정(0.7 결과에 따름)

- [ ] 5. 캐릭터 화면과 정수(U14, R5)
  - [ ] 5.1 능력치 표: 기본·장비·계, "장비 효과" 줄
  - [ ] 5.2 정수 보유량: `Items.group()` 의 `essence_of_life`
  - [ ] 5.3 해금 뒤 상승 열(S2): `player.unlocks` 에 `eol_stat_raise` 가 있을 때만 그린다.
        없거나 필드가 없으면 그리지 않는다. 거짓→참 전이에 로그 한 줄
  - [ ] 5.4 상승 송신(S3): EoL spec 확정 뒤 verb 와 거절 코드(`RejectionPolicy`)
  - [ ] 5.5 이름 변경 접기

- [ ] 6. 기록(R4, S4, S5)
  - [ ] 6.1 S4·S5 를 서버에 전달. 서버 spec 은 저널을 다음 단계로 미뤘다
  - [ ] 6.2 `scenes/journal/`: 진행 중·끝난 일, 이름과 요약만. 첫 목록 수신 뒤 진입점 표시

- [ ] 7. 다듬기
  - [ ] 7.1 UI 아이콘(R7.3, R7.4, Q9): 로그 분류, HUD, 화면 버튼. `CREDITS.md`
  - [ ] 7.2 로그인 제목과 `config/name`(U17)

- 미룸(아이소 결정 대기)
  - 미니맵 고정 격자·셀 크기(U16): 월드 미니맵 존속 여부를 iso spec 에서 정한 뒤
  - 엔티티 종류 아이콘: Iso_View 스프라이트(`sprite` 열쇠, iso spec 요구사항 9.3)와 함께
  - 이동 키: Iso_View 칸 이동 입력과 함께
  - 생물·물건 목록, 설명 칸, 출구 영역 배치 개편: 하지 않는다

## Task Dependency Graph

```
0.1 ─ 0.2 ─ 0.3 ─ 0.4 ─┬─ 1.x ─ 2.x ─ 3.1 ─ 3.2 ─ 3.3 ─ 3.4 ─ 3.6
0.5 ───────────────────┤                      └─ 5.x (5.3 S2, 5.4 S3 대기)
0.7 ─ 2.1, 4.x         │                      └─ 6.x (S4 대기)
0.8 ─ 3.3              └─ 4.x
```

## 저장소 간 조율

| 서버 쪽 | 클라이언트 작업 |
|---|---|
| `dev-respawn-redesign` PR #12 머지 | 0.4 클라이언트 `dev-phase3` push |
| S1 `lines[].tone` | 3.4 |
| S2 `player_state.unlocks` | 5.3 |
| S3 EoL 상승 verb | 5.4 |
| S4·S5 퀘스트 목록·알림 | 6.x |
| S6 외침 문구 규약 | 2.2, 3.5 |
| S7 클라이언트 버전 | 2.5 |
| S8 `welcome.features` | 미룸 항목, iso spec |
| S9 대화 중 이동 | 0.8, 3.3 |

## Notes

- 이 spec 작성 중 코드·리소스·설정은 바꾸지 않았고 커밋하지 않았다. 가지 통합도 하지 않았다.
- 캡처는 가짜 데이터다. 실제 서버의 엔티티 구성·문장 길이와 다를 수 있다.
- 파티 기능은 보류다. 탭만 감추고 관련 코드는 남긴다.
