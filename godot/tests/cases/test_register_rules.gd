extends TestCase

## 회원가입 입력 검증.
##
## 아이디·비밀번호 규칙은 `AccountRules` 가 서버(`game/account_rules.py`)와 같게
## 들고 있다. 이 파일은 가입 화면이 그것을 어떤 순서로 쓰는지와 화면 고유의
## 검사(필수 항목, 확인란, 이메일)를 고정한다.

const PREFIX := "ui.register."


func _key(username: String, password: String, confirm: String,
		email: String = "", age_confirmed: bool = true) -> String:
	return RegisterScreen.validation_key(username, password, confirm, email, age_confirmed)


func test_올바른_입력은_빈_문자열이다() -> void:
	assert_eq(_key("harness01", "test1234", "test1234"), "")


func test_이메일이_있어도_통과한다() -> void:
	assert_eq(_key("harness01", "test1234", "test1234", "a@b.co"), "")


func test_필수_항목이_비면_거절한다() -> void:
	assert_eq(_key("", "test1234", "test1234"), PREFIX + "need_required")
	assert_eq(_key("harness01", "", ""), PREFIX + "need_required")


## 형식 위반은 서버와 같은 규칙 키다. 세부 경계는 test_account_rules
func test_아이디_규칙은_서버_키로_거절한다() -> void:
	assert_eq(_key("harness", "test1234", "test1234"),
		AccountRules.USERNAME_TOO_SHORT)
	assert_eq(_key("1harness", "test1234", "test1234"),
		AccountRules.USERNAME_INVALID_START)
	assert_eq(_key("나그네나그네나그", "test1234", "test1234"),
		AccountRules.USERNAME_INVALID_CHARS)


func test_비밀번호_규칙은_서버_키로_거절한다() -> void:
	assert_eq(_key("harness01", "test123", "test123"),
		AccountRules.PASSWORD_TOO_SHORT)
	assert_eq(_key("harness01", "a".repeat(73), "a".repeat(73)),
		AccountRules.PASSWORD_TOO_LONG)


func test_확인란이_다르면_거절한다() -> void:
	assert_eq(_key("harness01", "test1234", "test4321"),
		PREFIX + "password_mismatch")


func test_이메일_형식을_본다() -> void:
	assert_eq(_key("harness01", "test1234", "test1234", "not-an-email"),
		PREFIX + "email_format")
	assert_eq(_key("harness01", "test1234", "test1234", "a@b"),
		PREFIX + "email_format")
	assert_eq(_key("harness01", "test1234", "test1234", "a b@c.co"),
		PREFIX + "email_format")


func test_나이_확인을_켜지_않으면_서버와_같은_키로_거절한다() -> void:
	assert_eq(_key("harness01", "test1234", "test1234", "", false), AccountRules.AGE_UNCONFIRMED)
	assert_eq(_key("harness01", "test1234", "test4321", "", false),
		PREFIX + "password_mismatch", "화면의 위쪽 칸을 먼저 알린다")


func test_계약이_정한_거절_사유가_모두_문구를_갖는다() -> void:
	var translator := TranslatorService.new()
	translator.load_translations()
	for reason: String in RegisterScreen.KNOWN_REASONS:
		var key := RegisterScreen.REJECTION_PREFIX + reason
		# 문구가 없으면 키가 그대로 나온다
		assert_true(translator.t(key) != key, key)
