# Credits

외형 2단계 3D 인물 자산이다. Quaternius 의 무료(Standard) 팩 셋에서 쓰는 부위만 골라 `tools/blender/` 스크립트로
고쳐 만들었다(뼈대 맞추기, 손가락 뼈 빼기, 삼각형 줄이기, 512px 회색조 텍스처와 색 자리 마스크, 부위 변형).
라이선스 원문은 LICENSE.txt.

| 팩(페이지) | 받은 파일 | 팩 안 라이선스 파일 | 쓴 것 |
|---|---|---|---|
| Universal Base Characters, https://quaternius.itch.io/universal-base-characters | `Universal Base Characters[Standard].zip` 128,968,391B | `License_Standard.txt`(2025-08-18): CC0 1.0 Universal | 영웅 비율 몸 남·여, 눈, 눈썹, 머리 5, 수염 1, 텍스처 |
| Modular Character Outfits - Fantasy, https://quaternius.itch.io/modular-character-outfits-fantasy | `Modular Character Outfits - Fantasy[Standard].zip` 268,858,118B | `License_Standard.txt`(2025-11-15): CC0 1.0 Universal | 옛 판(`Legacy/Exports`) 옷 Peasant·Ranger 의 몸통·팔·다리·발 부위, 텍스처 |
| Universal Animation Library, https://quaternius.itch.io/universal-animation-library | `Universal Animation Library[Standard].zip` 15,904,933B | `License.txt`(2026-06-17): CC0 1.0 Universal | 뼈대, 동작 7(Idle, Walk, Sitting_Idle, Sword_Attack, Hit_Chest, Death01, Fixing_Kneeling) |

## 라이선스 판에 대해

- 우리가 쓰는 파일은 2026-12-12(08:43~08:44 UTC) itch.io 에서 받은 무료 판이다. 받은 zip 안의 라이선스 파일은 셋 모두
  CC0 1.0 Universal 이고, 같은 날 itch 페이지 셋의 라이선스 칸도 "Creative Commons Zero v1.0 Universal" 이다.
- Quaternius 사이트의 라이선스 페이지(https://quaternius.com/license.html)는 2026-08-28 부터 "Quaternius Asset License (QAL)
  v1.0" 이다. 우리는 그 뒤에 받았으나 받은 파일 자체의 라이선스는 CC0 1.0 이다.
- 받은 원본 zip 은 저장소 밖에 그대로 보관한다(받은 날짜·크기·SHA-256 을 함께 적은 README 포함).

## Summary

빌드의 `licenses/THIRD_PARTY.md` 가 이 표를 모은다(`scripts/collect-licenses.py`).

| Asset | Author | License | Source | Changes |
|---|---|---|---|---|
| Universal Base Characters (Standard, downloaded 2026-12-12) | Quaternius | CC0 1.0 | https://quaternius.itch.io/universal-base-characters | Selected parts; rig matched, finger bones removed, meshes reduced, 512px greyscale textures with colour masks |
| Modular Character Outfits - Fantasy (Standard, downloaded 2026-12-12) | Quaternius | CC0 1.0 | https://quaternius.itch.io/modular-character-outfits-fantasy | Selected outfit parts; rig matched, meshes reduced, 512px greyscale textures with colour masks |
| Universal Animation Library (Standard, downloaded 2026-12-12) | Quaternius | CC0 1.0 | https://quaternius.itch.io/universal-animation-library | Seven animations kept; finger bones removed |
