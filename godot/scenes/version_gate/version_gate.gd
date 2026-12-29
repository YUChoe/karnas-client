class_name VersionGateScreen
extends VBoxContainer

## 클라이언트 버전 거부 안내 화면(배포 tasks 4.3 최소판, 서버 client_gate).
##
## 서버가 `error`(`CLIENT_VERSION_MISMATCH`)를 보내고 연결을 닫으면 이 화면만 보인다. 재접속하지
## 않는다. 웹은 새로고침, Windows 는 빌드에 박힌 itch 페이지를 연다. 응답에 담긴 값으로 URL 을
## 만들지 않는다(배포 R4). 문구는 키로 들고 있어 locale 이 바뀌면 다시 그린다.

const KEY_TITLE := "ui.version_gate.title"
const KEY_MESSAGE := "error.client_version_mismatch"
const KEY_MESSAGE_WEB := "error.client_version_mismatch.web"
const KEY_OPEN := "ui.version_gate.open_download"
const KEY_RELOAD := "ui.version_gate.reload"
const KEY_REQUIRED := "ui.version_gate.required"
## 새 Windows 빌드를 받는 곳(itch.io `noizzegame/karnas`, Restricted)
const DOWNLOAD_URL := "https://noizzegame.itch.io/karnas"

@onready var _title: Label = %TitleLabel
@onready var _message: Label = %MessageLabel
@onready var _link: Label = %LinkLabel
@onready var _action: Button = %ActionButton
@onready var _version: Label = %VersionLabel

var _translator: TranslatorService = null
var _is_web := false
## 서버가 알려 준 값(`data`). 화면 표시에만 쓴다
var _client_version := ""
var _min_version := ""


func _ready() -> void:
	TextSize.apply(%VersionLabel as Label, 12)
	_action.pressed.connect(_on_action)
	apply_texts()


func bind(translator: TranslatorService, is_web: bool = OS.has_feature("web")) -> void:
	_translator = translator
	_is_web = is_web
	_translator.locale_changed.connect(func(_l: String) -> void: apply_texts())
	apply_texts()
	LoginPad.attach_version_gate(self, translator)  # 게임패드 포커스(4단계)


## 거부 응답의 값을 받아 다시 그린다.
func show_rejection(payload: Dictionary) -> void:
	var data := Protocol.as_dict(payload.get("data"))
	_client_version = Protocol.as_string(data.get("client_version"))
	if _client_version.is_empty():
		_client_version = BuildInfo.load_current().client_version
	_min_version = Protocol.as_string(data.get("min_version"))
	apply_texts()


func message_key() -> String:
	return KEY_MESSAGE_WEB if _is_web else KEY_MESSAGE


func apply_texts() -> void:
	# 트리에 들어가기 전(`@onready` 가 비어 있음)에는 `_ready` 가 다시 부른다
	if _translator == null or _title == null:
		return
	_title.text = _translator.t(KEY_TITLE)
	_message.text = _translator.t(message_key(), {"client_version": _client_version})
	_link.text = "" if _is_web else DOWNLOAD_URL
	_link.visible = not _is_web
	_action.text = _translator.t(KEY_RELOAD if _is_web else KEY_OPEN)
	_version.text = "" if _min_version.is_empty() else _translator.t(KEY_REQUIRED, {
		"client_version": _client_version, "min_version": _min_version})


func _on_action() -> void:
	if _is_web:
		JavaScriptBridge.eval("window.location.reload()")
		return
	var opened := OS.shell_open(DOWNLOAD_URL)
	if opened != OK:
		push_warning("내려받기 페이지를 열지 못했습니다: %d" % opened)
