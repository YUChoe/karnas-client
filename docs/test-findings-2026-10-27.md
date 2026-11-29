# 실서버 테스트 — 문제 정리

갱신 2026-10-27.

실제 production 서버(`wss://mud.noizze.net`)에 접속해 클라이언트 기능을
end-to-end 로 확인하는 과정에서 드러난 문제를 정리한다. 각 항목은 재현 경로와
근거(로그·스크린샷)를 함께 적는다. 심각도는 사용자 영향과 수정 난도로 매겼다.

확인에 쓴 계정은 `player5426`(SUPERADMIN, faction `ash_knights`)이다. 테스트는
비파괴 범위를 지켰다. 공개 채팅 발화, 아이템 영구 소모, changename, 어드민
쓰기(create/update/delete)는 보내지 않았다.

## 요약

| # | 항목 | 심각도 | 분류 | 책임 | 상태 |
|---|---|---|---|---|---|
| 1 | 대화 침묵 대사 키 `...` 미등록 | 중 | 번역 커버리지 | 클라이언트 | 수정됨 |
| 2 | 미니맵 이모지 아이콘에 지형색이 안 먹음 | 중 | UI/디자인 | 클라이언트 | 수정됨 |
| 3 | 로그인 화면 첫 포커스가 자동로그인 체크박스로 감 | 하 | UX | 클라이언트 | 수정됨 |
| 4 | ~~neutral 몬스터 attack 피드백 부재~~ → 오판 | — | — | — | 해당 없음 |
| 5 | 방 `room_type` 전부 `unknown` | — | 데이터 | 서버/데이터 | 클라이언트 무관 |
| 6 | 테마 부재(기본 회색 UI) | — | 디자인 | — | 별도 작업으로 해결 |
| 7 | 폼/메뉴 화면이 중앙이 아닌 좌상단에 붙음 | 중 | UI/레이아웃 | 클라이언트 | 수정됨 |

갱신 2026-10-28: 재검증과 수정 반영. #1 의 원인은 "번역 키 누락" 이 아니라
서버의 침묵/폴백 대사 키 `...` 가 번역 파일에 미등록이었음(아래 정정). #4 는
클라이언트 버그가 아니었음(오판, 아래 정정).

---

## 1. 대화 침묵 대사 키 `...` 미등록 (중) — 수정됨

NPC/몬스터와 대화(`talk`)하면 서버가 대사를 `{key, params}` 형태로 보내고
클라이언트가 `dialogue.json` 에서 문장으로 바꾼다. 처음에는 "대사 번역 키 누락"
으로 적었으나, 대화 payload 를 전부 덤프해 원인을 정정한다.

정정된 원인: 서버는 대화 스크립트가 없거나 로딩에 실패한 대상에게 폴백 대사로
키 `"..."` 를 보낸다(서버 `game/dialogue.py` 의 `return ["..."]`, 118·136행).
이 `"..."` 는 서버의 표준 침묵/폴백 표현이다. 클라이언트 `dialogue.json` 에 그
키가 없어 `t("...")` 가 "번역 키 없음" 경고를 냈다. 표시는 우연히 `...` 로
같았지만(키를 못 찾으면 키 문자열을 그대로 반환하는 폴백) 경고가 남았다.

재현(수정 전):
1. production 접속·로그인
2. 대화 스크립트 없는 대상(Light Armored Guard, Small Rat 등) 선택 → `talk`
3. 콘솔에 `WARNING: 번역 키 없음: ...`, 대사 영역에 `...`

근거 — 대화 payload 덤프:
```
DIALOGUE_FULL: { ... "lines":[{"key":"...","params":{}}],
                "speaker":{"name":{"en":"Light Armored Guard", ...}} ... }
```
키가 문자 그대로 `"..."` 임을 확인. 서버 `game/dialogue.py` 118·136행이
`return ["..."]`.

수정: `godot/resources/translations/dialogue.json` 에 `"..."` 키를 추가하고
`en`·`ko` 모두 `"..."` 로 두었다. 침묵 표현이므로 문장이 아니라 말줄임 그대로다.

검증: 수정 후 실서버에서 대화 스크립트가 있는 NPC(Smuggler, 관련 키 21개 존재)
와 talk 시 경고 0건. 스크립트 없는 대상의 `...` 침묵 응답도 이제 경고 없이
처리된다. `dialogue.json` 은 278키로 JSON 유효.

남은 점검(선택): 대사 키는 자유 콘텐츠라 `check-contract-coverage.py` 로는
잡히지 않는다. 서버가 쓰는 대사 키 전체와 `dialogue.json` 을 대조하는 별도
커버리지 점검을 두면 다른 누락도 사전에 잡을 수 있다.

---

## 2. 미니맵 이모지 아이콘에 지형색이 안 먹음 (중) — 수정됨

미니맵의 미지형(`unknown`) 셀이 붉은 물음표로 보였다. 색상 로직 버그가 아니라
이모지 글리프의 고유색 때문이다. `Minimap._cell()` 은 지형 아이콘을
`Terrain.icon_of()` 로 얻어 Label 텍스트로 넣었는데, `unknown` 의 아이콘은 이모지
`❓` 이고 이 글리프가 시스템 이모지 폰트에서 붉은색으로 렌더된다.

검증 중 `add_theme_color_override("font_color", ...)` 를 이모지에 걸어도 색이
먹지 않음을 캡처로 확인했다(GL Compatibility + 컬러 이모지 폰트에서는 글리프
고유색을 덮지 못한다). `Terrain.color_of()` 의 회색(`616161`)이 적용되지 않아
붉은 `?` 가 그대로 남았다.

수정: 미니맵 셀을 이모지 아이콘 대신 단색 블록 글리프 `■` 로 바꾸고
`Terrain.color_of()` 를 `font_color` 로 입혔다. 단색 글리프는 색이 먹는다. 작은
셀(22px)에서는 아이콘 세부가 어차피 안 보이므로 색으로 지형을 나타내는 편이
명확하다. 지형 이름은 셀 툴팁이 보완한다. 현재 방 마커 `📍` 는 유지했다.
`Terrain` 의 아이콘 매핑은 그대로 두어 맵 뷰 등 다른 화면에 영향이 없다.

검증: 수정 후 캡처에서 미지형 셀이 회색 블록으로 표시됨(붉은 `?` 해소).
지형 데이터가 채워지면 지형별 색으로 자연히 갈린다.

재현:
1. 게임 진입 후 탐험 화면의 미니맵 관찰
2. 모든 셀이 붉은 `?` (현재 방 `unknown` 이므로 — 항목 5 참조)

근거: 스크린샷 `screenshots/game_explore.png`. 코드 `scenes/main/minimap.gd`
의 `_cell()` 은 `cell.text = Terrain.icon_of(room_type)` 만 하고 색을 지정하지
않는다. `entity_button.gd` 도 종류 아이콘으로 이모지(`👤🐾⚔🧍📦🐭`)를 쓴다.

---

## 3. 로그인 화면 첫 포커스가 자동로그인 체크박스로 감 (하) — 수정됨

로그인 화면이 뜨면 첫 포커스가 Username 입력창이 아니라 "Sign in automatically
next time" 체크박스에 갔다. 체크박스가 가로 전체로 늘어나 있어 포커스 테두리가
행 전체를 둘렀다. 바로 타이핑하려는 사용자의 기대와 어긋났다. 포커스를 명시하지
않으면 엔진이 탭 순서상 임의 컨트롤을 잡은 것이 원인이다.

수정:
- `login.gd` 에 `focus_first()` 추가(Username 입력창에 `grab_focus`).
- `boot.gd` 의 `_show_login()` 에서 `focus_first()` 호출(회원가입 화면의
  `focus_first()` 와 같은 패턴).
- `login.tscn` 의 `RememberCheck` 에 `size_flags_horizontal = 0` 추가해 가로
  확장을 끄고 콘텐츠 폭으로 줄임.

검증: login 씬 단독 실행에서 `gui_get_focus_owner()` 가 `UsernameEdit`,
체크박스 폭이 480(부모 전폭)에서 268(콘텐츠 폭)로 축소됨을 확인.

---

## 4. ~~neutral 몬스터 attack 피드백 부재~~ — 오판, 해당 없음

처음에는 중립(`neutral`) 몬스터를 `attack` 해도 전투에 진입하지 않는 것으로
보고, 거절 피드백 부재를 의심했다. 재검증 결과 클라이언트 버그가 아니었다.

정정: 서버 `combat.py` 의 `_start_combat` 은 대상이 `kind == MONSTER` 이면
disposition 과 무관하게 전투를 시작한다. neutral 도 공격 가능하다. 재검증에서
neutral Small Rat 을 attack 하자 `combat_changed`(empty=false)로 전투에 진입했고,
`flee` 로 `combat.flee_success` 를 받아 정상 이탈했다.

처음에 '미진입' 으로 본 것은 전투 상태(`combat_state`) 수신을 2.5초만 기다린
타이밍 문제였다. 대기를 늘리자 정상 진입이 관측됐다. 클라이언트의 attack 버튼
표시(disposition 무관)와 전투 진입 모두 서버 계약과 일치한다. 수정 불필요.
현재 동작이 계약·설계와 어긋나지 않는다. 수정 불필요.

---

## 5. 방 `room_type` 전부 `unknown` (데이터 — 클라이언트 아님)

방문한 모든 방의 `room_type` 이 `unknown` 이라 미니맵이 전부 미지형으로 그려진다.
클라이언트 문제가 아니다. 서버 저장소 `terrain.gd` 주석과 README 가 이미 기록한
상태다(DB 의 방 전체가 `room_type = 'unknown'`, 채우는 경로가 어드민 `create_room`
뿐). 데이터가 채워지면 클라이언트는 그대로 동작한다.

근거: 로그의 `pos=(-3,0)` 등 모든 방에서 지형 미표기, 스크린샷의 미니맵 전부 `?`.
항목 2(이모지 붉은색)와 겹쳐 미니맵이 온통 붉은 물음표로 보이는 인상을 키운다.

조치: 서버/데이터 쪽 작업이다. 클라이언트 변경 불필요.

---

## 6. 테마 부재 — 이번 작업으로 해결

리뷰 시점에 테마 리소스가 없어 모든 화면이 Godot 기본 회색 UI 였다. 판타지 MUD
설정과 톤이 맞지 않았다. 이번에 중앙 테마(`resources/theme/theme.tres`)를 도입하고
`project.godot` 에 전역 등록해 해결했다. 실서버 접속으로 로그인·탐험·캐릭터·
인벤토리·읽기·대화·설정·어드민 화면 모두에 일관 적용됨을 확인했다.

남은 디자인 작업(이번 범위 밖): 외부 폰트 도입, 이모지→스프라이트 교체(항목 2),
씬별 `theme_override_constants` 간격 토큰 통일.

---

## 7. 폼/메뉴 화면이 중앙이 아닌 좌상단에 붙음 (중) — 수정됨

로그인·회원가입·설정 화면이 1280×720 영역의 좌상단에 붙어 보였다. 폼/메뉴형
화면은 중앙에 모이는 것이 자연스러운데 그렇지 못했다.

원인: 화면들을 담는 `Screens` 가 `VBoxContainer` 이고, 각 화면 루트도
`VBoxContainer` 인데 `size_flags_horizontal` 이 미지정(좌측)이고 세로 배치도
상단이라 콘텐츠가 좌상단에 쏠렸다. 탐험(main)처럼 영역을 꽉 쓰는 화면은 문제가
드러나지 않았고, 콘텐츠가 작은 폼 화면에서 두드러졌다.

수정: 폼/메뉴형 화면 루트에 두 속성을 추가했다(`.gd` 변경 없음).
- `size_flags_horizontal = 4`(SHRINK_CENTER) — 가로 중앙
- `alignment = 1`(ALIGNMENT_CENTER) — 세로 중앙

대상: `login.tscn`, `register.tscn`, `settings.tscn`.

정보/대시보드형(main, admin, inventory, status, combat, reading, dialogue)은
상단·좌측 정렬 또는 전체 채움이 표준이라 건드리지 않았다. 캡처에서 겹침이나
영역 이탈 같은 결함은 없었다.

검증: boot 의 컨테이너 체인(Margin24 > VBox > ScrollContainer > Screens)을
재현해 세 화면을 캡처, 모두 가로·세로 중앙 정렬됨을 확인했다.

---

## 확인하지 못한 기능

서버 상태에 부작용을 내거나 자격이 없어 확인하지 못한 것:

- 전투 화면 렌더: hostile 몬스터가 필요하나 방문 영역(castle 서쪽·숲)에 neutral
  만 있었다. 이동이 스태미나를 소모(`system.stamina_exhausted` 로 확인)해 자동
  탐색 범위가 제한됐다. 월드 지도는 어드민 자격이 없어 못 봤다.
- 어드민 list/get/map/stats/CRUD: admin 전용 username/password 미보유. 접속·
  welcome·채널 검증·인증 전 UI 까지만 확인.
- chat 발화, changename, 아이템 use(영구 소모): 공개·비가역이라 미전송.

## 정상 확인된 기능 (참고)

연결/welcome/자동로그인/스냅샷, who, look 재동기화, move(스태미나 메커니즘 포함),
read(DB 콘텐츠 렌더), equip/unequip(가역), talk(대화 진입), emote, 캐릭터·인벤토리
화면 데이터 표시, Gold Coin ×2 스택 묶음, 어드민 채널 접속·인증 전 UI. 모든 화면에
새 테마 일관 적용.
