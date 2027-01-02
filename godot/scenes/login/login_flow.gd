class_name LoginFlow
extends RefCounted

## 로그인 왕복과 자격 보관.
##
## 화면은 입력과 안내만 맡고 이 객체가 요청을 보내고 응답을 해석한다.
## `RegisterFlow` 와 같은 구조다. 조립 지점(`boot.gd`)이 화면 전환만 맡게 하려는
## 분리다.
##
## 저장된 자격으로 자동 로그인하는 것도 여기서 한다. 거절되면 저장을 버린다.
## 맞지 않는 자격으로 매번 다시 시도하면 실패 상한에 걸린다.
## 개인정보 보관 약관의 동의를 물은 것(`CONSENT_REQUIRED`)은 자격이 맞은 것이므로 버리지 않는다.

## 인증이 받아들여졌다. 조립 지점이 스냅샷을 기다린다
signal accepted

## `ActionSender` 가 응답을 기다릴 때 쓰는 표식
const LABEL := "login"

var _sender: ActionSender = null
var _screen: LoginScreen = null
var _config: ClientConfig = null
## 서버가 알린 선택 기능을 읽는다. 없으면 `login.features` 를 보내지 않는다
var _state: GameStateStore = null
## 알림 줄에 문구를 남긴다(`key`, `params`). 조립 지점이 넘긴다
var _notify: Callable = Callable()
## 접속 중에 오면 서버가 이어서 연결을 끊는 계정 알림
const SESSION_END_KEYS: Array[String] = [LoginScreen.SUSPENDED_KEY, LoginScreen.LEAVING_KEY]
## 연결이 끊긴 뒤 알림 줄에 남길 키(`SESSION_END_KEYS`). 없으면 빈 문자열
var _session_end_key := ""


func bind(
	sender: ActionSender, screen: LoginScreen, config: ClientConfig,
	state: GameStateStore = null, notify: Callable = Callable()
) -> void:
	_sender = sender
	_screen = screen
	_config = config
	_state = state
	_notify = notify
	_screen.submitted.connect(submit)
	if _state != null:
		_state.welcomed.connect(func() -> void: _screen.set_privacy(_state.privacy))
		_state.event_received.connect(_on_event)
		_state.connection_changed.connect(_on_connection_changed)


## 저장된 자격을 폼에 채운다. 자동 로그인 여부는 설정이 정한다.
func prefill() -> void:
	var saved := CredentialStore.load_credentials()
	if saved.is_empty():
		return

	_screen.prefill(
		Protocol.as_string(saved.get("username")),
		Protocol.as_string(saved.get("password")),
		_config.auto_login)


## 연결이 준비되면 부른다. 자동 로그인이 꺼져 있으면 입력을 기다린다.
func try_auto_login() -> void:
	if not _config.auto_login:
		_screen.focus_first_empty()
		return

	var saved := CredentialStore.load_credentials()
	if saved.is_empty():
		return

	submit(
		Protocol.as_string(saved.get("username")),
		Protocol.as_string(saved.get("password")),
		true)


## `agreed` 는 사용자가 동의 칸을 켜고 누른 것이다. 저절로 하는 로그인은 동의를 싣지 않는다.
func submit(username: String, password: String, remember: bool, agreed := false) -> void:
	_screen.set_busy(true)
	_config.auto_login = remember
	_config.save()

	if remember:
		CredentialStore.save_credentials(username, password)
	else:
		CredentialStore.clear()

	var fields := LoginFlow.login_fields(username, password, _state)
	if agreed:
		fields["privacy_version"] = Protocol.as_int(_state.privacy.get("version"))
	var seq := _sender.send_request(Protocol.LOGIN, fields, LABEL)
	if seq == 0:
		_screen.show_message("ui.login.send_failed")


func on_result(payload: Dictionary) -> void:
	if not Protocol.as_bool(payload.get("success")):
		if Protocol.as_string(payload.get("reason_code")) == LoginScreen.CONSENT_REQUIRED:
			print("로그인 전에 개인정보 보관 약관의 동의를 묻습니다")
			_screen.ask_privacy()
			return
		# 저장된 자격이 더 이상 맞지 않으므로 자동 로그인을 끈다
		CredentialStore.clear()
		_config.auto_login = false
		_config.save()
		var code := Protocol.as_string(payload.get("reason_code"), "UNKNOWN")
		print("로그인 거절: %s" % code)
		var message := Protocol.as_dict(payload.get("message"))
		_screen.show_rejection(code, Protocol.as_dict(message.get("params")))
		return

	# 계약이 room_info, player_state, inventory 를 이어서 보낸다. 셋을 모두 받을
	# 때까지 화면을 붙잡아 둔다
	_screen.hide_privacy()
	_screen.set_busy(true)
	accepted.emit()


## `login` 본문. 옛 서버(`welcome.features` 없음)에는 `features` 를 싣지 않는다.
static func login_fields(
	username: String, password: String, state: GameStateStore
) -> Dictionary:
	var fields: Dictionary = {"username": username, "password": password}
	if state == null:
		return fields
	var features := state.login_features()
	if not features.is_empty():
		fields["features"] = features
	return fields


## 연결이 끊기면 계정 정지나 탈퇴 신청으로 끊긴 것인지 보고 같은 문구를 알림 줄에 남긴다.
## 조립 지점이 상태를 저장소에 먼저 넣고 로그인 화면을 띄우므로 알림이 그 위에 남는다.
func _on_connection_changed() -> void:
	if _state.connection_state != Connection.State.DISCONNECTED:
		return
	if _session_end_key.is_empty() or not _notify.is_valid():
		return
	_notify.call(_session_end_key, {})
	_session_end_key = ""


func _on_event(entry: Dictionary) -> void:
	var key := Protocol.as_string(Protocol.as_dict(entry.get("message")).get("key"))
	if SESSION_END_KEYS.has(key):
		print("%s: 서버가 연결을 끊습니다" % key)
		_session_end_key = key


## 응답이 오지 않았다. 화면에 안내를 남긴다.
func on_timed_out(label: String) -> void:
	_screen.show_message("ui.notice.request_timeout", {"label": label})
