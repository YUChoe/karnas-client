extends TestCase

## 아이디·비밀번호·표시 이름 규칙(item 60).
##
## 서버 `game/account_rules.py` 와 `tests/unit/test_account_rules.py` 의 경계값을
## 옮겨 고정한다. 둘이 갈라지면 화면은 통과시켰는데 서버가 거절하거나 그 반대가 된다.
## 예약어·NPC·중복은 서버만 판정하므로 여기서는 통과해야 한다.


func test_아이디_길이_경계() -> void:
	assert_eq(AccountRules.username_error("abcdefg"), AccountRules.USERNAME_TOO_SHORT)
	assert_eq(AccountRules.username_error("abcdefgh"), "")
	assert_eq(AccountRules.username_error("a".repeat(16)), "")
	assert_eq(AccountRules.username_error("a".repeat(17)), AccountRules.USERNAME_TOO_LONG)


func test_아이디_문자와_시작_글자() -> void:
	assert_eq(AccountRules.username_error("hero_2026"), "")
	assert_eq(AccountRules.username_error("Hero2026x"), "")
	assert_eq(AccountRules.username_error("has space1"), AccountRules.USERNAME_INVALID_CHARS)
	assert_eq(AccountRules.username_error("dash-name1"), AccountRules.USERNAME_INVALID_CHARS)
	assert_eq(AccountRules.username_error("나그네나그네나그"), AccountRules.USERNAME_INVALID_CHARS)
	assert_eq(AccountRules.username_error("1hero2026"), AccountRules.USERNAME_INVALID_START)
	assert_eq(AccountRules.username_error("_hero2026"), AccountRules.USERNAME_INVALID_START)


## 서버와 같은 순서다. 문자 위반이 시작 글자보다 먼저다
func test_아이디_위반_순서() -> void:
	assert_eq(AccountRules.username_error("1"), AccountRules.USERNAME_TOO_SHORT)
	assert_eq(AccountRules.username_error("1 hero2026"), AccountRules.USERNAME_INVALID_CHARS)


func test_아이디_예약어는_서버가_판정한다() -> void:
	assert_eq(AccountRules.username_error("admin_kim"), "")


func test_비밀번호_길이와_바이트() -> void:
	assert_eq(AccountRules.password_error("test123"), AccountRules.PASSWORD_TOO_SHORT)
	assert_eq(AccountRules.password_error("test1234"), "")
	assert_eq(AccountRules.password_error("a".repeat(72)), "")
	assert_eq(AccountRules.password_error("a".repeat(73)), AccountRules.PASSWORD_TOO_LONG)
	# 한글은 UTF-8 로 세 바이트다. 24자면 72바이트, 25자면 넘는다
	assert_eq(AccountRules.password_error("가".repeat(24)), "")
	assert_eq(AccountRules.password_error("가".repeat(25)), AccountRules.PASSWORD_TOO_LONG)


func test_표시_이름_형식() -> void:
	assert_eq(AccountRules.display_name_error("나그"), AccountRules.DISPLAY_NAME_TOO_SHORT)
	assert_eq(AccountRules.display_name_error("abc"), AccountRules.DISPLAY_NAME_TOO_SHORT)
	assert_eq(AccountRules.display_name_error("가".repeat(13)), AccountRules.DISPLAY_NAME_TOO_LONG)
	assert_eq(AccountRules.display_name_error("나그 네네"), AccountRules.DISPLAY_NAME_INVALID_CHARS)
	assert_eq(AccountRules.display_name_error("nagne_01"), AccountRules.DISPLAY_NAME_INVALID_CHARS)
	assert_eq(AccountRules.display_name_error("ㄱㄴㄷㄹ"), AccountRules.DISPLAY_NAME_INVALID_CHARS)


func test_표시_이름_허용() -> void:
	for name: String in ["나그네1", "Badminton", "Hero2026", "가".repeat(12)]:
		assert_eq(AccountRules.display_name_error(name), "", name)
	# 예약어·NPC 는 서버가 판정한다
	assert_eq(AccountRules.display_name_error("Admin123"), "")


func test_길이_규칙의_치환_값() -> void:
	assert_eq(AccountRules.params_for(AccountRules.USERNAME_TOO_LONG), {"min": 8, "max": 16})
	assert_eq(AccountRules.params_for(AccountRules.PASSWORD_TOO_LONG), {"max_bytes": 72})
	assert_eq(AccountRules.params_for(AccountRules.DISPLAY_NAME_TOO_SHORT), {"min": 4, "max": 12})
	assert_eq(AccountRules.params_for("account.rule.username_reserved"), {})


func test_거절_키의_칸() -> void:
	assert_eq(AccountRules.field_of("account.rule.username_taken"), "username")
	assert_eq(AccountRules.field_of("account.rule.password_too_short"), "password")
	assert_eq(AccountRules.field_of("account.rule.display_name_npc"), "display_name")
	assert_eq(AccountRules.field_of(AccountRules.AGE_UNCONFIRMED), "age")
	assert_eq(AccountRules.field_of("account.name_change_cooldown"), "")


## 서버가 보내는 규칙 키가 모두 문구를 갖고, 치환 값이 남김없이 채워진다
func test_규칙_키가_모두_문구를_갖는다() -> void:
	var translator := TranslatorService.new()
	translator.load_translations()
	for field: String in ["username", "password", "display_name"]:
		for rule: String in _rules_of(field):
			var key := AccountRules.PREFIX + rule
			var text := translator.t(key, AccountRules.params_for(key))
			assert_true(text != key, key)
			assert_false(text.contains("{"), key)


func _rules_of(field: String) -> Array[String]:
	match field:
		"username":
			return ["username_too_short", "username_too_long", "username_invalid_chars",
				"username_invalid_start", "username_reserved", "username_taken"]
		"password":
			return ["password_too_short", "password_too_long"]
	return ["display_name_too_short", "display_name_too_long", "display_name_invalid_chars",
		"display_name_reserved", "display_name_npc", "display_name_taken"]
