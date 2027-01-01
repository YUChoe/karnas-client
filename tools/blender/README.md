# 외형 2단계 3D 자산 파이프라인(Blender 헤드리스)

`godot/assets/look3d/` 의 rig·부위 glb·텍스처·manifest 를 만든다. 형식은 작업 공간
`spec-drafts/char-appearance/stage2-impl/asset-format.md`(1판)를 따른다. 위키 `spec.client.char-appearance.design` 5.4.

## 준비

- Blender 5.2 LTS 휴대용 zip(blender.org). 기본 경로 `C:/Users/USER/tools/blender-5.2.5-windows-x64/`, 바꾸려면 `BLENDER_BIN`.
- Godot 4.7.1(`.import` 만들기). 바꾸려면 `GODOT_BIN`.
- 원본: Quaternius Standard zip 셋(Universal Base Characters, Modular Character Outfits - Fantasy,
  Universal Animation Library). 받은 그대로 저장소 밖에 보관한다(`C:/Users/USER/karnas-assets/quaternius/2026-12-12/`).

## 실행

```sh
bash tools/blender/build.sh C:/Users/USER/karnas-assets/quaternius/2026-12-12 [검수 그림.png]
```

같은 Blender·Godot 판이면 다시 돌려도 같은 파일이 나온다(manifest `rev` 는 결과 파일 해시로 정해진다).

## 파일

| 파일 | 하는 일 |
|---|---|
| `build.sh` | 아래를 차례로 돌린다. 임시 폴더는 끝나면 지운다 |
| `unpack.py` | zip 에서 쓰는 파일만 푼다(FBX·Unity 판, 새 판 옷은 빼고 옛 판 `Legacy` 옷만) |
| `build_assets.py` | Blender 진입점. rig, 부위, 텍스처, manifest 를 만든다 |
| `catalog.py` | 카탈로그 값 → 만드는 법(무료 판 부위·스크립트 변형), 덮는 몸 구역, 삼각형 몫, 대신 모양 제안 |
| `variants_hair.py` | 머리 변형 10(두피 쪽 줄이기, 꼬리·쪽·매듭·땋음 덧붙이기), 수염 자르기 6 |
| `variants_cloth.py` | 옷 변형: 상의 4(조끼·셔츠·기운·누빈), 소매 3(긴·짧은·걷은), 손목 2, 하의 3 |
| `textures.py` | 512px 회색조 알베도와 색 자리 마스크(B 천, G 가죽, A 쇠; 칠할 색은 재질 `mask_colours`), 무늬 텍스처 |
| `review.py` | 검수 장면: 모든 값 x 체형 2 를 한 장에(EEVEE). 결과 glb·텍스처를 다시 읽어 그린다 |
| `godot_import.py` | `.import` 를 만들고 가져오기 설정을 형식대로 맞춘다 |
| `lib/gltf_math.py` | glTF 의 뼈 행렬(바인드 자세 → rig 휴식 자세) |
| `lib/ops.py` | 메시 연산: 가중치, 손가락 합치기, 면 지우기, 삼각형 줄이기, 옷을 몸 밖으로 맞추기 |
| `lib/rig.py` | 동작 라이브러리 뼈대에서 손가락·끝 뼈를 빼고 동작 6개를 남겨 rig.glb 로 |
| `lib/parts.py` | 부위 읽기(rig 자세로 옮기기)와 glb 내보내기 |
| `lib/images.py` | PNG 읽기·줄이기·구역별 밝기 고르기·UV 삼각형 채우기·PNG 쓰기 |
| `lib/shapes.py` | 머리 틀, 겉면 쪽으로 줄이기, 기본 도형(타원체·관·땋음) 쌓기 |

## 처리 요점

- 뼈대: Universal Animation Library 뼈대(65관절)에서 손가락·끝 뼈 42개를 빼 23관절. 빠진 뼈의 가중치는 손·발 볼 뼈로 합친다.
- 몸·옷·머리는 각자의 바인드 자세(영웅 비율 몸)로 만들어져 있다. 점마다 `sum w * G_rig @ IBM_part` 로 rig 휴식 자세에
  옮겨 굽는다(시범에서 Godot 가 실행 중 하던 계산). 그래서 모든 부위의 바인드 자세가 rig 와 같다. 체형 2(여)도 rig 키에 맞춰진다.
- 몸 메시에서 모든 상의·하의가 덮는 구역(몸통·골반·허벅지)의 면은 지운다(클라이언트 셰이더가 늘 버리는 점이라 보이는 결과는 같다).
  그래서 몸의 목 아래 끝은 톱니다. 가까이 그리는 얼굴 초상만 목·가슴 위쪽 살갗(`bust_m`, `bust_f`)을 그 밑에 깐다.
- 삼각형: 인물 하나(몸 + 부위) 약 6천 이하가 되게 부위마다 몫을 정해 collapse 로 줄인다(`catalog.BUDGET`). 점마다 뼈 가중치 4개 이하.
- 색 자리: 옷 팩 ORM 텍스처의 금속·거칠기로 천·가죽·쇠를 나눈다(형식 2판 `mask_colours`). Ranger 는 천 = 부위 색,
  가죽 = 신발 색, 쇠 = 회색. Peasant 는 천·가죽 거칠기가 겹쳐 둘 다 부위 색이고 쇠만 회색이다.
  회색조는 구역마다 큰 밝기 차를 줄이고(평균 0.5, `mid`) 주름 같은 작은 무늬는 남긴다.
- 동작 이름 끝 `_Loop` 는 뗀다(Godot 가져오기가 이름을 바꾸지 않게).
- 내보내기 전에 점·면 순서를 좌표로 정렬한다(대칭 도형을 줄일 때 순서가 실행마다 달라지는 것을 막는다).
  땋음은 줄이면 결과 자체가 흔들려 처음부터 낮은 다각형으로 만든다.
- 다른 체형 옷·덮지 않는 소매는 그 체형 몸 겉면 밖으로 민다(`ops.fit_outside`). 덧붙인 꼬리·땋음은 높이로
  Head → neck_01 → spine_03 가중치를 준다.
