# Kenney 그림 등록표 (item 113 단계 2)

그림 팩은 `godot/assets/kenney/{library,farm,dungeon}/` 에 192×384 로 줄여 둔다(원본 256×512).
출처와 라이선스(CC0)는 `godot/assets/kenney/CREDITS.md`, `LICENSE.txt`.

```bash
python tools/kenney-resize.py --library <library zip> --farm <farm zip> --dungeon <dungeon zip>
```

`kenney_art.gd`, `wall_sets.gd` 에 쓴 `<팩>/<이름>` 참조만 줄여 넣는다. 새 그림은 등록표에 쓰고 이 스크립트를 다시 돌린다.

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
town, road, wilderness, grassland 등은 코드 그리기 그대로.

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

코드 그리기로 남기는 키(owner 결정: 바위·나무류): rock, shrub, stalagmite, crystal.

## 새 키(Dungeon·서재 변종)

barrels, barrels_stacked, chest, chest_open, wooden_crate, wooden_crates, wooden_pile,
table_short, table_short_chairs, table_round, table_round_chairs, table_broken, stool,
stone_pillar, wooden_posts, wooden_frame, table_large, table_decorated, table_decorated_chairs,
display_case_open, display_case_books, bookcase_glass, bookcase_destroyed.
방향은 `_n|_e|_s|_w` 접미사이고, 없으면 `s`.
