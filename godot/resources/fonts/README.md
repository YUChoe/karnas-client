# UI 글꼴

웹 빌드는 OS 글꼴로 대체(fallback)하지 못한다. 엔진 기본 글꼴은 라틴 문자만 있어 한글과
이모지·기호가 네모로 나왔다. 아래 서브셋을 테마(`resources/theme/theme.tres`)의 기본 글꼴과
대체 글꼴로 건다. 데스크톱도 같은 글꼴을 먼저 쓰고, 여기 없는 글자(한자 등)만 OS 글꼴에서 찾는다.

| 파일 | 원본 | 담은 글자 | 라이선스 |
|---|---|---|---|
| `NotoSansKR-UI.woff2` | Noto Sans KR (wght 400) | 라틴, 문장 부호, 화살표, 한글 음절 11,172자, 호환 자모 | `OFL-NotoSansKR.txt` |
| `NotoEmoji-UI.woff2` | Noto Emoji 흑백 (wght 400) | 쓰는 이모지만 | `OFL-NotoEmoji.txt` |
| `NotoSansSymbols2-UI.woff2` | Noto Sans Symbols 2 | 위 둘에 없는 기호만 | `OFL-NotoSansSymbols2.txt` |
| `NotoSansSymbols-UI.woff2` | Noto Sans Symbols (wght 400) | 위 셋에 없는 기호만 | `OFL-NotoSansSymbols.txt` |
| `Anton-Title.woff2` | Anton Regular | 타이틀 로고 'noizze games' 의 글자만 | `OFL-Anton.txt` |

모두 SIL Open Font License 1.1 이다. 서브셋은 이름 테이블(저작권, 라이선스 항목)을 그대로
유지한다. 예약 글꼴 이름은 Noto Sans KR 의 'Source' 하나이며 쓰지 않는다. Anton 은 예약 글꼴
이름이 없다. `Anton-Title.woff2` 는 테마에 걸지 않고 타이틀 화면(`scenes/title/title.gd`)만 쓴다.

앱 아이콘(`resources/icon/`)의 'K' 는 Berkshire Swash 글리프를 외곽선 path 로 바꾼 그림이다.
글꼴 파일은 넣지 않고 라이선스(`OFL-BerkshireSwash.txt`)와 아래 표의 한 줄만 둔다. 예약 글꼴
이름은 글꼴을 고쳐 배포할 때의 제한이라 그림에는 해당하지 않는다. 다시 그리는 법은 `scripts/build-icon.py`.

번역 문구나 코드에 새 기호를 넣었으면 `scripts/build-fonts.py` 를 다시 돌린다. 어느 글꼴에도
없는 글자가 있으면 그 스크립트가 실패한다. 다시 돌리지 않고 커밋하면 데스크톱은 OS 글꼴로
대체해 멀쩡해 보여도 웹에서만 네모가 나온다. 단위 테스트 `tests/cases/test_font_coverage.gd` 가
같은 규칙으로 모은 글자를 커밋된 서브셋과 대조해 이것을 잡는다.

## Summary

빌드의 `licenses/THIRD_PARTY.md` 가 이 표를 모은다(`scripts/collect-licenses.py`). 저작자는 각 OFL
파일의 저작권 줄이다.

| Asset | Author | License | Source | License file | Changes |
|---|---|---|---|---|---|
| Noto Sans KR (font) | Adobe | SIL OFL 1.1 | https://fonts.google.com/noto/specimen/Noto+Sans+KR | OFL-NotoSansKR.txt | Weight 400 instance, subset to the characters the game needs |
| Noto Emoji (font) | Google LLC | SIL OFL 1.1 | https://fonts.google.com/noto/specimen/Noto+Emoji | OFL-NotoEmoji.txt | Weight 400 instance, subset to the emoji the game uses |
| Noto Sans Symbols 2 (font) | The Noto Project Authors | SIL OFL 1.1 | https://fonts.google.com/noto/specimen/Noto+Sans+Symbols+2 | OFL-NotoSansSymbols2.txt | Subset to the symbols the game uses |
| Noto Sans Symbols (font) | The Noto Project Authors | SIL OFL 1.1 | https://fonts.google.com/noto/specimen/Noto+Sans+Symbols | OFL-NotoSansSymbols.txt | Weight 400 instance, subset to the symbols the game uses |
| Anton (font) | The Anton Project Authors | SIL OFL 1.1 | https://fonts.google.com/specimen/Anton | OFL-Anton.txt | Subset to the letters of the title logo |
| Berkshire Swash (font, outlined in the app icon) | Brian J. Bonislawsky DBA Astigmatic (AOETI) | SIL OFL 1.1 | https://fonts.google.com/specimen/Berkshire+Swash | OFL-BerkshireSwash.txt | One glyph converted to outlines for the app icon; the font file is not included |
