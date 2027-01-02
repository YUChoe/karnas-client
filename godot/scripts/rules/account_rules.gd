class_name AccountRules
extends RefCounted

## 아이디·비밀번호·표시 이름 규칙(owner 결정 2026-12-02, item 60).
##
## 서버 `src/mud_engine/game/account_rules.py` 와 같은 규칙과 같은 거절 키를 쓴다.
## 계약은 서버 `docs/protocol/admin.md` "계정 규칙" 이다. 여기서 보는 것은 입력만으로
## 판정할 수 있는 길이·문자·시작 글자뿐이다. 예약어·NPC 이름·중복은 서버만 판정하고
## 그 거절 문구를 화면이 그 칸 아래에 띄운다.
##
## 새로 만들거나 바꿀 때만 적용한다. 로그인은 옛 규칙으로 만든 짧은 아이디도 받아야
## 하므로 로그인 화면은 이 검사를 쓰지 않는다.

const USERNAME_MIN := 8
const USERNAME_MAX := 16
const PASSWORD_MIN := 8
## bcrypt 가 72바이트를 넘는 입력을 조용히 잘라낸다. 잘린 채 저장되면 뒷부분이
## 다른 비밀번호로도 인증에 성공한다
const PASSWORD_MAX_BYTES := 72
const DISPLAY_NAME_MIN := 4
const DISPLAY_NAME_MAX := 12

const PREFIX := "account.rule."
const USERNAME_TOO_SHORT := PREFIX + "username_too_short"
const USERNAME_TOO_LONG := PREFIX + "username_too_long"
const USERNAME_INVALID_CHARS := PREFIX + "username_invalid_chars"
const USERNAME_INVALID_START := PREFIX + "username_invalid_start"
const PASSWORD_TOO_SHORT := PREFIX + "password_too_short"
const PASSWORD_TOO_LONG := PREFIX + "password_too_long"
const DISPLAY_NAME_TOO_SHORT := PREFIX + "display_name_too_short"
const DISPLAY_NAME_TOO_LONG := PREFIX + "display_name_too_long"
const DISPLAY_NAME_INVALID_CHARS := PREFIX + "display_name_invalid_chars"
## 만 14세 이상 확인 칸을 켜지 않았다. 가입 화면과 서버가 같은 키를 쓴다
const AGE_UNCONFIRMED := PREFIX + "age_unconfirmed"
## 개인정보 보관 약관에 동의하지 않았다. 묻는 서버(`welcome.privacy`)에서만 쓴다
const PRIVACY_NOT_AGREED := PREFIX + "privacy_not_agreed"

## 한글 완성형 범위(가~힣)
const HANGUL_FIRST := 0xAC00
const HANGUL_LAST := 0xD7A3


## 새 아이디의 형식 위반 키. 문제가 없으면 빈 문자열이다. 서버와 같은 순서로 본다.
static func username_error(username: String) -> String:
	if username.length() < USERNAME_MIN:
		return USERNAME_TOO_SHORT
	if username.length() > USERNAME_MAX:
		return USERNAME_TOO_LONG
	for index: int in username.length():
		var code := username.unicode_at(index)
		if not (_is_ascii_letter(code) or _is_digit(code) or code == 95):
			return USERNAME_INVALID_CHARS
	if not _is_ascii_letter(username.unicode_at(0)):
		return USERNAME_INVALID_START
	return ""


## 비밀번호 위반 키. 길이는 글자 수, 상한은 UTF-8 바이트다.
static func password_error(password: String) -> String:
	if password.length() < PASSWORD_MIN:
		return PASSWORD_TOO_SHORT
	if password.to_utf8_buffer().size() > PASSWORD_MAX_BYTES:
		return PASSWORD_TOO_LONG
	return ""


## 새 표시 이름의 형식 위반 키. 한글 완성형·영문·숫자만, 공백 불가.
static func display_name_error(name: String) -> String:
	if name.length() < DISPLAY_NAME_MIN:
		return DISPLAY_NAME_TOO_SHORT
	if name.length() > DISPLAY_NAME_MAX:
		return DISPLAY_NAME_TOO_LONG
	for index: int in name.length():
		var code := name.unicode_at(index)
		var is_hangul := code >= HANGUL_FIRST and code <= HANGUL_LAST
		if not (is_hangul or _is_ascii_letter(code) or _is_digit(code)):
			return DISPLAY_NAME_INVALID_CHARS
	return ""


## 거절 키의 번역 치환 값. 서버의 `RULE_PARAMS` 와 같다.
static func params_for(key: String) -> Dictionary:
	match key:
		USERNAME_TOO_SHORT, USERNAME_TOO_LONG:
			return {"min": USERNAME_MIN, "max": USERNAME_MAX}
		PASSWORD_TOO_SHORT:
			return {"min": PASSWORD_MIN}
		PASSWORD_TOO_LONG:
			return {"max_bytes": PASSWORD_MAX_BYTES}
		DISPLAY_NAME_TOO_SHORT, DISPLAY_NAME_TOO_LONG:
			return {"min": DISPLAY_NAME_MIN, "max": DISPLAY_NAME_MAX}
	return {}


## 서버 거절 키가 어느 칸의 것인가. `username`, `password`, `display_name`, `age`, `privacy` 또는 빈 문자열.
static func field_of(key: String) -> String:
	if not key.begins_with(PREFIX):
		return ""
	for field: String in ["username", "password", "display_name", "age", "privacy"]:
		if key.begins_with(PREFIX + field + "_"):
			return field
	return ""


static func _is_ascii_letter(code: int) -> bool:
	return (code >= 65 and code <= 90) or (code >= 97 and code <= 122)


static func _is_digit(code: int) -> bool:
	return code >= 48 and code <= 57
