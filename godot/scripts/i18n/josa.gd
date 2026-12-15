class_name Josa
extends RefCounted

## 한국어 조사 고르기. 서버 `game/naming/josa.py` 와 같은 규칙이다(spec.server.nethack-items
## design 6.3). 번역 문장의 `{target|을}` 표기가 쓴다(`TranslatorService`).
##
## - 한글: (코드 − 0xAC00) % 28 이 0 이 아니면 받침. 으로/로 는 ㄹ 받침도 "로".
## - 숫자: 끝자리를 읽는 소리(영·일·이·삼·사·오·육·칠·팔·구), 끝이 0 이면 십·백·천·만.
## - 로마자: 끝 글자 간이 규칙(l 은 ㄹ, m·n·ng 는 받침, 그 밖은 받침 없음).
## - 괄호·따옴표로 끝나면 그 묶음을 떼고 앞 낱말로 판정한다(앞이 없으면 묶음 안 낱말).

## 표기에 쓰는 낱말 → (받침 있을 때, 없을 때)
const FORMS := {
	"은": ["은", "는"], "는": ["은", "는"],
	"이": ["이", "가"], "가": ["이", "가"],
	"을": ["을", "를"], "를": ["을", "를"],
	"과": ["과", "와"], "와": ["과", "와"],
	"으로": ["으로", "로"], "로": ["으로", "로"],
}
const CLOSE_TO_OPEN := {
	")": "(", "]": "[", "」": "「", "』": "『", "\"": "\"", "'": "'", "”": "“", "’": "‘",
}
## 받침 값. NONE 은 받침 없음, RIEUL 은 ㄹ, 그 밖의 양수는 받침 있음
const NONE := 0
const RIEUL := 8
const HANGUL_FIRST := 0xAC00
const HANGUL_LAST := 0xD7A3
## 끝자리 숫자를 읽을 때의 받침
const DIGIT_FINAL := {
	"0": 21, "1": RIEUL, "2": NONE, "3": 16, "4": NONE,
	"5": NONE, "6": 1, "7": RIEUL, "8": RIEUL, "9": NONE,
}
## 끝 0 의 개수별 받침: 십 ㅂ, 백 ㄱ, 천 ㄴ(그 이상 만 ㄴ)
const ZEROS_FINAL := {1: 17, 2: 1, 3: 4}


## 표기 낱말인가(`을`, `를`, `으로` 등)
static func is_form(form: String) -> bool:
	return FORMS.has(form)


## `word` 끝소리에 맞는 조사 하나. 모르는 표기는 그대로 돌려준다.
static func pick(word: String, form: String) -> String:
	if not FORMS.has(form):
		return form
	var pair: Array = FORMS[form]
	var final := final_consonant(word)
	if final == NONE:
		return str(pair[1])
	if str(pair[0]) == "으로" and final == RIEUL:
		return str(pair[1])
	return str(pair[0])


## 끝소리 받침. NONE 은 받침 없음, RIEUL 은 ㄹ, 그 밖의 값은 받침 있음
static func final_consonant(word: String) -> int:
	var text := _strip_wrapped(word)
	if text.is_empty():
		return NONE
	var last := text.unicode_at(text.length() - 1)
	if last >= HANGUL_FIRST and last <= HANGUL_LAST:
		return (last - HANGUL_FIRST) % 28
	var last_char := text.right(1)
	if last_char.is_valid_int():
		var digits := _trailing_digits(text)
		var zeros := digits.length() - digits.rstrip("0").length()
		if zeros > 0 and not digits.lstrip("0").is_empty():
			return Protocol.as_int(ZEROS_FINAL.get(zeros, 4))
		return Protocol.as_int(DIGIT_FINAL[last_char])
	var lower := text.to_lower()
	if lower.ends_with("l"):
		return RIEUL
	if lower.ends_with("m") or lower.ends_with("n") or lower.ends_with("ng"):
		return 1
	return NONE


static func _trailing_digits(text: String) -> String:
	var start := text.length()
	while start > 0 and text.substr(start - 1, 1).is_valid_int():
		start -= 1
	return text.substr(start)


static func _strip_wrapped(word: String) -> String:
	var text := word.strip_edges(false, true)
	while not text.is_empty() and CLOSE_TO_OPEN.has(text.right(1)):
		var opener: String = CLOSE_TO_OPEN[text.right(1)]
		var start := text.rfind(opener, text.length() - 2) if text.length() >= 2 else -1
		if start < 0:
			text = text.left(text.length() - 1).strip_edges(false, true)
			continue
		var before := text.left(start).strip_edges(false, true)
		if before.is_empty():
			return text.substr(start + 1, text.length() - start - 2).strip_edges()
		text = before
	return text
