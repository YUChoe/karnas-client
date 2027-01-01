# NPC 그림 (item 174)

이름 있는 NPC 는 하늘색 기본 도형 대신 플레이어와 같은 3D 인물로 그려집니다. 플레이어는 실행 중에 굽지만(`Look3DBaker`),
NPC 는 굽기 도구가 같은 굽기 코드로 **미리** 구워 저장소에 둡니다. 실행 중 굽기도 서버 변경도 없습니다.

## 어떻게 동작하나

1. 서버가 NPC 엔티티에 보내는 그림 열쇠 `sprite`(`npc/<npc_key>`, 템플릿은 `monster/<template_id>`)를 그대로 씁니다.
   (`docs/protocol/entities.md` "그림 열쇠" 는 서버 저장소의 계약입니다.)
2. `EntitySprites.PATHS` 가 열쇠 → 구운 그림 경로 표입니다. 표는 도구가 만든 `scripts/room/npc_sheet_paths.gd`(`NpcSheetPaths`)입니다.
   표에 없는 열쇠는 지금처럼 기본 도형입니다(대체 순서 `sprite` → `sprite_template` → 기본 열쇠는 그대로).
3. 방(`RoomActors`)과 전투(`CombatStage`)가 엔티티 그림이 표에 있으면 `NpcSheet` 의 칸을 그립니다. 플레이어용 표시
   (발밑 파란 고리, 파란 이름표 색)는 붙지 않습니다.

그림 한 장(`assets/npc_sheets/<열쇠>.png`, 지금 288x960)의 짜임은 `NpcSheet` 가 정합니다.

| 묶음 | 줄 | 칸 크기(px) | 화면 크기 |
|---|---|---|---|
| 방 | 대각선 4줄(남동, 남서, 북서, 북동) | 108x144(1.5배로 굽기) | 72x96, 방 화면 1배 |
| 전투 | 남동, 남서 2줄(적은 남동, 우리 편은 남서) | 144x192(2배로 굽기) | 72x96, 전투 화면 2배 |

줄마다 서기 2장이 가로로 놓입니다(플레이어의 서기와 같은 장 수, 같은 1.6초 한 바퀴). 걷기·쉬기·공격·맞음·쓰러짐 동작은
없습니다. 걷는 NPC 는 미끄러지며 걷는 방향을 봅니다. 전투에서 쓰러지면 옅게 그립니다.

키는 플레이어와 같습니다. 한 칸의 화면 크기가 3D 외형과 같은 72x96 이고 캐릭터 키 1.0 = 60px 입니다
(`PropScales.CHARACTER_PX`). 사물 크기 배율표는 그대로 맞습니다.

## 데이터 파일 하나: `godot/resources/looks/npc_looks.json`

`roles` 는 역할 묶음(플레이어 외형 13키 + 착용 장비 외형), `sprites` 는 그림 열쇠별 NPC 입니다.

```json
"roles": {
  "soldier": {"look": {13키}, "gear": {}}
},
"sprites": {
  "npc/sergeant_bran": {"role": "soldier", "look": {"hair": "hair_crop", "hair_c": "hc_dark_grey"}},
  "npc/sentry_rolf": {"role": "soldier", "look": {"hair": "hair_buzz"}, "gear": {"head": "metal"}}
}
```

- NPC 의 모습 = 역할의 `look` 위에 NPC 의 `look`(덮어쓸 키만)을 덮은 것입니다.
- 장비 외형 `gear` 는 칸(`head`, `chest`, `left_arm`, `right_arm`, `legs`, `feet`) → 재질(`metal`, `leather`, `cloth`)입니다.
  NPC 에 `gear` 를 적으면 역할의 `gear` 를 통째로 바꿉니다(`{}` 는 장비 없음).
- 값은 `resources/looks/catalog.json` 의 id 입니다. 3D 모양이 없는 값은 플레이어와 똑같이 가까운 모양으로 그려집니다
  (`Look3DFallback`). 모르는 id 는 도구와 시험(`test_npc_sheet.gd`)이 잡습니다.
- 한 NPC 는 한 줄로 적습니다.

### 현재 값(1단계)

| 역할 | 쓰임 |
|---|---|
| `soldier` | 병사. 십장 브란, 파수병 롤프 |
| `merchant` | 상인. 잡화상 넬, 경매인 오스릭 |
| `monk` | 수도사. 마르쿠스 수도사 |
| `officer` | 기사단 장교(흉갑). 기사단 부관 |
| `hunter` | 사냥꾼(가죽 갑옷). 사냥터지기 오윈 |
| `heavy_guard` | 중갑 경비병(머리·몸·팔·다리·발 모두 금속). 중장 경비병 |
| `drifter` | 떠돌이(기운 옷, 해진 팔·다리, 발 싸개). 난민, 항구 안내인 |
| `labourer` | 일꾼(셔츠, 걷은 소매, 손 싸개). 요새 일꾼 |
| `smith` | 대장장이·무기 손질꾼(가죽 흉갑·팔 가리개, 가죽 장갑). 알드릭, 토린 |
| `healer` | 치료사(흰 두름 옷, 걷은 소매, 긴 치마). 이델 |

## 새 NPC 를 늘리려면

1. `npc_looks.json` 의 `sprites` 에 한 줄을 더합니다. 열쇠는 서버가 보내는 `sprite` 와 같습니다(`npc/<npc_key>`).
   맞는 역할이 없으면 `roles` 에 한 줄을 더합니다.
2. 도구를 돌립니다. 창이 뜹니다(헤드리스에서는 그릴 수 없습니다).

   ```bash
   bash scripts/dev/bake-npc.sh                  # 모든 NPC
   bash scripts/dev/bake-npc.sh npc/sentry_rolf  # 그 NPC 만 다시(경로 표는 늘 전체를 다시 씁니다)
   bash scripts/dev/bake-npc.sh --faces          # 얼굴 초상만
   ```

   `godot/assets/npc_sheets/<열쇠>.png`, 얼굴 `<열쇠>@face.webp`, 두 그림의 `.import`, `godot/scripts/room/npc_sheet_paths.gd` 가 만들어집니다.
   (직접 돌리려면 `godot --path godot --script res://tools/npc_bake/npc_bake.gd -- [열쇠...]` 뒤에 `--headless --import`.)
3. 새 파일(`.png`, `.webp`, `.import`, `.gd.uid` 포함)과 `npc_looks.json`, `npc_sheet_paths.gd` 를 커밋합니다. 시험이 데이터와 경로 표와
   그림 파일이 서로 맞는지, 그림 크기가 굽기 규격(`Look3DBaker.LAYOUTS`)과 맞는지, 칸이 비지 않았는지 확인합니다.

굽기 규격(칸 크기, 줄, 3D 자산)이 바뀌면 모든 NPC 를 다시 굽습니다. 규격이 바뀌면 시험이 그림 크기로 알려 줍니다.

그림 한 장은 약 80KB(PNG)입니다. NPC 30명이면 약 2.5MB 입니다.

### 얼굴 초상

같은 도구가 NPC 마다 머리·어깨 그림(`<열쇠>@face.webp`, 256x256)을 플레이어의 얼굴과 같은 규격(`Look3DBaker.FACE`)으로 굽습니다.
화면은 `Faces.face_of(엔티티)` 로만 얼굴을 찾습니다. 방에서 그려지는 그림과 같은 열쇠를 쓰므로 이름 있는 NPC 에 그림이 없으면
템플릿의 얼굴이 나오고, 둘 다 없으면(짐승, 사물) 얼굴이 없습니다. 저장소에는 무손실로 두고 임포트에서 손실 압축해
빌드에는 한 장에 약 7KB 가 들어갑니다. 외형을 바꾸면 몸 그림과 얼굴을 함께 다시 굽습니다.

## 3단계: 앉기·눕기·날 갈기 자세(posture-text)

설명에 앉거나 누웠다고 적힌 NPC 를 그 자세로 그립니다. 서버가 몬스터 엔티티에 `pose`(자세 이름)와, 막는 가구에 앉을 때
`seat`(같은 방 `layout.props[].id`)를 보냅니다(서버 `docs/protocol/entities.md` monster). 값은 몬스터 행 `properties.pose`·
`properties.seat` 입니다.

- 자세 표는 `godot/scripts/room/npc_poses.gd`(`NpcPoses.POSES`)입니다. 지금 `sit`(앉기, `Sitting_Idle`), `lie`(눕기, 선 자세를
  등이 바닥에 닿게 눕히고 오른팔은 배 위에), `hone`(무릎 꿇고 날 갈기, `Fixing_Kneeling`), `sit_ground`(땅바닥에 앉아 무릎 세우기),
  `sleep_wall`(벽에 기대어 잠들기), `pray`(무릎 꿇고 손 모으기), `squat`(쪼그려 앉기, `Crouch_Idle_Loop`), `beat`(무릎 꿇고 빨래
  두드리기), `kneel`(표에만, 구운 그림 없음)입니다. 바닥에 닿는 자세는 `floor_y`(가장 낮은 뼈나 `floor_bone` 의 바닥 위 높이)로 맞춥니다.
- 그림 열쇠마다 서버가 보낼 수 있는 자세만 `npc_looks.json` 의 `sprites.<열쇠>.poses` 에 적고 굽습니다. 손에 든 것(`props`:
  `sword_planted`, `sword_knees`, `axe_hone`, `sword_hone`, `laundry`, `bundle`)은 굽기 도구가 도형으로 짓습니다(무기 3D 자산이 없습니다).

  ```json
  "monster/template_mercenary": {"role": "soldier", "poses": {"sit": {"props": ["sword_knees"]}, "hone": {"props": ["axe_hone"]}}}
  ```

  ```bash
  bash scripts/dev/bake-npc.sh --poses monster/template_mercenary   # 자세 그림만(선 그림은 다시 굽지 않는다)
  ```

  `assets/npc_sheets/<열쇠>@<자세>.png` 와 `npc_sheet_paths.gd` 의 `POSES` 가 만들어집니다. 한 장은 방 대각선 4줄 x 자세 장 수이고
  줄은 칸 축(동·남·서·북)으로 굽습니다(가구가 칸 축으로 놓입니다). 한 장 20~40KB 입니다.
- 가구 위 자리는 `NpcPoses.SEATS`(사물 그림 → 자세 → 화면 px 자리·높이·방향)입니다. 사물은 `seat` 가 있으면 그 사물, 없으면 NPC 칸에
  놓인 사물이고, 표에 없으면 바닥 자세입니다. 새 가구는 여기에 한 줄을 더하고 `tools/capture` 로 찍어 맞춥니다.
- 고리·이름표·누름 상자는 가구 자리를 따릅니다. 같은 칸의 방 사물은 자세 NPC 보다 먼저 그립니다.
- 선 그림으로 그리는 때: `pose` 가 없거나 모르는 이름, 그 열쇠에 구운 자세 그림이 없음, 걷는 중, 전투 화면. 옛 클라이언트는
  `pose`·`seat` 를 모르므로 지금처럼 선 그림입니다. 걷는 NPC 에는 `pose` 를 주지 않습니다.
- `python scripts/check-contract-coverage.py` 의 "NPC 자세" 줄이 서버 계획·시험 콘텐츠의 `pose` 값이 이 표에 있고 그 행의 그림 열쇠에
  구운 자세 그림이 있는지 봅니다.
- 캡처: `tools/capture/scenarios/npc-poses.json`(세 방), `npc-poses-checks.json`(모든 출구에서 걸어가 말 걸기, 패드 대상, 전투),
  `npc-poses-night-en.json`. 자세를 보내는 서버가 필요합니다.
- 배경 인물(말을 걸 수 없는 방 사물): `resources/looks/figure_props.json` 의 외형을 자세로 구워 `assets/figures/` 에 둡니다.
  `prop/sleeper_mat_<a|b|c>_<e|s>`(짚자리에 누운 사람), `prop/sleeper_wall_<b|c>_<e|s>`(벽에 기대어 잠든 사람), 같은 도구가
  도형으로 짓는 `prop/plank_screen_<e|s>`(판자 가림막)입니다. 방 배치(`layout.props`)에 다른 사물처럼 넣습니다.

  ```bash
  bash scripts/dev/bake-npc.sh --figures
  ```

## 2단계: 무명 템플릿 11종(완료)

무명 템플릿(`monster/template_<id>`)도 같은 방식으로 열쇠 한 줄입니다. 열쇠는 서버 `content/monsters/` 의 사람형 11종과
같습니다. 같은 템플릿에서 나온 몬스터는 모두 같은 그림이므로(무작위 없음) 템플릿마다 머리·수염·피부·옷 색·장비를
달리 줘 서로 구분되게 했습니다. 그림은 역할 위에 템플릿의 `look`/`gear` 를 덮은 것입니다.

| 그림 열쇠 | 역할 | 템플릿 값 |
|---|---|---|
| `monster/template_town_guard` | `soldier` | 짧은 머리, 검은 머리칼, 수염 자국, 남색 윗옷, 투구와 가죽 흉갑 |
| `monster/template_square_guard` | `soldier` | 넘긴 머리, 콧수염, 포도주색 윗옷, 투구 |
| `monster/template_fort_soldier` | `soldier` | 역할 그대로에 잿빛 윗옷, 밝은 피부 |
| `monster/template_light_armored_guard` | `soldier` | 까까머리, 턱수염, 숲색 윗옷, 가죽 흉갑·다리·발 |
| `monster/template_mercenary` | `soldier` | 헝클어진 붉은 머리, 덥수룩한 수염, 끈 맨 윗옷, 감은 팔, 가죽 흉갑·왼팔 |
| `monster/template_heavy_armored_guard` | `heavy_guard` | 역할 그대로(전신 금속) |
| `monster/template_town_merchant` | `merchant` | 밀짚색 머리, 염소수염, 자주색 윗옷 |
| `monster/template_crypt_keeper` | `monk` | 민머리, 긴 수염, 흰 피부, 검은 승복 |
| `monster/template_refugee` | `drifter` | 역할 그대로 |
| `monster/template_harbor_guide` | `drifter` | 바람 맞은 은빛 머리, 청록 망토, 감은 다리 |
| `monster/template_fort_worker` | `labourer` | 역할 그대로 |

걷는 템플릿(경비·용병)은 방에서 걸음 방향(대각선 4개)에 맞는 줄의 서기 장을 그립니다(`RoomActors.pose_of`).
배회를 켠 이름 있는 NPC(`npc/villager_lark`)도 같습니다. 서버가 `entity_move` 를 보내면 몬스터와 같은 걸음 보간으로
걷고, 걷는 중에도 그려진 자리를 누르거나 패드로 골라 말을 걸 수 있습니다(`test_named_npc_walk.gd`).
걸은 적이 없는 NPC 는 서버의 `facing` 쪽을, 없으면 방 배치로 정한 쪽을 봅니다(`NpcFacing`). 말을 걸면 선 NPC 는 나를
돌아보고 대화가 끝나면 3초 뒤 돌아갑니다(`RoomFacing`). 자세 그림이 있는 NPC 는 돌리지 않습니다.
전투 화면(`CombatStage`)은 같은 열쇠의 전투 칸(남동·남서)을 씁니다.

주의: 같은 템플릿에서 나온 몬스터는 모두 같은 그림입니다. 적대 사람형의 무기 표식(도형에만 있음)은 그림에서는 안 보입니다.

## 라이선스

모델·텍스처·동작은 Quaternius 의 무료(Standard) 팩 셋(Universal Base Characters, Modular Character Outfits - Fantasy,
Universal Animation Library, 모두 팩 안 라이선스 파일이 CC0 1.0)에서 고친 `godot/assets/look3d/` 입니다. 구운 그림은 그
파생물이라 같은 라이선스(CC0 1.0)로 보고, 출처와 받은 날짜는 `godot/assets/look3d/CREDITS.md` 와 같습니다.
`godot/assets/npc_sheets/CREDITS.md` 가 이 폴더의 표기를 두고, `scripts/collect-licenses.py` 가 빌드의 `THIRD_PARTY.md` 에
모읍니다. 사이트(quaternius.com)의 QAL v1.0 표기 건은 `godot/assets/look3d/CREDITS.md` 의 "라이선스 판에 대해" 와 같습니다.

## 청록 도형으로 보일 때 (item 211)

방 화면에서 NPC 가 청록 같은 단색 도형이면 그림이 없는 것이 아니라 서버가 템플릿 열쇠를 보내지 못한 경우가 많습니다.
서버는 몬스터 행의 `properties.template_id` 와 `npc_key` 가 모두 비면 `default/monster_<관계>` 를 보내고, 클라이언트에는
그 열쇠의 그림이 없어 기본 도형으로 그립니다(중립은 청록). 2026-12-21 광장 경비병이 이 경우였습니다. 운영 DB 의 옛 행에
`template_id` 가 없었습니다. 클라이언트에서 이름으로 그림을 고르는 우회는 두지 않습니다(계약은 열쇠만 정합니다).

- 서버 템플릿(`monsters/*.json` 의 `template_id`)마다 `monster/<template_id>` 그림이 구운 그림 표나 기본 도형 표에 있는지는
  `python scripts/check-contract-coverage.py <서버 저장소>`(check.sh 에 들어 있음)의 "몬스터 템플릿 그림" 줄이 봅니다.
- 템플릿이 시험 DB 어디에도 서 있지 않으면 `tools/capture` 장면의 `setup.spawn` 으로 방에 더해 찍습니다.
  `tools/capture/scenarios/npc-templates-all.json` 이 무명 템플릿 11종을 방 화면에서 한 번씩 찍습니다.
