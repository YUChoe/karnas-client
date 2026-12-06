# 대화 도구

NPC 대사를 편집해 서버의 Lua 와 대사 묶음 원본을 함께 만든다. 개발용이며
게임 빌드에 넣지 않는다.

## 왜 만들었나

대사는 두 파일로 갈라져 있다. 분기 구조와 번역 키는 서버의
`configs/dialogues/*.lua` 에, 문장은 콘텐츠 루트의 `translations/dialogue.json`
(`KARNAS_CONTENT_DIR`, 없으면 서버 저장소 `configs`)에 있다. 클라이언트는 접속할 때 이
문장을 서버 대사 묶음으로 내려받는다. 이 저장소와 실행 파일에는 NPC 대사 문장을 두지
않는다(content-download, item 54. 옛 `resources/translations/dialogue.json` 은 지웠다).

손으로 쓰면 어긋난다. 키를 Lua 에만 넣고 문장을 빠뜨리면 화면에 번역 키가 그대로
나온다. 한쪽만 고칠 수 없게 하는 것이 이 도구의 존재 이유다.

## 쓰는 법

편집기에서 `tools/dialogue/dialogue_tool.tscn` 을 열어 실행한다.

1. 슬러그·NPC ID·이름을 넣고 새로 만든다
2. 분기를 더하고 분기마다 대사와 선택지를 넣는다
3. 선택지가 어느 분기로 가는지 고른다. 대화를 끝내는 선택지는 "종료" 를 켠다
4. 검사를 눌러 오류와 생성될 Lua 를 본다
5. 내보내기를 누른다

내보내기는 검사를 통과해야 진행한다. 오류가 있는 채로 나가면 두 저장소가 어긋난
채 커밋되고, 그것을 막는 것이 목적이기 때문이다.

문서는 `tools/dialogue/documents/<슬러그>.json` 에 남는다. 대사 문장을 담으므로 git 에
넣지 않는다(`.gitignore`).

서버 저장소는 형제 디렉터리에서 찾는다. 다른 곳에 있으면 `SERVER_REPO` 로
지정한다. `check-contract-coverage.py` 와 같은 규칙이다.

## 키 규칙

`npc.<슬러그>.<분기>.text.<번호>` 와 `npc.<슬러그>.<분기>.choice.<번호>` 다.
번호는 1부터다.

종료 선택지는 공용 키 `npc.dialogue.farewell` 을 쓴다. 여러 NPC 가 나눠 쓰므로
도구가 그 문장을 만들지 않는다. 이 키와 침묵 키 `...` 은 묶음 키 규칙 밖이라 실행 파일
`resources/translations/npc.json` 에 있다. 한 NPC 를 내보낼 때 다른 NPC 의 문장을 덮으면
안 된다.

## 분기가 여러 겹일 수 있는 이유

서버의 `on_choice(choice_number, ctx)` 는 선택 번호만 받는다. 지금 어느 분기에
있는지는 모른다. 그래서 손으로 쓴 기존 스크립트들은 선택 번호 하나를 통째로 한
분기에 묶어 썼고, 같은 번호를 다른 분기에서 다시 쓸 수 없었다.

`ctx.dialogue.choice_entity` 가 그 순간 보여 준 선택지를 담고 있다. 고른 항목의
번역 키를 알 수 있고 그 키는 분기마다 다르다. 그래서 생성기는 키를 그대로 경로표의
열쇠로 쓴다.

```lua
local ROUTES = {
    ["npc.probe_guard.intro.choice.1"] = "duty",
    ["npc.probe_guard.duty.choice.1"] = "intro",
}
```

문자열을 자를 필요도, 진행 상태를 저장할 필요도 없다. 같은 1번이 intro 에서는
duty 로, duty 에서는 intro 로 간다.

## 기존 19개는 읽어들이지 않는다

손으로 쓴 구조가 제각각이라 파서를 만드는 값이 크다. 새로 만드는 NPC 부터 도구를
쓰고 기존 것은 필요할 때 옮긴다.

생성한 파일에는 `-- generated-by: dialogue-tool` 표식이 있다. 손으로 고친 것과
구별하기 위해서다.

## 검사가 잡는 것

| 항목 | 판정 |
|---|---|
| 슬러그·분기 이름이 소문자·숫자·밑줄인가 | 오류 |
| 시작 분기 `intro` 가 있는가 | 오류 |
| 분기에 대사가 있는가 | 오류 |
| 두 언어 문장이 모두 있는가 | 오류 |
| 선택지가 이어질 분기를 정했는가 | 오류 |
| 그 분기가 있는가 | 오류 |
| 시작 분기에서 닿을 수 있는가 | 오류 |
| 앞서 지난 분기로 돌아오는가 | 경고 |
| 선택지 없이 끝나는가 | 경고 |

돌아오는 것은 흔한 구성이므로 생성을 막지 않는다.

## 파일

| 파일 | 하는 일 |
|---|---|
| `dialogue_model.gd` | 문서 구조, 번역 키, 검사 |
| `dialogue_lua.gd` | Lua 생성 |
| `dialogue_io.gd` | 문서 읽기·쓰기, 두 저장소로 내보내기 |
| `dialogue_tool.gd` / `.tscn` | 화면 |
| `dialogue_tool_row.gd` | 대사·선택지 줄 위젯 |

`tests/cases/test_dialogue_tool.gd` 가 검사와 생성을 붙잡는다. 화면은 헤드리스로
볼 수 없으므로 순수 로직만 테스트한다.
