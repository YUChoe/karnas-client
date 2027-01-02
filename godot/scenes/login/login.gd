class_name LoginScreen
extends VBoxContainer

## 로그인 화면.
##
## 회원가입은 이 화면에서 시작한다. 계정 생성은 게임 채널의 `register` 이며
## 회원가입 화면이 맡는다. 여기서는 그 화면을 여는 신호만 낸다.
##
## 거절 사유 문구는 화면이 자체 보유한다. 서버가 `message.key` 를 함께 보내지만
## 실패 사유가 셋뿐이고 화면 맥락에 맞는 안내가 필요하다. 계정 정지와 탈퇴 예정만
## 서버 키(`account.suspended` 와 정지 끝 시각, `account.leaving`)를 쓴다. 접속 중에
## 끊길 때와 같은 문구다. 어드민 패널도 같은 방식이다(Task 11.1).
##
## 안내 문구는 키와 params 로 들고 있는다. locale 이 바뀌면 같은 안내를 다른
## 언어로 다시 그려야 한다.

signal submitted(username: String, password: String, remember: bool, privacy_agreed: bool)
signal register_requested
## 언어 선택과 연결 상태가 설정 화면에 있다. 로그인 전에도 닿아야 한다
signal settings_requested
## 정보 창(쓴 아셋의 출처와 라이선스). 로그인 전에도 볼 수 있다
signal about_requested

const REJECTION_PREFIX := "ui.login.rejected."
## 계약이 정의한 로그인 실패 사유. 사용자명 존재 여부를 구분해 알려주지 않는
## 것이 계정 열거 공격을 막는 조치이므로 문구도 구분하지 않는다.
const KNOWN_REASONS: Array[String] = [
	"INVALID_CREDENTIALS", "ALREADY_LOGGED_IN", "ACCOUNT_LOCKED",
]
## 관리자가 정지한 계정. 서버 문구(`account.suspended`)와 정지 끝 시각을 보인다
const ACCOUNT_SUSPENDED := "ACCOUNT_SUSPENDED"
const SUSPENDED_KEY := "account.suspended"
const SUSPENDED_UNTIL_KEY := "account.suspended_until"
## 탈퇴를 신청해 지워질 계정. 웹 계정 화면에서 취소할 때까지 들어올 수 없다
const ACCOUNT_LEAVING := "ACCOUNT_LEAVING"
const LEAVING_KEY := "account.leaving"
## 개인정보 보관 약관에 동의한 기록이 없는 계정. 동의 칸을 보이고 켜야 다시 보낸다
const CONSENT_REQUIRED := "CONSENT_REQUIRED"
const PRIVACY_KEY := "account.privacy_required"

@onready var _title: Label = %TitleLabel
@onready var _username_label: Label = %UsernameLabel
@onready var _password_label: Label = %PasswordLabel
@onready var _username: LineEdit = %UsernameEdit
@onready var _password: LineEdit = %PasswordEdit
@onready var _remember: CheckBox = %RememberCheck
@onready var _privacy: PrivacyConsent = %PrivacyConsent
@onready var _submit: Button = %SubmitButton
@onready var _message: Label = %MessageLabel
@onready var _register: Button = %RegisterButton
@onready var _settings: Button = %SettingsButton
@onready var _about: Button = %AboutButton
## 클라이언트 버전·채널. 번역하지 않는 값이라 한 번만 쓴다
@onready var _version: Label = %VersionLabel

var _translator: TranslatorService = null
var _message_key := ""
var _message_params: Dictionary = {}
var _content_label: Label = null
## 서버 연결 여부. 입력 잠금을 풀 때 로그인 버튼을 되살릴지 정한다
var _connected := true


func _ready() -> void:
	TextSize.apply(%VersionLabel as Label, 11)
	# 콘텐츠 내려받기 진행 표시. 로그인 안내 문구와 따로 둬 서로 덮지 않는다
	_content_label = Label.new()
	_content_label.name = "ContentLabel"
	_content_label.visible = false
	_message.add_sibling(_content_label)
	_submit.pressed.connect(_on_submit_pressed)
	_username.text_submitted.connect(_on_text_submitted)
	_password.text_submitted.connect(_on_text_submitted)
	_username.text_changed.connect(func(_text: String) -> void: hide_privacy())
	_privacy.toggled.connect(func(_on: bool) -> void: _clear_privacy_message())
	_register.pressed.connect(_on_register_pressed)
	_settings.pressed.connect(func() -> void: settings_requested.emit())
	_about.pressed.connect(func() -> void: about_requested.emit())
	_version.text = BuildInfo.load_current().short_label()


func bind(translator: TranslatorService) -> void:
	_translator = translator
	_translator.locale_changed.connect(_on_locale_changed)
	apply_texts()
	LoginPad.attach_login(self, translator)  # 게임패드 포커스(4단계)


## 서버에 붙어 로그인할 수 있는가.
func connected() -> bool:
	return _connected


func apply_texts() -> void:
	if _translator == null:
		return
	_title.text = _translator.t("ui.login.title")
	_username_label.text = _translator.t("ui.login.username")
	_password_label.text = _translator.t("ui.login.password")
	_remember.text = _translator.t("ui.login.remember")
	_privacy.apply_texts(_translator)
	_submit.text = _translator.t("ui.login.submit")
	_register.text = _translator.t("ui.login.register")
	_settings.text = _translator.t("ui.settings.title")
	_about.text = _translator.t("ui.about.title")
	_content_label.text = _translator.t("ui.content.syncing")
	_message.text = ("" if _message_key.is_empty()
		else _translator.t(_message_key, _message_params))


## 서버에서 콘텐츠 묶음을 받는 중이면 작게 알린다. 입력은 막지 않는다.
func set_content_syncing(syncing: bool) -> void:
	_content_label.visible = syncing
	if _translator != null:
		_content_label.text = _translator.t("ui.content.syncing")


## 저장된 자격으로 폼을 채운다. 자동 로그인은 호출 측이 결정한다.
func prefill(username: String, password: String, remember: bool) -> void:
	_username.text = username
	_password.text = password
	_remember.button_pressed = remember
	hide_privacy()


## 서버가 알린 `welcome.privacy`. 비었으면 묻지 않는 서버이므로 묻던 것도 거둔다.
func set_privacy(privacy: Dictionary) -> void:
	_privacy.set_terms(privacy)
	if privacy.is_empty():
		hide_privacy()


## 이 계정의 동의를 묻는다. 비밀번호가 맞은 것이므로 적은 것을 그대로 둔다.
func ask_privacy() -> void:
	_privacy.visible = true
	show_message(PRIVACY_KEY)
	_privacy.focus_check()


## 동의는 계정마다 묻는다. 아이디를 바꾸거나 로그인했으면 거둔다.
func hide_privacy() -> void:
	_privacy.visible = false
	_privacy.clear()
	_clear_privacy_message()


## 연결이 준비되지 않았으면 입력을 막는다.
func set_connected(connected: bool) -> void:
	_connected = connected
	_submit.disabled = not connected
	if connected:
		_username.editable = true
		_password.editable = true
	if not connected:
		_set_message("ui.login.not_connected")
	elif _message_key == "ui.login.not_connected":
		clear_message()


func set_busy(busy: bool) -> void:
	_submit.disabled = busy or not _connected
	_username.editable = not busy
	_password.editable = not busy
	if busy:
		_set_message("ui.login.signing_in")
	elif _message_key == "ui.login.signing_in":
		clear_message()


func show_rejection(reason_code: String, params: Dictionary = {}) -> void:
	set_busy(false)
	_password.text = ""
	if reason_code == ACCOUNT_SUSPENDED:
		var message := LoginScreen.suspended_message(params.get("until"))
		_set_message(Protocol.as_string(message.get("key")), Protocol.as_dict(message.get("params")))
	elif reason_code == ACCOUNT_LEAVING:
		_set_message(LEAVING_KEY)
	elif KNOWN_REASONS.has(reason_code):
		_set_message(REJECTION_PREFIX + reason_code)
	else:
		_set_message(REJECTION_PREFIX + "unknown", {"reason_code": reason_code})


## 정지 안내 메시지. `until` 은 UTC `YYYY-MM-DDTHH:MM:SSZ`, 무기한이면 null 이다.
static func suspended_message(until: Variant) -> Dictionary:
	var text := Protocol.as_string(until)
	if text.is_empty():
		return {"key": SUSPENDED_KEY, "params": {}}
	# 초는 버리고 UTC 임을 밝힌다: 2026-12-11T00:00:00Z → 2026-12-11 00:00 UTC
	if text.length() >= 16 and text.ends_with("Z"):
		text = "%s %s UTC" % [text.substr(0, 10), text.substr(11, 5)]
	return {"key": SUSPENDED_UNTIL_KEY, "params": {"until": text}}


func show_message(key: String, params: Dictionary = {}) -> void:
	set_busy(false)
	_set_message(key, params)


func clear_message() -> void:
	_message_key = ""
	_message_params = {}
	_message.text = ""


func focus_first_empty() -> void:
	if _username.text.is_empty():
		_username.grab_focus()
	else:
		_password.grab_focus()


## 화면에 들어올 때 첫 입력창에 포커스를 잡는다. 포커스를 명시하지 않으면
## 엔진이 탭 순서상 임의 컨트롤(자동로그인 체크박스)을 잡아, 바로 타이핑하려는
## 사용자의 기대와 어긋난다.
func focus_first() -> void:
	_username.grab_focus()


func _set_message(key: String, params: Dictionary = {}) -> void:
	_message_key = key
	_message_params = params
	if _translator != null:
		_message.text = _translator.t(key, params)


func _on_locale_changed(_locale: String) -> void:
	apply_texts()


func _on_text_submitted(_text: String) -> void:
	_on_submit_pressed()


func _on_submit_pressed() -> void:
	var username := _username.text.strip_edges()
	var password := _password.text
	if username.is_empty() or password.is_empty():
		_set_message("ui.login.need_both")
		return
	if _privacy.visible and not _privacy.agreed():
		_set_message(PRIVACY_KEY)
		return
	submitted.emit(username, password, _remember.button_pressed, _privacy.agreed())


func _clear_privacy_message() -> void:
	if _message_key == PRIVACY_KEY:
		clear_message()


func _on_register_pressed() -> void:
	register_requested.emit()
