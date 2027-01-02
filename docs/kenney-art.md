# Kenney 그림 등록표 (item 113 단계 2)

그림 팩은 `godot/assets/kenney/{library,farm,dungeon}/` 에 192×384 로 줄여 둔다(원본 256×512).
출처와 라이선스(CC0)는 `godot/assets/kenney/CREDITS.md`, `LICENSE.txt`.

```bash
python tools/kenney-resize.py --library <library zip> --farm <farm zip> --dungeon <dungeon zip>
```

`kenney_art.gd`, `wall_sets.gd` 에 쓴 `<팩>/<이름>` 참조만 줄여 넣는다. 새 그림은 등록표에 쓰고 이 스크립트를 다시 돌린다.

야외 팩(Kenney Isometric Landscape, OpenGameArt rubberduck 의 CC0 자연물)은 따로 만든다.
결과는 `godot/assets/kenney/landscape/`, `godot/assets/oga/{trees,grassland,stylized_grassland,cave_extras}/`
이고 출처·라이선스는 각 폴더의 `CREDITS.md`, `LICENSE.txt` 다.

```bash
python tools/outdoor-resize.py --src <받은 팩을 압축 푼 폴더들의 부모>
```

그림 크기는 팩마다 다르다. `KenneyArt.draw` 는 그림 크기의 절반으로 그리고, 그림 아래 가운데에서
24(그린 크기 기준) 위를 칸 중심에 놓는다. 미니어처 192x384 는 지금과 같은 96x192 다.

## 벽 세트(`WallSets.SETS`)

| walls.style | 조각 | 쓰임 |
|---|---|---|
| stone | stoneWall / 모서리 stoneWallCorner / 출구 stoneWallArchway / 성문 바닥(`gate`)의 출구 stoneWallGate / 앞벽 stoneWallHalf | 서버가 이미 보내는 `stone`. 서버 데이터 변경 없음 |
| stone_ruin | stoneWallAged·Broken·Hole 등을 섞음 / 앞벽 stoneWallTop·Half·BrokenLeft | 폐허용 새 값 |
| sandstone_books | 책장 벽 + 모서리 stoneWallCorner | 모서리 칸은 돌 모서리 조각을 책장 벽 위에 얹는다 |
| cave | 바위 벽 rockWall, 굴 입구 rockMouth, 앞턱 rockLedge | 자연 굴. 조각은 `RockWalls` 가 고른다(아래 "동굴의 바위") |
| crag | cave 와 같은 조각 | 바위 절벽이 한쪽에만 있는 바깥 방. 뒤쪽 벽은 막힌 칸 덩어리(4방향으로 이어진 두 칸 이상)와의 경계에만 서고 방 둘레는 비운다. 앞턱은 cave 와 같다 |
| wood, wood_old, fence | 농장 판자·울타리 | 기존 |

벽 층 사물(`prop/stone_window`, `stone_window_bars`, `stone_hole`, `stone_column`)은 벽 줄(북 `_s`, 서 `_e`)의 같은 칸 조각을 대신한다.

큰 성문(`prop/great_gate`)은 벽 층 사물이지만 그림 한 장이 벽 다섯 칸을 대신한다(`KenneyArt.PROPS` 의 `span` 5). 출구 칸에 놓고
서쪽 벽은 `_e`, 북쪽 벽은 `_s` 를 쓴다. 벽의 약 1.5배 높이의 몸채에 두 칸 너비의 아치 통로가 있고, 철 띠를 두른 문짝은 성 밖으로
90도 열려 있고(경첩은 통로의 바깥 모서리. 가까운 문짝은 벽에 가려 먼 쪽 하나만 보인다), 쇠창살은 들려 있다. 그림은 이미 다 자란 높이라 `WALL_SCALE` 로 늘리지 않는다. 지나가는 칸은 그림과 무관하게 서버의 출구
한 칸이다. 통로로는 출구 줄과 양옆 줄의 방 안 길(`ground`)이 두 칸 밖까지 이어져 보인다(`WallSets.gate_ground`). 가운데 칸 좌우로 두 칸이
모두 벽이어야 하므로 모서리에서 두 칸 안쪽의 출구에는 쓰지 않는다. 남·동쪽은 낮은 앞벽이라 쓸 수 없다.
새로 받은 그림은 없다. `python tools/gate-art.py` 가 stoneWall 과 farm/woodWall 에서 면을 떼어 쌓는다.

## 바닥(`KenneyArt.FLOORS`)

building, stone, castle, gate, archive, crypt → dungeon/stone. ruins → dungeon/stoneUneven.
cave → den/rockFloor(아래 "동굴의 바위". 칸마다 다른 조각이라 `RockWalls.floor_ref` 가 파일을 정한다).

야외 값은 Kenney Isometric Landscape 블록의 윗면(192x96)이다. 블록이 단색이라 `tint` 를 곱해
지형 고유색(`Terrain`, 미니맵 색)에 가깝게 맞춘다.

| floor | 타일 | tint |
|---|---|---|
| grassland, pasture | landscape/grass(landscapeTiles_075) | 없음 |
| hedge / forest / wilderness | landscape/grass | b3d1b3 / 8ccca6 / 99bf99 |
| field | landscape/sand(059) | e3cc5e |
| coast | landscape/sand | 없음 |
| town | landscape/sand | decfff |
| road / trail | landscape/dirt(083) | c2c9ff / ddf8ff |
| water | landscape/water(066) | 없음 |

cliff, harbour, unknown 은 코드 그리기 그대로. 그림 타일 위에서도 막힌 칸(`blocked`, 다리 밑 물 등)은
코드 바닥처럼 어둡게 덮는다. 단, 막힌 칸 덩어리는 아래 "막힌 칸 덩어리" 대로 그린다.

## 막힌 칸 덩어리(item 175, `RoomShape`)

방 크기는 서버 데이터 `blocked` 그대로 줄인다(새 필드·프로토콜 변경 없음). 옛 클라이언트는 지금처럼 어두운 바닥으로 그린다.

- 덩어리: 4방향으로 이어진 막힌 칸이 2칸 이상인 묶음. 외따로 막힌 한 칸(서버가 닫은 출구, 잠긴 문 등)은 지금처럼 어두운 바닥이다.
- 벽 방(`walls.style` 이 none 이 아님, 세트가 없어도): 덩어리에 바닥을 그리지 않고 방 칸과의 경계 변에 벽 조각을 세운다.
  북·서 변은 뒤쪽 벽 조각(세트가 없으면 코드 벽), 남·동 변은 앞벽 조각이다. 경계 벽은 깊이 정렬 안에서 그린다
  (같은 칸이면 뒤쪽 벽 → 사물·엔티티 → 앞벽). 격자 둘레의 벽은 지금처럼 정렬 밖이다.
- 문 칸: 벽 방에서 양옆이 덩어리(또는 격자 밖)인 출구 칸. 북·서 문 칸은 바닥을 그리지 않고 안쪽 칸 변에 문·아치를
  세운다. 남·동 문 칸은 낮은 앞벽의 틈 너머에 바닥(출구 표시)만 그린다. 서버의 출구 칸은 서 있을 수 없는 칸이라
  엔티티가 그 칸에 그려지지 않는다.
- 야외 방(벽 없음)은 바닥 값으로 정한다. forest, wilderness, hedge, grassland, trail 은 덩어리 칸마다 덤불
  (`trees/bush`, `stylized/shrub`), pasture, field, farmland 는 경계 변에 낮은 울타리(`farm/fenceLow`)다.
  덩어리 칸의 땅은 옅게(0.2) 어둡게 한다. 그 밖의 바닥(다리 `road`, `town`, `coast` 등)은 지금처럼 어두운 바닥이다.
- 뒤쪽 벽(북·서 변, 모서리 기둥, 문·아치·벽 층 창)은 `WallSets.WALL_SCALE`(1.45)로 높여 캐릭터 키의 약 1.5배다.
  칸 변의 밑선을 그대로 두고 높이만 늘린다. 코드 벽은 90px. 앞벽(남·동)은 엔티티를 가리지 않게 지금 높이 그대로다.
  울타리 세트(`fence`)는 높이지 않는다.

## 그림이 없던 서버 키의 대용품

| 키 | 그림 | 비고 |
|---|---|---|
| torch | library/candleStand | 코드 횃불은 그림이 없을 때만 |
| bench | dungeon/tableShort | |
| pew | library/libraryChair | 의자 한 칸씩 |
| altar, altar_stone | library/longTableDecorated | 장식 긴 탁자 |
| straw_pallet | farm/hayBales | |
| gate_pillar | dungeon/stoneWallColumn | |
| weapon_rack | library/displayCaseSword | |
| shield_rack | library/displayCase | |
| tool_rack | farm/ladderStand | |
| tack_rack | dungeon/woodenSupports | |
| junk_pile | dungeon/woodenPile | |
| records_pile | library/displayCaseBooks | |
| anvil | dungeon/woodenCrate | |
| hearth | farm/chimneyBase | 굴뚝 받침 |
| banner | dungeon/woodenSupportsBeam | |
| signpost | library/bookStand | |
| puddle | dungeon/stoneInset | floor 층 |
| barrel | dungeon/barrel | |

## 동굴의 바위(`RockWalls`)

동굴 같은 자연 지형은 사람이 쌓은 벽과 다르게 그린다(owner 결정 2026-12-29). 돌 벽 조각을 쓰지 않고 바위 면을 코드로
빚어 굽는다. 모양은 `tools/prop-render/cave_shapes.py`, 굽기는 `cave_render.py`, 진입점은 `cave_build.py` 다. 각도와 빛은
아래 "3D 모델 팩을 구운 그림"과 같고 외부 모델을 쓰지 않는다.

```bash
BLENDER_BIN=<blender> python tools/prop-render/cave_build.py [--only rockWall,stalagmite] [--out <폴더>]   # 전체 약 10분
```

- 이음매: 바위 면을 벽에 수직이 아니라 보는 방향으로만 내밀고 들인다. 그러면 얼마나 튀어나오든 화면의 세로줄이 그대로라
  조각을 세로줄에서 잘라도 틈이 없다. 칸 꼭짓점마다 단면의 종류(0..2, 벽이 끝나면 3)를 자리로 정하고 양 끝의 종류가 맞는
  조각을 고른다. 곧은 벽, 안팎 모서리, 한 칸 통로가 모두 같은 규칙이다. 모서리 기둥 조각은 없다
- 높이: 뒤쪽 벽은 다 자란 높이(키의 약 1.3 ~ 1.7배)로 구워 `WALL_SCALE` 로 늘리지 않는다. 벽이 끝나는 칸은 바닥까지
  낮아진다. 앞턱은 칸 한 변을 세운 높이의 0.27 이하다
- 벽이 끝나는 꼭짓점에서는 벽과 앞턱이 화면의 같은 쪽에만 있어 그 너머로 이어지는 바위가 없다. 그래서 벽의 끝(3)은
  한 점으로 오므라들고, 그 꼭짓점의 앞턱은 종류 4(`CAP`)로 둥글게 닫힌다. 단면 그대로 두면 세로로 잘려 보인다
- 앞턱 그림은 칸 중심이 그림 아래에서 96px 위다(`foot_tiles` 2). 칸 변 아래로 내려간 바위가 잘리지 않게 한다
- 벽 새김(`prop/wall_carving`)은 양옆이 곧은 바위 벽이면 세 칸짜리 새김 조각이 벽을 대신한다. 도안은 돌판 새김
  (`shapes_more.py` `carving_marks`)과 같다. 양옆이 문이나 모서리이면 돌판을 겹쳐 그린다
- 바위 틈(`prop/rock_cleft`)은 cave 와 crag 벽에서 놓은 칸의 북 변(`_s`)이나 서 변(`_e`) 조각을 굴 입구 그림(rockMouth)으로
  바꾼다. 보이기만 하고 지나가는 문은 아니다. 그 변에 바위 벽이 없으면 그림을 겹쳐 그린다
- 바닥은 5x5 칸을 한 장으로 구워 자른 25 조각이고 5칸마다 되풀이한다

| 키 | 그림 | 보이는 모습 | 종류(키 대비) |
|---|---|---|---|
| 벽 `cave` | rockWall(25벌), rockMouth(4), rockCarving(3). _S 북쪽 줄, _E 서쪽 줄 | 깨진 면이 드러난 바위. 위는 뒤로 물러나 어둠에 묻힌다. 출구는 바위에 난 굴 | 벽 |
| 앞벽 `cave` | rockLedge(25). _N 남쪽 줄, _W 동쪽 줄 | 낮은 바위 턱 | 벽 |
| 바닥 `cave` | rockFloor00 ~ 44 | 이어진 울퉁불퉁한 암반 | 바닥 |
| stalagmite | stalagmite_S, _E, _N | 젖은 밝은 회색 석순. 큰 것에 작은 것이 붙은 세 벌. 칸 자리로 고른다(`vary`) | chest 1.0 |

## 코볼드 굴 그림(item 173 C5)

`godot/assets/den/` 의 사물 그림은 `tools/den-art.py` 가 만든다(외부에서 새로 받은 그림 없음, 출처 `den/CREDITS.md`).
같은 입력이면 같은 결과다. 고치면 스크립트를 다시 돌리고 `--preview <png>` 로 한 장에 모아 본다.

```bash
python tools/den-art.py --preview <png>
```

| 키 | 그림 | 만든 방법 | 종류(키 대비) |
|---|---|---|---|
| bone_pile | den/bonePile | 코드 그리기: 뼈 일곱과 주둥이 긴 해골 | low 0.31 |
| mushroom_pillar | den/mushroomPillar | 코드 그리기: 굵은 대, 보랏빛 갓, 밑동 작은 버섯 | pillar 1.55 |
| dawn_shaft | den/dawnShaft | 코드 그리기: 반투명 빛줄기, 바닥 빛 웅덩이, 먼지 | pillar 1.78 |
| kobold_snare | den/koboldSnare | 코드 그리기: 땅에 벌린 밧줄 고리, 활처럼 휜 가지, 방아쇠 말뚝 | ground 0.22 |
| kobold_snare_sprung | den/koboldSnareSprung | 코드 그리기: 곧게 선 가지에 조여진 고리, 쓰러진 말뚝 | low 0.42 |
| alva_table | den/alvaTable | 코드 그리기: 받침돌 둘 위 판석, 새긴 해, 공양 그릇, 이끼 | waist 0.42 |
| claw_marks | den/clawMarks | 코드 그리기: 바닥 긁힌 자국 두 벌 | ground 0.11 |

사물 그림은 기준 크기(캐릭터 키 = 그림 120px)로 그려 배율 1 이다. alva_table 을 뺀 사물은 한 방향 그림(`mirror`)이다.
반짝이 더미·꾸러미 자리·물 칸·바위는 있는 키(`prop/crystal`, `prop/sack`, `prop/puddle`, `prop/rock`)를 그대로 쓴다.

고정 사물(아이템 엔티티)은 `ObjectArt` 가 방 사물 그림으로 그린다. 같은 칸에 레이아웃 장식(floor·wall 층 제외)이
있으면 장식이 보여 주므로 따로 그리지 않는다. 올무는 엔티티 `trap.armed` 가 거짓이면 풀린 그림이다.

| 사물 | 그림 키 |
|---|---|
| object/dawn_shaft | prop/dawn_shaft |
| object/kobold_snare | prop/kobold_snare, 발동 뒤 prop/kobold_snare_sprung |
| object/alva_offering_table | prop/alva_table |
| object/kobold_bone_pile | prop/bone_pile |
| object/cave_mushroom_pillar | prop/mushroom_pillar |
| object/kobold_cache | prop/sack |
| object/kobold_claw_marks | prop/claw_marks |
| object/training_dummy | prop/scarecrow |
| object/common_well | prop/well |
| object/ration_board, bridge_rules_board, village_notice_board | prop/notice_board |
| object/armory_rack | prop/weapon_stand |
| object/mossy_stone_table | prop/alva_table |
| object/hunting_ledger | prop/records_pile, 같은 칸 장식이 있을 때만(`COVER_ONLY`) |
| object/small_box | prop/wooden_crate |

`COVER_ONLY` 사물은 장식에 붙은 물건(선반의 장부)이라 같은 칸에 장식이 없으면 자기 그림을 더하지 않고 회색 네모로 둔다.
소탕대 게시문(`object/clearing_party_notice`)은 수레 옆판에 붙은 종이지만 수레 칸이 막힌 칸이라 서버가 그 칸에 두지 못한다.
그래서 장식으로 가리지 않고 이주 명령서·소문 쪽지와 같은 종이 아이콘(178)으로 그린다. 그림이 없어 네모로 두는 고정 사물은 `ObjectArt.NO_ART` 에 이유와 함께 적는다. `ItemIcons.KIND_NONE`
인 키는 `PROPS` 나 `NO_ART` 중 한 곳에 있어야 한다(`test_fixed_object_art.gd`).

그림으로 그리는 사물과 장식에 가려진 사물의 누름 영역·이름표 높이는 그림의 불투명한 사각형(`PropBounds`)이다. 누를 때는
다른 엔티티를 먼저 보므로 키 큰 그림 뒤에 선 사람을 고를 수 있다.

## 들 수 있는 바닥 물건(item 184)

`godot/assets/items/` 의 그림은 `tools/item-art.py` 가 코드로 그린다(외부 그림 없음). 바닥 그림 규격은 코볼드 굴 사물과
같고 그리기 도구도 `tools/den-art.py` 의 것을 빌린다. `--preview <png>` 로 바닥 그림 둘(어두운·밝은 바닥)과 아이콘 8배를 본다.

| 키 | 그림 | 만든 방법 | 종류(키 대비) |
|---|---|---|---|
| dead_rat | items/deadRat | 코드 그리기: 배를 위로 하고 누워 다리 넷을 뻗은 쥐, X 눈, 늘어진 꼬리. 한 방향(`mirror`) | ground 0.21 |

`ObjectArt.LOOSE` 의 물건(`object/dead_rat` → `prop/dead_rat`)은 고정 사물과 달리 같은 칸 장식에 가려지지 않고, 한 칸에
여럿이면 바닥 아이콘처럼 차례만큼 어긋나게 그린다(`RoomPainter.object_foot`). 이름표 높이와 누름 영역은 그림 사각형(`PropBounds`)과 바닥 아이콘 상자를 합친 것이다.

소지품 아이콘은 Shikashi 시트에 쥐가 없어 같은 규격(32x32, 1px 어두운 테두리, 평면 색)으로 그린 낱장 `items/deadRatIcon` 이다.
시트 밖 아이콘은 `IconSheet.EXTRAS`(번호 1001 부터)이고 `ItemIcons.OWN` 이 서버 정의의 `icon`(죽은 쥐는 237 가죽을 대신 싣는다)보다
먼저 고른다. 서버에 죽은 쥐 템플릿이 없으면 이 표들은 쓰이지 않는다.

## 야외 자연물(owner 결정 2026-12-05)

키 이름은 서버 자동 꾸미기와 맞춘 것이다. 그림이 한 방향뿐이라(`mirror`) `_e` 는 원본, `_w` 는 좌우 반전,
그 밖(접미사 없음, `_n`, `_s`)은 칸 좌표 `posmod(5cx + 3cy, 7)` 이 홀수면 반전한다.

| 키 | 그림 | 보정(밝기·대비·채도) |
|---|---|---|
| tree | oga/trees id 83(활엽수), x0.45 | 1.3, 1.1, 1.2 |
| bush | oga/trees id 19(덤불), x0.42 | 1.3, 1.1, 1.2 |
| rock | oga/grassland 바위 더미, x2.4 | 1.9, 1.0, 0.8 |
| grass_tuft | oga/stylized_grassland 풀포기, x1.5 | 1.15, 1.05, 1.1 |
| shrub | oga/stylized_grassland 잎 관목, x1.6 | 1.15, 1.05, 1.1 |
| crystal | oga/cave_extras crystal03, x2.6, 색상 +70° | 1.1, 1.0, 0.6 |

배율은 원본 → 192 칸 그림 기준이다(128x64 칸 팩은 x1.5 가 같은 칸).

그루터기는 등록 키가 없어 서버가 쓰면 회색 자리표시다.

## 새 키(Dungeon·서재 변종)

barrels, barrels_stacked, chest, chest_open, wooden_crate, wooden_crates, wooden_pile,
table_short, table_short_chairs, table_round, table_round_chairs, table_broken, stool,
stone_pillar, wooden_posts, wooden_frame, table_large, table_decorated, table_decorated_chairs,
display_case_open, display_case_books, bookcase_glass, bookcase_destroyed.
방향은 `_n|_e|_s|_w` 접미사이고, 없으면 `s`.

## 3D 모델 팩을 구운 그림(tools/prop-render)

미니어처 팩에 없는 사물을 3D 모델(CC0)에서 미니어처와 같은 각도·크기·빛으로 네 방향 구워 넣는다.
결과는 `godot/assets/kenney3d/`(Kenney 3D 키트), `godot/assets/polyhaven/`(Poly Haven), `godot/assets/kaykit/`(KayKit),
`godot/assets/oga3d/`(OpenGameArt), `godot/assets/avramania/`·`foolsfoundry/`·`quaternius/`(itch.io), `godot/assets/shapes/`(코드로 만든 모양)이고 출처·라이선스는 각 폴더의
`CREDITS.md`, `LICENSE.txt` 다. 받은 팩은 저장소 밖에 두고 `--src` 로 준다(OpenGameArt 의 Kenney 키트 zip 을
`kenney/<키트>/x/` 에 푼 것, Poly Haven 1k glTF 를 `polyhaven/<모델>/` 에, KayKit glb 를 `kaykit/<저장소>/` 에,
OpenGameArt 팩을 `oga/<페이지>/x/` 에 푼 것).

```bash
python tools/prop-render/build.py --src <받은 팩 폴더> [--only bucket,cart] [--preview <png>]
```

- 카메라: 정사영, 고도 30도, 방위 45도. 1 Blender 단위 칸이 256x128 마름모, 칸 중심 (128, 448), 256x512 로 구워
  192x384 로 줄인다(미니어처와 같은 규격). 미니어처 세계는 칸 한 변이 약 2.5m 라 실제 크기(m) 모델은 0.4 배로 굽는다.
- 빛: 오른쪽 앞의 해 하나와 옅은 하늘빛, 그림자 받이 바닥. Cycles 48 샘플, 노이즈 제거.
- 방향: 미니어처 의자와 나란히 놓고 맞췄다(`render.py` `DIR_TURN`). S 는 앞면이 화면 왼쪽 아래, E 는 오른쪽 아래,
  N 은 오른쪽 위, W 는 왼쪽 위를 본다. 벽 조각과 같아 북쪽 벽 칸에는 `_s`, 서쪽 벽 칸에는 `_e` 를 둔다.
- 가장자리: 그림자 받이의 옅은 알파가 그림 둘레에 네모로 남지 않도록 `build.py` `clean_edges` 가 옅은 알파(6)를 빼고
  네 변 8px 안에서 0 으로 줄인다. 네 변에 0 이 아닌 알파가 남거나 물체가 변 8px 안에 닿으면 굽기를 멈춘다.
  `test_kenney_art.gd` 가 구운 그림 폴더 전부의 네 변 알파가 0 인지 본다.
- Kenney 3D 키트(2.0 판)는 주황 나무·연보라 쇠 색표라 `recolour.py` 로 갈색·회색으로 바꾸고 잔 무늬를 얹는다.
  그래도 미니어처보다 면이 매끈하다. Poly Haven 은 사진 질감이라 미니어처와 가깝고 채도만 조금 올린다.
- 같은 물건 비교: 미니어처 barrel 과 Poly Haven Wine Barrel 01 을 0.4 배로 구운 것은 크기·그림자·각도가 같다.

| 키 | 그림 | 원본 | 보이는 모습 | 종류, 배율 |
|---|---|---|---|---|
| bucket | polyhaven/bucket | Poly Haven Wooden Bucket 01 | 쇠테 두른 작은 나무 들통, 쇠 손잡이 | low 2.0 |
| fire_pit | polyhaven/firePit | Poly Haven Stone Fire Pit | 돌을 둥글게 두른 불 꺼진 화덕 자리, 바닥에 재 | ground 1.5 |
| handcart | kenney3d/cart | Kenney Fantasy Town Kit cart | 바퀴 둘에 손잡이 달린 빈 나무 짐수레 | low 2.0 |
| cart_wheel | kenney3d/cartWheel | Kenney Fantasy Town Kit wheel | 쇠테 두른 나무 수레바퀴 하나(세워 둠) | low 1.5 |
| fountain | kenney3d/fountain | Kenney Fantasy Town Kit fountain-round-detail + pillar-stone | 물이 담긴 둥근 돌 분수대. 가운데 짧은 기둥 끝에서 가는 물줄기 넷이 흘러내림. 3x3 칸을 덮는다 | low 1.0, 덮는 칸 3 |
| bedroll | kenney3d/bedroll | Kenney Survival Kit bedroll | 바닥에 편 갈색 천 잠자리와 베개 | ground 1.5 |
| jar | kenney3d/jar | Kenney Mini Dungeon pot | 손잡이 둘 달린 흙빛 항아리, 회색 띠 | waist 2.0 |
| long_bench | oga3d/longBench | OGA Medieval Props Pack bench_wood | 등받이 없는 어두운 널판 긴 의자 | low 2.0 |
| fingerpost | kenney3d/fingerpost | Kenney Survival Kit signpost | 나무 기둥에 손가락 표지판 둘 | chest 1.6 |
| hanging_banner | kaykit/hangingBanner | KayKit Dungeon Remastered banner_red | 쇠 고리 둘로 건 빨간 천 깃발(무늬 없음). 벽에 붙여 굽는다 | edge 1 |
| straw_mat | kaykit/strawMat | KayKit Dungeon Remastered bed_floor | 낮은 나무 틀 위 짚 매트와 흰 베개 | ground 1.5 |
| cot | oga3d/cot | OGA Medieval Props Pack bed_wood | 회색 나무 틀 침상, 거친 천 매트와 베개 | low 1.5 |
| brazier | oga3d/brazier | OGA Medieval Props Pack brazier_stone | 돌 받침 위 불붙은 숯이 담긴 쇠 화로 | low 2.0 |
| coffin | kenney3d/coffin | Kenney Graveyard Kit coffin | 뚜껑에 십자가 새긴 닫힌 나무 관 | low 1.5 |
| altar_block | kenney3d/altarBlock | Kenney Graveyard Kit altar-stone | 네 모서리에 기둥 선 회색 돌 제단 | waist 1.5 |
| smith_anvil | kenney3d/smithAnvil | Kenney Survival Kit workbench-anvil | 나무 받침대 위 쇠 모루 | waist 2.0 |
| stump | kenney3d/stump | Kenney Nature Kit stump_roundDetailed | 뿌리가 드러난 낮은 그루터기 | low 1.5 |
| rock_spire | kenney3d/rockSpire | Kenney Nature Kit stone_tallB | 끝이 뾰족한 회색 바위 기둥(석순) | chest 2.0 |
| trough | oga3d/trough | OGA Medieval Props Pack trough_wood | 통나무를 파낸 긴 여물통(비었음) | ground 1.6 |
| campfire | oga3d/campfire | OGA Medieval Props Pack campfire | 돌로 두른 타오르는 모닥불(장작을 원뿔로 세움) | low 1.5 |
| cauldron | oga3d/cauldron | OGA Cauldron (JeremyWoods) | 다리 셋 달린 검은 쇠솥(빈 솥) | low 2.0 |
| well | avramania/well | itch Avramania Free Collection village_well_01 | 돌 둘레에 물이 보이는 우물, 짚 지붕과 도르래 | chest 1.0 |
| scarecrow | avramania/scarecrow | Avramania farm_scarecrow_01 | 밀짚모자와 빨간 겉옷을 입힌 막대 허수아비 | chest 1.5 |
| weapon_stand | avramania/weaponRack | Avramania weapons_rack_01 + spear_01 둘, armingsword_01, shortsword_01 | 나무 걸이에 창 둘과 칼 둘이 세워져 있음 | chest 1.0 |
| notice_board | foolsfoundry/noticeBoard | itch The Fool's Foundry Tavern Kit Notice_Board | 지붕 달린 판에 종이 쪽지가 붙은 게시판. 앞면이 _s·_e 가 아니면 판 옆면만 보인다 | chest 1.5 |
| inn_sign | foolsfoundry/hangingSign | Fool's Foundry Sign_Hanging | 쇠 받침대에 매단 술잔 그림 간판. 벽에 붙여 굽는다 | edge 1 |
| wall_torch | foolsfoundry/wallTorch | Fool's Foundry Torch_Wall | 쇠 받침에 꽂은 불붙은 횃불. 벽에 붙여 굽는다 | edge 1 |
| fireplace | foolsfoundry/fireplace | Fool's Foundry Fireplace | 돌 굴뚝 벽난로, 안에 불. 앞면(_e, _s)에서만 불이 보인다. 벽에 붙여 굽는다 | edge 1 |
| flowerbed | shapes/flowerbed | 코드(`shapes.py`) | 잔잎이 빽빽한 낮은 관목 셋에 분홍·크림·연보라 작은 꽃 | low 1.0 |
| coat_rack | shapes/coatRack | 코드 | 기둥 둘에 가로대를 얹은 나무 옷걸이에 외투 셋(갈색, 푸른 회색, 황토색). 앞면은 _s·_e | chest 1.0 |
| counter | shapes/counter | 코드 | 널판 앞판에 두꺼운 상판을 얹은 나무 카운터. 폭이 꼭 한 칸이라 옆 칸과 한 줄로 이어진다 | waist 1.0 |
| cart | shapes/cartUpturned | 코드 | 엎어 놓은 헌 수레. 평평한 바닥 널이 위로 오고 빠진 바퀴 하나가 옆판에 기대어 있음(바퀴는 _s·_e 에서 보임) | low 1.0 |
| forge | shapes/forge | 코드 | 허리 높이 벽돌 화덕. 위가 열린 불자리에 달아오른 숯과 달군 쇠막대, 그 위에 쇠 연기 갓, 오른쪽에 풀무. 앞면은 _s·_e. 숯이 스스로 빛나게 구워 밤에도 밝다 | tall 1.0 |
| wall_carving | shapes/wallCarving | 코드(`shapes_more.py`) | 가는 탑, 반쪽 해, 화살을 깊게 새긴 매끈한 돌판. 서쪽 벽 칸에 _e, 북쪽 벽 칸에 _s 로 놓는다 | wall 층, overlay |
| rock_cleft | den/rockMouth33 | 있는 그림 | 바위 벽에 난 틈. 벽을 등진 칸에 _s(북 변)나 _e(서 변)로 놓는다 | wall 층, overlay |
| water_puddle | shapes/waterPuddle | 코드 | 한 칸짜리 얕게 고인 물. `puddle`(돌에 팬 자리)과 따로 쓴다 | floor 층 |
| water_pool | shapes/waterPool | 코드 | 땅이 얕게 패여 흙탕물이 고인 네 칸 x 네 칸 웅덩이. 놓은 칸이 가운데다. 가장자리 진흙이 바닥으로 옅어진다 | floor 층, 폭 4칸 |
| cave_pool | shapes/cavePool | 코드 | 굴 바닥에 고인 어두운 물, 세 칸 x 네 칸. 가장자리에 낮은 돌. `_s` 는 놓은 칸 [x, y] 에서 [x-1..x+1] x [y-1..y+2] 를 덮고 방향마다 돌아간다. 돌아가는 굴 방에는 `_s` 를 붙여 놓는다(방향이 없으면 방과 함께 돌지 않는다) | floor 층, 폭 4칸 |
| sarcophagus, sarcophagus_open | shapes/sarcophagus, sarcophagusOpen | 코드 | 돌 석관. 닫힌 것과 뚜껑이 비껴 밀려 어두운 안이 보이는 것 | low 1.0 |
| safe | shapes/safe | 코드 | 띠쇠와 못을 박은 짙은 철제 금고. 문에 놋쇠 손잡이와 열쇠 구멍 | chest 1.0 |
| cloth_bolts | shapes/clothBolts | 코드 | 천 두루마리를 두 층에 쌓고 위에 개킨 옷을 얹은 나무 선반 | chest 1.0 |
| cloth_pile | shapes/clothPile | 코드 | 바닥에 쌓은 천 두루마리와 헌 옷더미 | waist 1.0 |
| map_table | shapes/mapTable | `longTable` 에 코드(`map_table.py`)로 그린 지도를 얹음 | 지도를 펼친 긴 탁자. 읽을 수 있는 글자는 없다. 긴 변이 _s·_n 은 x 축, _e·_w 는 y 축을 따른다. 바다가 _s 는 왼쪽, _n 은 오른쪽 | waist 1.8 |
| stall | avramania/stall | Avramania village_stall_01 | 바랜 붉은색과 베 색 줄무늬 천막을 친 나무 좌판. 빈 진열대 앞에 천을 드리움 | chest 1.0 |
| rat_trap | shapes/ratTrap | 코드(`shapes_town.py`) | 한쪽 끝의 미닫이 문을 들어 올린 작은 나무 상자 덫, 문 앞에 치즈 한 조각. 문은 _s·_w 에서 보인다 | low 1.0 |
| banner_pole | quaternius/bannerPole | itch Quaternius LowPoly Modular Dungeon Pack Banner | 쇠 받침에 세운 나무 장대. 가로대에 폭이 좁고 긴 붉은 깃발(무늬 없음, 끝이 갈라짐)을 늘어뜨림. 앞면은 _s·_e 이고 _n·_w 에서는 장대가 깃발 앞에 온다 | tall 1.0 |
| washtub | shapes/washtub | 코드 | 쇠테 두른 낮고 둥근 나무 통. 거품 뜬 물에 빨래가 잠겨 있고, 빨래판이 비스듬히 꽂혀 있고, 테두리에 흰 천이 걸쳐 있음. 빨래판 앞면은 _s·_e | low 1.0 |
| tavern_table | foolsfoundry/tavernTable | `library/longTable` 에 Fool's Foundry Tankard 둘, Mug_Clay, Plate_Empty, Plate_Meal 을 얹음 | 긴 나무 탁자 위에 맥주잔 둘, 잔 하나, 빈 접시, 음식 담긴 접시. `table` 과 같은 방향으로 놓으면 한 줄로 이어진다 | waist 1.8 |
| inn_sign_post | shapes/innSignPost | 코드 | 돌로 밑동을 괸 기둥의 가로대에 매단 나무 간판. 양면에 거품 넘치는 맥주잔과 침대(글자 없음). 가로대는 _s 가 화면 오른쪽 아래, _e 가 오른쪽 위로 뻗는다 | tall 1.0 |
| cliff_lip, cliff_lip_b, cliff_lip_c | shapes/cliffLip, cliffLipB, cliffLipC | 코드(`shapes_outdoor.py`) | 땅이 끝나는 변을 따라 선 발목 높이의 부서진 잿빛 바위 턱. 방향은 물이 있는 쪽이고(서쪽이 물이면 _w), 모양 셋을 섞어 이어 놓는다. 한 칸에 두 변이 물이면 둘을 겹쳐 놓는다 | ground 1.0 |
| fallen_log | shapes/fallenLog | 코드 | 이끼와 선반버섯이 붙은 쓰러진 통나무. _s·_n 은 동서로, _e·_w 는 남북으로 눕는다. 나이테가 보이는 잘린 끝은 _n·_e, 찢긴 끝은 _s·_w 에서 보인다 | low 1.0 |
| wildflowers | shapes/wildflowers | 코드 | 가는 줄기에 핀 흰 데이지, 붉은 양귀비, 푸른 수레국화와 풀잎. 앞뒤가 없다 | low 1.0 |
| reeds | shapes/reeds | 코드 | 누런 풀빛 줄기와 잎이 빽빽하고 갈색 이삭이 달린 갈대. 가슴 높이. 앞뒤가 없다 | chest 1.0 |
| bramble | shapes/bramble | 코드 | 붉은 갈색 줄기가 활처럼 휘어 얽히고 작은 잎이 성긴 가시덤불. 앞뒤가 없다 | low 1.0 |
| hanging_herbs | shapes/hangingHerbs | 코드 | 벽의 짧은 가로대에 거꾸로 매단 초록 약초 다발 넷. 벽에 붙여 굽는다 | low 1.0 |
| low_wall, low_wall_broken | dungeon/stoneWallHalf, stoneWallBrokenLeft | Kenney Dungeon 벽 조각 그대로 | 폐허 벽과 돌결이 같은 허리 높이 돌담과, 한쪽 끝이 가슴 높이이고 다른 쪽으로 비스듬히 무너진 돌담. 폭이 꼭 한 칸이라 같은 방향으로 이어진다(_s·_n 은 동서, _e·_w 는 남북) | waist 1.0 / chest 1.0 |
| ruin_arch_left, ruin_arch_middle, ruin_arch_right | ruin/archLeft, archMiddle, archRight | Dungeon 벽 조각의 높이를 1.45배로 늘림(`tools/ruin-art.py`) | 양 끝이 무너진 돌 아치. 세 칸에 나란히 놓는다: _s 는 서쪽부터 left, middle, right. 가운데 칸만 비워 지나가게 한다 | edge 1 |
| firewood | foolsfoundry/firewood | Fool's Foundry Woodpile | 쪼갠 장작과 통나무를 쌓은 더미 | low 1.0 |
| debris_heap | kenney3d/debrisHeap | Graveyard Kit debris, debris-wood | 깨진 회색 돌과 부러진 널 | low 1.0 |
| lumber_stack | shapes/lumberStack | 코드(`shapes_yard.py`) | 굄목 위에 각재 한 층과 널 세 층을 켜켜이 쌓은 목재 더미. 길이가 꼭 한 칸이라 한 줄로 이어진다(_s·_n 은 동서, _e·_w 는 남북) | low 1.0 |
| dressed_stone | shapes/dressedStone | 코드 | 한쪽만 매끈하게 깎고 나머지는 거친 돌 넷을 쌓은 더미, 앞에 돌 부스러기와 나무망치. 앞면은 _s·_e | waist 1.0 |
| wall_footing | oga3d/wallFooting | OGA 3TD Fantasy Ruins Pack foundationRuin_01 의 밑 두 켜 | 무릎보다 낮게 밑동만 남은 모랫빛 돌벽 한 줄. 폭이 꼭 한 칸이라 한 줄로 이어진다(_s·_n 은 동서, _e·_w 는 남북) | ground 1.0 |
| candle_shelf | kaykit/candleShelf | KayKit Dungeon Remastered shelf_large 에 candle, candle_thin, candle_melted | 불을 붙이지 않은 흰 초 일곱 자루를 늘어놓은 나무 벽 선반. 벽에 붙여 굽는다 | low 1.0 |
| stall_ruined | shapes/stallRuined | 코드 | 천막이 찢겨 나가고 틀만 남은 낡은 좌판. 기둥 하나가 부러지고 붉은 천 조각이 걸려 있다. 앞면은 _s·_e | chest 1.0 |

- 벽에 붙는 여섯(hanging_banner, inn_sign, wall_torch, fireplace, hanging_herbs, candle_shelf)은 뒷면이 칸 뒤 변(칸 중심에서 0.5 단위)에 닿고
  벽 높이에 맞게 올려 굽는다(`build.py` 의 `wall`). 북쪽 벽 바로 안쪽 칸(y 끝 행)에 `_s`, 서쪽 벽 바로 안쪽 칸(x=0 열)에
  `_e` 로 둘 때만 벽에 붙어 보인다. 다른 칸·다른 방향이면 공중에 뜬다. 벽이 없는 방(`walls.style` none)이나 북·서 벽이
  낮은 방에는 쓰지 않는다. 배율은 늘 1 이다.
- itch 팩 가운데 Avramania 와 The Fool's Foundry 는 AI 코딩 도우미로 짠 코드 모델이다(이미지·3D 생성 없음). 페이지 문구는 각 폴더 CREDITS.md.

- `overlay` 가 붙은 벽 층 사물은 벽 조각을 대신하지 않고 그 위에 겹쳐 그린다. 칸 하나보다 넓은 벽 층·바닥 층 그림은
  `KenneyArt.PROPS` 의 `tiles` 에 폭(칸 수)을 적는다. `covers` 를 적으면 그 칸이 막혀 있어도 벽 덩어리로 세우지 않는다.
- 코드로 만든 모양(`shapes.py`)은 칸 한 변을 1 로 하고 화면 크기 그대로 구워 배율이 1 이다. 카운터처럼 이어 놓는
  사물은 `join` 을 켠다. 폭이 꼭 한 칸이고, 뒤쪽(먼저 그려지는) 옆 칸 자리를 비워 구워 그림자가 옆 칸의 앞면을 덮지 않는다.
  그래서 이어지는 줄에는 같은 방향(`_s` 는 동서로, `_e` 는 남북으로)만 쓴다. 배율을 바꾸면 틈이 생긴다.
  구울 때 옆 칸 자리를 비우는 복제는 내 그림자를 가리기만 하고 자기 그림자는 만들지 않는다(`render.py` `neighbours`).
- 이미 있는 그림에 물건을 얹을 때는 `under` 에 그 그림을 적는다(`tavern_table`). 밑의 사물은 그림자만 받게 굽고, 화면 배율은
  밑의 그림과 같게 둔다.
- 키 큰 사물의 긴 그림자가 그림 끝에 닿으면 `fade` 로 흐려지는 폭을 넓힌다. 물체 자신이 8px 안에 닿으면 여전히 멈춘다.
- 분수대는 같은 키트의 모델 둘을 합치고(`kit_parts`) 돌에 사암빛을 곱한다(`stone`). 물 색(`water`)은 키트보다 어둡게
  낮추고, 키트에 없는 물줄기와 잔물결만 `render.py` `jet` 이 포물선으로 만든다. 3x3 칸을 덮으므로 576x384 로 넓게 굽고
  (`tiles`), 돌 무늬는 크게 구운 만큼 잘게 한다(`grain_fine`).
- KayKit 은 원색이 진해 채도 0.6·밝기 0.85 로 낮춘다. Nature Kit 은 색표가 없어 재질 색을 `recolour.py` 규칙으로 바꾼다(`tone`).
- OGA 팩은 .blend 안의 물체 하나를 덧붙여 굽는다(`--factory-startup` 이라 파일 안 스크립트는 돌지 않는다). 옛 재질에
  텍스처가 이어져 있지 않아 팩의 텍스처를 바탕색으로 입힌다. 이 팩은 실제의 약 2.7배 크기라 0.15 배로 굽는다.
- 3TD 팩은 .dae 라 Blender 5 가 읽지 못한다. `dae_obj.py` 가 OBJ 로 바꾸며 잿빛 벽돌 텍스처를 모랫빛으로 물들인다.

## 크기 배율(item 176)

사물 그림의 크기는 `godot/scripts/room/prop_scales.gd`(`PropScales`) 한 곳에서 정한다. `RoomPainter.draw_prop` 이
`KenneyArt.draw` 에 키별 배율을 넘기고, 그림 속 칸 중심(발 기준점)이 칸 중심에 머물도록 키운다.
클릭 판정·막힘 칸은 그대로다. 바닥 층(깔개)·벽 층 그림과 벽 조각은 배율을 쓰지 않는다(늘 1).
위의 야외 자연물 표 배율(x0.45 등)은 원본 → 192 칸 그림으로 굽는 배율이고, 화면 크기는 이 표가 정한다.

여러 칸을 덮는 사물: 배율표 줄의 셋째 값이 덮는 칸 수 n 이다(사물 칸을 가운데로 한 n x n, 홀수. 없으면 1).
지금은 분수대(3)뿐이다. 다른 사물의 폭 상한은 1.1칸인데 이런 사물만 n 칸까지다. 둘레 칸을 서버가 `blocked` 로 막아
사람이 서지 않으므로 옆 칸을 덮어도 몸을 가리지 않는다. 이 값 하나(`PropScales.tiles_of`)를 다음이 함께 쓴다.

- `KenneyArt.draw_rect`: 그림 폭이 192 x n 이고 칸 중심은 그림 아래에서 24 x n(그린 크기) 위다. 그리기와 누름 영역이 같다
- `RoomShape`: 덮인 칸(`RoomLayout.footprint`)은 막혀 있어도 덩어리에 넣지 않고 어둡게 하지 않는다. 보통 바닥(칸별 돌길
  포함)이 깔리고 벽·덤불·울타리가 서지 않는다. 덮개 밖의 막힌 칸은 그대로다. 걷기 규칙(`is_blocked`)은 바뀌지 않는다
- 굽기 도구 `build.py` 의 `tiles` 는 같은 값이어야 한다. `test_prop_scales.gd` 가 그림 폭으로 본다

앞뒤 순서는 사물 칸(가운데)의 깊이 그대로다. 덮개 바깥에 바로 붙은 칸 가운데 북·서쪽은 분수대보다 먼저, 남·동쪽은 나중에
그려진다. 가운데와 깊이가 같은 북동·남서 모서리 칸은 화면 옆으로 떨어져 겹치지 않는다.

기준은 캐릭터 키(1.75m) = 1.0 = 화면 60px(외형 3D 굽기 `Look3DStudio.HEIGHT_PX` 120 의 절반)이다.
투영은 2:1(고도 30도)이라 세로 1m 가 34.3px 이고, 바닥 칸(96x48 마름모)의 한 변은 1.71m(키의 0.98배),
칸 한 변을 세운 높이는 58.8px 다. Kenney 미니어처는 칸 한 변이 약 2.5m 인 세계로 그려져 그대로 놓으면 실물의
0.6~0.7배로 보인다.

| 종류 | 키 대비 높이 | 예 |
|---|---|---|
| ground | 0 ~ 0.25 | 어린 작물·꽃밭·판자 단 |
| low | 0.15 ~ 0.45 | 자루·닫힌 궤·나무 더미·뼈 무더기·쓰러진 가구·풀포기·짚단 한 층 |
| seat | 0.25 ~ 0.65 | 긴 의자(등받이 없음 0.3)·등받이 의자(0.55) |
| waist | 0.35 ~ 0.65 | 통·상자·탁자·진열장·계산대·제단·모루·수레·쌓은 짚·관목 |
| chest | 0.6 ~ 1.0 | 반 책장·독서대·촛대·횃대·다 자란 작물·덤불·바위·수정 |
| tall | 1.0 ~ 1.4 | 책장 |
| pillar | 1.3 ~ 1.8 | 돌기둥·조각 기둥·버섯 기둥 |
| tree | 2.0 ~ 4.0 | 나무 |
| edge | (배율 1 고정) | 칸 가장자리 조각: 울타리·버팀목·깃대·사다리·굴뚝·화덕·문기둥 |
| 벽(참고) | 약 1.5 | 뒤쪽 벽 조각 1.03 을 `WallSets.WALL_SCALE` 1.45 로 높인다(item 175). 앞벽은 그대로 |

높이 재기: Kenney 미니어처는 칸에 놓인 상자로 보고 (불투명 높이 - 폭/2) 다(바닥 면이 화면에서 폭의 절반 높이를
차지한다). 한 방향 자연물(`mirror`)은 발에서 맨 위까지다. 알파 0.5 이하(옆 그림자)는 뺀다.
`test_prop_scales.gd` 가 모든 키를 재서 종류 범위 안인지, 키운 폭이 1.1칸(여러 칸 사물은 덮는 칸 수)을 넘지 않는지(나무 제외) 본다.

새 그림(예: 코볼드 굴 C5)을 넣을 때: `KenneyArt.PROPS` 에 등록하고 `PropScales.PROPS` 에 종류와 배율을 넣은 뒤
아래 도구로 재서 범위 안에 드는 배율을 고른다. 배율 2 가 원본 해상도(그림을 절반으로 그리므로)의 끝이다.

```bash
godot --headless --path godot --script res://tools/prop_scale/prop_scale.gd   # 키별 마크다운 표, 범위 밖이면 종료 코드 1
```

고친 배율(배율 1 일 때 → 고친 뒤, 키 대비 높이)

| 키 | 배율 | 높이 |
|---|---|---|
| table, table_decorated, altar, altar_stone / table_chairs, table_decorated_chairs | 1.8 | 0.22 → 0.39 / 0.29 → 0.53 |
| table_large | 1.6 | 0.30 → 0.47 |
| table_short, table_round / table_short_chairs, table_round_chairs / table_broken | 1.75 | 0.24 → 0.42 / 0.33 → 0.58 / 0.19 → 0.33 |
| chair, pew, stool | 1.7 | 0.32 → 0.54 |
| bench | 1.25 | 0.24 → 0.30 |
| barrel, barrels, barrels_stacked | 1.5 | 0.32 → 0.48, 0.37 → 0.55 |
| wooden_crate, anvil / wooden_crates | 1.5 / 1.5 | 0.27 → 0.40 / 0.36 → 0.54 |
| chest / chest_open | 1.5 | 0.20 → 0.31 / 0.35 → 0.53 |
| wooden_pile, junk_pile(bone_pile 은 C5 그림, 배율 1) | 1.5 | 0.22 → 0.33 |
| hay / hay_bales, straw_pallet | 1.5 | 0.33 → 0.49 / 0.26 → 0.39 |
| sack, bundles / crates | 1.5 / 1.6 | 0.25 → 0.37 / 0.14 → 0.23 |
| crop_row / corn_young | 1.4 / 1.5 | 0.50 → 0.71 / 0.08 → 0.13 |
| display_case 무리(진열장·무기·방패 걸이·기록 더미) | 1.25 | 0.46 → 0.58 |
| shelf | 1.35 | 0.48 → 0.65 |
| bookcase 무리 / bookcase_fallen, broken_furniture | 1.35 / 1.2 | 0.86 → 1.16 / 0.35 → 0.42 |
| candles, candle_stand / torch | 1.4 / 1.5 | 0.51 → 0.71, 0.57 → 0.80 / 0.57 → 0.86 |
| lectern / signpost | 1.6 / 1.8 | 0.39 → 0.62 / 0.39 → 0.70 |
| stone_pillar(mushroom_pillar 는 C5 그림, 배율 1) | 1.5 | 0.97 → 1.46 |
| tree | 1.6 | 1.77 → 2.84 |
| crystal | 1.2 | 0.75 → 0.90 |
| grass_tuft | 0.5 | 0.89 → 0.45 |
| rock, shrub, bush, plank_stage, edge 조각 | 1 | 범위 안이라 그대로 |

책장은 벽보다 낮게 둔다. 벽을 1.5 로 올리면서(item 175) 책장 배율을 1.2(1.03)에서 1.35(1.16)로 올렸다.
