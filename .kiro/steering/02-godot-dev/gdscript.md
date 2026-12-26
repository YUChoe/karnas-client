# GDScript 규칙

`godot-client` 스펙의 Task 1.1 과 12 에 흩어져 있던 규칙을 모았다. 저장소 분리
(2026-08-18) 때 옮겼다.

## 정적 타입

모든 선언에 타입을 붙인다. `project.godot` 의 `[debug]` 가 경고를 오류로 올려
파스 단계에서 막는다.

| 항목 | 수준 |
|---|---|
| `untyped_declaration` | 2 (오류) |
| `unsafe_property_access` | 2 (오류) |
| `unsafe_method_access` | 2 (오류) |
| `unsafe_cast` | 2 (오류) |
| `unsafe_call_argument` | 1 (경고) |
| `return_value_discarded` | 1 (경고) |

뒤의 둘을 경고로 둔 것은 `JSON.parse_string` 결과가 전부 Variant 인 디스패처
경계에서 과도하게 걸리기 때문이다.

타입을 붙이면 런타임 오류가 파스 오류로 바뀐다. `var n: int = "문자열"` 은
`--check-only` 에서 잡힌다. 붙이지 않으면 실행할 때까지 알 수 없다.

전역 스위치는 없다. `debug/gdscript/warnings/*` 항목을 하나씩 지정한다.

4.7 은 `is` 로 좁힌 뒤의 `as` 캐스트를 안전하지 않다고 본다. 지역 변수에 담아 형을
확정한다. 4.2 에서 통했던 `if v is Dictionary and (v as Dictionary).has(k)` 가
그래서 걸린다.

## 검사와 테스트

GDScript 런타임 오류는 프로세스를 죽이지 않고 해당 함수만 버린다. 헤드리스
실행의 종료 코드를 게이트로 쓸 수 없다. 정적 타입과 경고 승격으로 파스 시점에
잡는 것이 그 대신이다.

```bash
bash scripts/godot-check.sh    # 스크립트별 파스와 타입
bash scripts/godot-test.sh     # 단위 테스트
```

bash 에서 Godot 출력을 `$(...)` 나 파이프(`| tail` 등)로 받지 말고 파일로 받는다
(`godot ... > "$f" 2>&1`). 이 환경에서는 그렇게 받으면 Godot 이 8~12초 느려진다.
`godot-check.sh` 는 기본으로 프로세스 하나가 모든 스크립트를 검사한다
(`godot/tools/check/check_scripts.gd`). `--per-file` 은 스크립트마다 `--check-only` 를
`CHECK_JOBS`(기본 8)개씩 병렬로 돌리는 옛 검사이고, `--both` 는 둘을 돌려 판정이 다르면
실패한다(GitHub Actions). 두 검사가 같은 종류의 오류를 잡는지는
`bash scripts/dev/check-equivalence.sh` 가 비교한다.

테스트는 `godot/tests/cases/test_*.gd` 에 두고 `TestCase` 를 상속해 `test_`
메서드를 둔다. gdUnit4 나 GUT 를 쓰지 않는다. 둘 다 저장소 밖에서 받아
`addons/` 에 넣어야 하고, 필요한 검증이 씬 트리도 목도 필요 없는 순수 로직이다.

## 콜드 캐시

`.godot` 가 없는 상태에서 `--editor --quit` 을 돌리면 파스 오류가 쏟아진다.
코드 문제가 아니다. `class_name` 전역 클래스 등록이
`.godot/global_script_class_cache.cfg` 에 들어가는데, `--quit` 은 첫 프레임에
종료하므로 파일 시스템 스캔이 끊겨 캐시가 만들어지지 않는다.

`--import` 를 쓰면 스캔이 끝까지 간다. 두 스크립트가 캐시가 없으면 먼저 그것을
돌린다.

Orca 가 새 작업 공간을 만들 때 `orca.yaml` 의 setup 으로 `scripts/dev/setup-worktree.sh`
를 돌려 `--import` 를 미리 해 둔다(첫 임포트가 깨지면 캐시를 지우고 한 번 더).
출력은 `setup-worktree.log` 에 남는다. `.godot` 가 없는 작업 공간에서는 손으로 돌린다.

```bash
bash scripts/dev/setup-worktree.sh
```

## 파일

한 스크립트는 500행을 넘지 않는다. `test_quality.gd` 가 강제한다.

파일은 LF 와 UTF-8 이다.

`*.gd.uid` 는 추적한다. 4.4 이후 편집기가 스크립트마다 만들며 리소스 참조를 경로가
아닌 안정된 식별자로 묶는다. 빠뜨리면 다시 만들어질 때 식별자가 바뀌고 그것을
가리키던 씬의 참조가 끊긴다.

## 자유 문자 입력

계약이 정한 자리에만 둔다. 채팅, 로그인과 회원가입의 계정 항목, `changename` 의
새 이름, 어드민 패널의 폼 값이다. 어드민은 편집 도구이므로 별도로 다룬다.

명령어 입력창을 두지 않는다. 대상 지정은 uuid 이며 번호를 입력받지 않는다.
`test_quality.gd` 가 씬 파일을 훑어 확인한다.

## 문구

영어 문구는 영국 철자를 쓴다. `test_quality.gd` 가 미국 철자 목록을 대조한다.

서버가 보내는 것은 번역 키다. 문장을 만드는 것은 클라이언트다. 키는
`resources/translations/*.json` 에 있고 `en` 과 `ko` 를 모두 갖춰야 한다. NPC 대사(`npc.<슬러그>.…`)와
퀘스트 제목(`quest.…`)은 여기 두지 않는다. 서버 콘텐츠 루트의 묶음 원본에 쓰고 접속 때 내려받는다.

## 계약

프로토콜 계약은 서버 저장소의 `docs/protocol/` 이 유일한 기준이다. 계약이
바뀌면 `scripts/net/protocol.gd` 를 먼저 고친다.

계약에 없는 `type` 은 무시하고 경고만 남긴다. 상위 버전 서버와의 호환을 위한
규칙이므로 목록에 없다는 이유로 연결을 끊지 않는다.

```bash
python scripts/check-contract-coverage.py
```

계약 문서와 `protocol.gd` 를 대조한다. 서버 저장소의
`check_protocol_consistency.py` 가 계약과 서버 구현을 대조하므로 이것이 남은 한
변을 덮는다.
