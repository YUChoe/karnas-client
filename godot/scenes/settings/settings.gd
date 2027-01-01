class_name SettingsScreen
extends VBoxContainer

## 설정 화면.
##
## 게임 진행과 무관한 것들을 모은다. 연결 상태, 화면 효과, 게임패드, 정보, 계정
## 관리(웹), 로그아웃, 종료다. 언어는 실행 옵션으로만 정하므로 여기 없다(`ClientConfig.launch_locale`).
##
## 연결 상태는 공용 컴포넌트를 그대로 담는다. 조립 지점이 그것을 `bind` 하고
## 신호를 받는다. 이 화면은 자리만 제공한다.

signal closed
signal logout_requested
signal quit_requested
## 정보 창(쓴 아셋의 출처와 라이선스)
signal about_requested
## 미니맵 현재 칸 맥박 선택. 설정 파일에 저장한 뒤 알린다. `bind` 때 처음 값도 알린다
signal minimap_pulse_changed(enabled: bool)

## 웹 계정 화면. 비밀번호 바꾸기, 2단계 인증, 탈퇴가 있다
const ACCOUNT_URL := "https://karnas.noizze.net/account/"

@onready var _title: Label = %TitleLabel
@onready var _indicator: ConnectionIndicator = %ConnectionIndicator
@onready var _pulse: CheckButton = %MinimapPulseCheck
@onready var _transition: CheckButton = %RoomTransitionCheck
@onready var _about: Button = %AboutButton
@onready var _account: Button = %AccountButton
@onready var _account_hint: Label = %AccountHint
@onready var _logout: Button = %LogoutButton
@onready var _quit: Button = %QuitButton
@onready var _close: Button = %CloseButton

var _translator: TranslatorService = null
var _config: ClientConfig = null
## 이 서버와 웹 계정 화면에 탈퇴가 있는가. 없으면 설명에서 말하지 않는다
var _leave_available := false
## 시험이 브라우저를 띄우지 않게 바꿔 끼운다
var url_opener: Callable = Callable(OS, "shell_open")


func _ready() -> void:
	_logout.pressed.connect(func() -> void: logout_requested.emit())
	_quit.pressed.connect(func() -> void: quit_requested.emit())
	_close.pressed.connect(func() -> void: closed.emit())
	_about.pressed.connect(func() -> void: about_requested.emit())
	_account.pressed.connect(_on_account_pressed)
	_pulse.toggled.connect(_on_pulse_toggled)
	_transition.toggled.connect(_on_transition_toggled)

	# 브라우저는 스크립트가 창을 닫는 것을 막는다. 눌러도 아무 일이 없는 버튼을
	# 두지 않는다
	_quit.visible = not OS.has_feature("web")


func bind(translator: TranslatorService, config: ClientConfig) -> void:
	_translator = translator
	_translator.locale_changed.connect(_on_locale_changed)
	_config = config
	_pulse.set_pressed_no_signal(config.minimap_pulse)
	_transition.set_pressed_no_signal(config.room_transition)
	minimap_pulse_changed.emit(config.minimap_pulse)
	PadSettings.attach(self, translator, config)  # 게임패드 칸과 포커스(4단계)
	apply_texts()


func apply_texts() -> void:
	if _translator == null:
		return
	_title.text = _translator.t("ui.settings.title")
	_about.text = _translator.t("ui.about.title")
	_account.text = _translator.t("ui.settings.account")
	_account_hint.text = _translator.t(
		"ui.settings.account.hint" if _leave_available else "ui.settings.account.hint_no_leave")
	_logout.text = _translator.t("ui.main.sign_out")
	_quit.text = _translator.t("ui.settings.quit")
	_pulse.text = _translator.t("ui.settings.minimap_pulse")
	_close.text = _translator.t("ui.settings.close")
	_transition.text = _translator.t("ui.settings.room_transition")


## 조립 지점이 공용 컴포넌트를 배선하려면 노드가 필요하다.
func connection_indicator() -> ConnectionIndicator:
	return _indicator


## 로그인 전에는 로그아웃할 것이 없다.
func set_logout_available(available: bool) -> void:
	_logout.visible = available


## 서버가 기능 `account_leave` 를 알리면 [계정 관리]의 설명에 탈퇴를 더한다.
func set_leave_available(available: bool) -> void:
	_leave_available = available
	apply_texts()


func set_logout_busy(busy: bool) -> void:
	_logout.disabled = busy


func _on_account_pressed() -> void:
	var opened: int = url_opener.call(ACCOUNT_URL)
	if opened != OK:
		push_warning("웹 계정 화면을 열지 못했습니다: %d" % opened)


func _on_pulse_toggled(enabled: bool) -> void:
	_config.minimap_pulse = enabled
	_config.save()
	minimap_pulse_changed.emit(enabled)


## 탐험 화면이 같은 설정 객체를 보므로 바로 반영된다.
func _on_transition_toggled(on: bool) -> void:
	_config.room_transition = on
	_config.save()


func _on_locale_changed(_locale: String) -> void:
	apply_texts()
