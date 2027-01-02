# Credits

이 프로젝트에서 코드로 만든 모양을 `tools/prop-render/build.py` 가 Blender 로 아이소 미니어처와 같은 각도·빛에서
네 방향(N/E/S/W) 구운 그림이다. 모양은 `tools/prop-render/shapes.py`, `shapes_more.py`, `shapes_town.py`, `shapes_outdoor.py`, `shapes_yard.py` 에 있다. `mapTable` 말고는 외부 모델과 텍스처를 쓰지 않는다.

| 그림 | 모양 |
|---|---|
| counter | 좌우 끝이 칸 변에 맞는 나무 카운터 |
| coatRack | 외투 셋이 걸린 나무 옷걸이 |
| flowerbed | 작은 꽃이 핀 낮은 관목 셋 |
| cartUpturned | 엎어 놓은 헌 수레와 기대어 둔 바퀴 |
| forge | 달아오른 숯을 담은 벽돌 화덕, 쇠 연기 갓, 풀무 |
| wallCarving | 가는 탑, 반쪽 해, 화살을 깊게 새긴 매끈한 돌판(벽 조각 위에 겹친다) |
| waterPuddle, waterPool, cavePool | 바닥에 얕게 고인 물(한 칸, 흙바닥의 네 칸 x 네 칸, 굴 바닥의 세 칸 x 네 칸) |
| sarcophagus, sarcophagusOpen | 돌 석관(닫힌 것, 뚜껑이 비껴 열린 것) |
| safe | 띠쇠와 못을 박은 철제 금고 |
| mapTable | 지도를 펼친 긴 탁자. Kenney 의 긴 탁자 그림에 `tools/prop-render/map_table.py` 가 그린 지도를 얹었다 |
| clothBolts, clothPile | 천 두루마리를 쌓은 선반, 바닥에 쌓은 천 두루마리와 헌 옷더미 |
| ratTrap | 한쪽 끝의 문을 들어 올린 나무 상자 덫 |
| washtub | 빨래판을 꽂고 빨래를 걸친 낮은 나무 통 |
| innSignPost | 기둥의 가로대에 매단 간판. 양면에 맥주잔과 침대 |
| cliffLip, cliffLipB, cliffLipC | 땅이 끝나는 변을 따라 선 부서진 바위 턱(세 모양) |
| fallenLog | 이끼와 선반버섯이 붙은 쓰러진 통나무 |
| wildflowers | 흰 데이지, 붉은 양귀비, 푸른 수레국화 |
| reeds | 갈색 이삭이 달린 갈대 무더기 |
| bramble | 가시 돋은 줄기가 얽힌 덤불 |
| hangingHerbs | 벽의 가로대에 거꾸로 매단 약초 다발 넷 |
| lumberStack | 각재와 널을 켜켜이 쌓은 목재 더미(좌우 끝이 칸 변에 맞는다) |
| dressedStone | 깎다 만 돌 더미와 돌 부스러기, 나무망치 |
| stallRuined | 천막이 찢기고 틀만 남은 좌판 |

cliffLip 부터 stallRuined 까지는 AI 코딩 도우미(Claude)가 쓴 코드로 만들었다. 이미지·3D 생성 도구는 쓰지 않았다.

## Summary

| Asset | Author | License | Source | License file | Changes | AI |
|---|---|---|---|---|---|---|
| Room props modelled in code (counter, coat rack, flower bed, upturned cart, forge, wall carving, water puddles, sarcophagi, safe, cloth bolts, rat trap, washtub, inn sign post) | noizze games | Own work | https://github.com/YUChoe/karnas-client | | | |
| Outdoor props modelled in code (cliff edge rocks, fallen log, wild flowers, reeds, bramble, hanging herbs) | noizze games | Own work | https://github.com/YUChoe/karnas-client | | | Models built by Blender scripts written with an AI coding assistant; no image or 3D generation tools used |
| Yard and ruin props modelled in code (stacked lumber, half-dressed stone, ruined market stall) | noizze games | Own work | https://github.com/YUChoe/karnas-client | | | Models built by Blender scripts written with an AI coding assistant; no image or 3D generation tools used |
| Map table (long table) | Kenney | CC0 1.0 | https://kenney.nl/assets/isometric-miniature-library | ../kenney/LICENSE.txt | Drew a map on the table top | |
