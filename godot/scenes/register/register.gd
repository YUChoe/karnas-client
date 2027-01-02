class_name RegisterScreen
extends VBoxContainer

## 회원가입 화면.
##
## 계정 생성은 게임 채널의 `register` 로 한다. 인증 전에 보낼 수 있고 성공해도
## 로그인되지 않으므로, 조립 지점이 이어서 `login` 을 보낸다.
##
## 아이디·비밀번호 규칙은 `AccountRules` 가 서버와 같게 들고 있다. 입력하는 동안
## 칸 아래 한 줄에 규칙을 보이고, 틀리면 그 자리에 서버와 같은 문구 키로 사유를
## 보인다. 틀린 동안 가입 버튼은 꺼진다. 예약어와 중복은 서버만 판정하며, 그 거절
## 문구(`message`)도 해당 칸 아래에 띄운다.
##
## 만 14세 이상 확인 칸은 꺼진 채 시작한다. 켜지 않고 누르면 비밀번호 확인이 다를
## 때처럼 아래 줄에 까닭을 보이고 보내지 않는다.
##
## 개인정보 보관 약관의 동의 칸은 서버가 물을 때만(`set_privacy`) 나이 칸 아래에 보이고 같은 식으로 막는다.
##
## 이메일 칸(`EmailRow`)은 메일 기능이 생길 때까지 숨긴다. 숨긴 동안은 포커스를 받지 않고
## 요청에도 싣지 않는다. 다시 켤 때는 씬에서 `EmailRow` 를 보이게만 하면 된다.
##
## 안내 문구는 키와 params 로 들고 있는다. locale 이 바뀌면 같은 안내를 다른
## 언어로 다시 그려야 한다.

signal submitted(
	username: String, password: String, email: String, locale: String, age_confirmed: bool,
	privacy_agreed: bool)
signal cancelled

const MESSAGE_PREFIX := "ui.register."
const REJECTION_PREFIX := "ui.register.rejected."

const EMAIL_MAX := 254
## 폼의 줄 간격. 동의 칸이 있으면 좁혀 한 줄 늘어난 폼이 화면 높이 안에 들게 한다
const FORM_GAP := 10
const FORM_GAP_ASKING := 6

## 계약이 정의한 실패 사유
const KNOWN_REASONS: Array[String] = [
	"USERNAME_TAKEN", "VALIDATION_FAILED", "INTERNAL_ERROR",
]

@onready var _form: VBoxContainer = $Form
@onready var _title: Label = %TitleLabel
@onready var _username_label: Label = %UsernameLabel
@onready var _password_label: Label = %PasswordLabel
@onready var _confirm_label: Label = %ConfirmLabel
@onready var _email_label: Label = %EmailLabel
@onready var _username: LineEdit = %UsernameEdit
@onready var _password: LineEdit = %PasswordEdit
@onready var _confirm: LineEdit = %ConfirmEdit
@onready var _email_row: Control = %EmailRow
@onready var _email: LineEdit = %EmailEdit
@onready var _username_note: Label = %UsernameNote
@onready var _password_note: Label = %PasswordNote
@onready var _age: CheckBox = %AgeCheck
@onready var _privacy: PrivacyConsent = %PrivacyConsent
@onready var _submit: Button = %SubmitButton
@onready var _cancel: Button = %CancelButton
@onready var _message: Label = %MessageLabel

var _translator: TranslatorService = null
var _message_key := ""
var _message_params: Dictionary = {}
## 계정에 저장할 언어. 조립 지점이 현재 locale 을 넣어 준다
var _locale := "en"
var _busy := false
## 서버만 판정하는 거절(예약어·중복). 그 칸을 고칠 때까지 보인다
var _server_keys: Dictionary = {}


func _ready() -> void:
	for note: Label in [%UsernameNote, %PasswordNote]:
		TextSize.apply(note, 13)
	_submit.pressed.connect(_on_submit_pressed)
	_cancel.pressed.connect(_on_cancel_pressed)
	_username.text_submitted.connect(_on_text_submitted)
	_password.text_submitted.connect(_on_text_submitted)
	_confirm.text_submitted.connect(_on_text_submitted)
	_email.text_submitted.connect(_on_text_submitted)
	_username.text_changed.connect(_on_field_changed.bind("username"))
	_password.text_changed.connect(_on_field_changed.bind("password"))
	_age.toggled.connect(_on_check_toggled.bind(AccountRules.AGE_UNCONFIRMED))
	_privacy.toggled.connect(_on_check_toggled.bind(AccountRules.PRIVACY_NOT_AGREED))


func bind(translator: TranslatorService) -> void:
	_translator = translator
	_translator.locale_changed.connect(_on_locale_changed)
	_locale = _translator.get_locale()
	apply_texts()
	LoginPad.attach_register(self, translator)  # 게임패드 포커스(4단계)


func apply_texts() -> void:
	if _translator == null:
		return
	_title.text = _translator.t("ui.register.title")
	_username_label.text = _translator.t("ui.login.username")
	_password_label.text = _translator.t("ui.login.password")
	_confirm_label.text = _translator.t("ui.register.confirm")
	_email_label.text = _translator.t("ui.register.email")
	_age.text = _translator.t("ui.register.age")
	_privacy.apply_texts(_translator)
	_submit.text = _translator.t("ui.register.submit")
	_cancel.text = _translator.t("ui.register.cancel")
	_message.text = ("" if _message_key.is_empty()
		else _translator.t(_message_key, _message_params))
	_refresh_rules()


## 서버가 알린 `welcome.privacy`. 비었으면 동의를 묻지 않는다.
func set_privacy(privacy: Dictionary) -> void:
	_privacy.visible = not privacy.is_empty()
	_form.add_theme_constant_override("separation", FORM_GAP_ASKING if _privacy.visible else FORM_GAP)
	_privacy.set_terms(privacy)


## 화면을 열 때마다 입력을 비운다. 비밀번호가 화면에 남지 않게 한다.
func reset() -> void:
	_username.text = ""
	_password.text = ""
	_confirm.text = ""
	_email.text = ""
	_age.button_pressed = false
	_privacy.clear()
	_server_keys = {}
	clear_message()
	set_busy(false)


func set_busy(busy: bool) -> void:
	_busy = busy
	_refresh_rules()
	_username.editable = not busy
	_password.editable = not busy
	_confirm.editable = not busy
	_email.editable = not busy
	_age.disabled = busy
	_privacy.set_busy(busy)
	if busy:
		_set_message("ui.register.sending")


## 서버 거절. 규칙 키가 실려 오면 그 칸 아래에, 아니면 사유 코드별 문구를 보인다.
func show_rejection(reason_code: String, message: Dictionary = {}) -> void:
	_password.text = ""
	_confirm.text = ""
	var key := Protocol.as_string(message.get("key"))
	var field := AccountRules.field_of(key)
	if field == "username":
		# 아이디 칸 아래에 둔다. 그 칸을 고칠 때까지 남는다
		_server_keys[field] = key
		clear_message()
		set_busy(false)
		return
	set_busy(false)
	if not field.is_empty():
		# 비밀번호 칸은 방금 비웠고 확인 칸과 동의 칸에는 안내 줄이 없으므로 사유를 아래 줄에 남긴다
		_set_message(key, AccountRules.params_for(key))
		return
	if KNOWN_REASONS.has(reason_code):
		_set_message(REJECTION_PREFIX + reason_code)
	else:
		_set_message(REJECTION_PREFIX + "unknown", {"reason_code": reason_code})


func show_message(key: String, params: Dictionary = {}) -> void:
	set_busy(false)
	_set_message(key, params)


func clear_message() -> void:
	_message_key = ""
	_message_params = {}
	_message.text = ""


func focus_first() -> void:
	_username.grab_focus()


## 보내기 전 검증. 문제가 없으면 빈 문자열이다.
##
## Returns:
##   안내 문구 키. 첫 위반만 돌려준다. 규칙 키의 치환 값은 `AccountRules.params_for`
static func validation_key(
	username: String, password: String, confirm: String, email: String, age_confirmed: bool
) -> String:
	if username.is_empty() or password.is_empty():
		return MESSAGE_PREFIX + "need_required"
	var rule := AccountRules.username_error(username)
	if rule.is_empty():
		rule = AccountRules.password_error(password)
	if not rule.is_empty():
		return rule
	if password != confirm:
		return MESSAGE_PREFIX + "password_mismatch"
	if not email.is_empty():
		if email.length() > EMAIL_MAX or not _is_email(email):
			return MESSAGE_PREFIX + "email_format"
	if not age_confirmed:
		return AccountRules.AGE_UNCONFIRMED
	return ""


## 서버의 `EMAIL_PATTERN` 과 같은 규칙. 도달 가능성은 검증하지 않는다.
static func _is_email(email: String) -> bool:
	var pattern := RegEx.new()
	if pattern.compile("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$") != OK:
		return true
	return pattern.search(email) != null


## 칸 아래 안내를 다시 그리고 가입 버튼을 켜고 끈다. 빈 칸은 틀린 것으로 보이지
## 않지만 버튼은 꺼 둔다.
func _refresh_rules() -> void:
	var username := _username.text.strip_edges()
	var password := _password.text
	var username_key := Protocol.as_string(_server_keys.get("username"))
	if username_key.is_empty() and not username.is_empty():
		username_key = AccountRules.username_error(username)
	var password_key := "" if password.is_empty() else AccountRules.password_error(password)

	if _translator != null:
		_show_note(_username_note, username_key, "ui.register.username_rule",
			{"min": AccountRules.USERNAME_MIN, "max": AccountRules.USERNAME_MAX})
		_show_note(_password_note, password_key, "ui.register.password_rule",
			{"min": AccountRules.PASSWORD_MIN})

	var valid := (AccountRules.username_error(username).is_empty()
		and AccountRules.password_error(password).is_empty()
		and not _server_keys.has("username"))
	_submit.disabled = _busy or not valid


func _show_note(label: Label, error_key: String, rule_key: String,
		rule_params: Dictionary) -> void:
	if error_key.is_empty():
		FieldNote.show_rule(label, _translator.t(rule_key, rule_params))
	else:
		FieldNote.show_error(label, _translator.t(error_key, AccountRules.params_for(error_key)))


func _on_field_changed(_text: String, field: String) -> void:
	_server_keys.erase(field)
	_refresh_rules()


## 켜지 않아 보인 까닭은 그 칸을 만지면 지운다.
func _on_check_toggled(_on: bool, reason: String) -> void:
	if _message_key == reason:
		clear_message()


func _set_message(key: String, params: Dictionary = {}) -> void:
	_message_key = key
	_message_params = params
	if _translator != null:
		_message.text = _translator.t(key, params)


func _on_locale_changed(locale: String) -> void:
	_locale = locale
	apply_texts()


func _on_text_submitted(_text: String) -> void:
	_on_submit_pressed()


func _on_submit_pressed() -> void:
	var username := _username.text.strip_edges()
	var password := _password.text
	var confirm := _confirm.text
	var email := _email.text.strip_edges() if _email_row.visible else ""

	if _busy:
		return
	var failure := validation_key(username, password, confirm, email, _age.button_pressed)
	if failure.is_empty() and _privacy.visible and not _privacy.agreed():
		failure = AccountRules.PRIVACY_NOT_AGREED
	if not failure.is_empty():
		_set_message(failure, AccountRules.params_for(failure))
		return

	set_busy(true)
	submitted.emit(username, password, email, _locale, _age.button_pressed, _privacy.agreed())


func _on_cancel_pressed() -> void:
	cancelled.emit()
