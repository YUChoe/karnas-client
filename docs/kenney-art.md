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
| wood, wood_old, fence | 농장 판자·울타리 | 기존 |

벽 층 사물(`prop/stone_window`, `stone_window_bars`, `stone_hole`, `stone_column`)은 벽 줄(북 `_s`, 서 `_e`)의 같은 칸 조각을 대신한다.

## 바닥(`KenneyArt.FLOORS`)

building, stone, castle, gate, archive, crypt, cave → dungeon/stone. ruins → dungeon/stoneUneven.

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
코드 바닥처럼 어둡게 덮는다.

## 그림이 없던 서버 키의 대용품

| 키 | 그림 | 비고 |
|---|---|---|
| torch | library/candleStand | 코드 횃불은 그림이 없을 때만 |
| counter | library/longTableLarge | |
| stall | library/longTableDecorated | |
| bench | dungeon/tableShort | |
| pew | library/libraryChair | 의자 한 칸씩 |
| altar, altar_stone | library/longTableDecorated | 장식 긴 탁자 |
| straw_pallet | farm/hayBales | |
| flowerbed | farm/cornYoung | |
| gate_pillar | dungeon/stoneWallColumn | |
| fountain | dungeon/stoneColumn | |
| weapon_rack | library/displayCaseSword | |
| shield_rack | library/displayCase | |
| tool_rack | farm/ladderStand | |
| tack_rack, coat_rack | dungeon/woodenSupports | |
| cloth_bolts | library/bookcaseEmpty | |
| junk_pile | dungeon/woodenPile | |
| cart | dungeon/woodenCrates | |
| safe | dungeon/chestClosed | |
| sarcophagus | library/displayCase | 석관 → 진열장 |
| sarcophagus_open | library/displayCaseOpen | |
| records_pile | library/displayCaseBooks | |
| anvil | dungeon/woodenCrate | |
| forge, hearth | farm/chimneyBase | 굴뚝 받침 |
| banner | dungeon/woodenSupportsBeam | |
| signpost | library/bookStand | |
| puddle | dungeon/stoneInset | floor 층 |
| wall_carving | dungeon/stoneColumnWood | |
| barrel | dungeon/barrel | |

## 코볼드 굴 임시 대용품(item 173 C1)

동굴 그림이 들어올 때(C5)까지 쓰는 대응이다. 바닥 `cave` 는 이미 `dungeon/stone` 이다.

| 키 | 그림 | 비고 |
|---|---|---|
| bone_pile | dungeon/woodenPile | |
| mushroom_pillar | dungeon/stoneColumn | |
| 벽 `cave` | 무너진 돌 벽 조각(`stone_ruin` 과 비슷, 온전한 벽 없이) | `wall_sets.gd` |
| dawn_shaft | 없음 | 나가는 빛. 맞는 그림이 없어 코드 그리기 |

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

코드 그리기로 남기는 키(owner 결정): stalagmite. 그루터기는 등록 키가 없어 서버가 쓰면 회색 자리표시다.

## 새 키(Dungeon·서재 변종)

barrels, barrels_stacked, chest, chest_open, wooden_crate, wooden_crates, wooden_pile,
table_short, table_short_chairs, table_round, table_round_chairs, table_broken, stool,
stone_pillar, wooden_posts, wooden_frame, table_large, table_decorated, table_decorated_chairs,
display_case_open, display_case_books, bookcase_glass, bookcase_destroyed.
방향은 `_n|_e|_s|_w` 접미사이고, 없으면 `s`.
