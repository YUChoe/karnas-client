class_name LoginPad
extends RefCounted

## 로그인·가입·최저 버전 화면의 패드 포커스(게임패드 design 5.2, 6.1, 12절 4단계 4-2).
##
## 화면 키보드는 없다(owner 결정). 패드로 글자 칸에 가면 포커스만 둔다. 글자는 키보드로 바로 친다.
## 방향 패드 위아래로 칸에서 나와 다음 칸·버튼(자동 로그인 체크 포함)으로 간다.
##   로그인 처음 포커스: 연결이 안 됐으면 [설정](연결 상태와 [다시 시도]가 있다), 저장된 계정이 있으면 [로그인],
##   없으면 아이디 칸. 가입에서 돌아오면 [가입]
##   가입 처음 포커스: 아이디 칸. B 는 화면 라우터의 Esc 길로 로그인에 돌아간다
##   최저 버전 창: 하나뿐인 버튼
## 화면 파일에는 붙이는 한 줄만 둔다. 비밀번호 칸의 글자는 읽지 않는다(비었는지만 본다).


static func attach_login(login: LoginScreen, translator: TranslatorService) -> FocusKeeper:
	var username := login.get_node("%UsernameEdit") as LineEdit
	var password := login.get_node("%PasswordEdit") as LineEdit
	var submit := login.get_node("%SubmitButton") as Control
	var register := login.get_node("%RegisterButton") as Control
	var settings := login.get_node("%SettingsButton") as Control
	var back_from_register := [false]
	login.register_requested.connect(func() -> void: back_from_register[0] = true)
	var first := func() -> Control:
		if back_from_register[0]:
			back_from_register[0] = false
			return register
		if not login.connected():
			return settings
		if not username.text.is_empty() and not password.text.is_empty():
			return submit
		return username
	return FocusKeeper.attach(login, first, func() -> String: return translator.t("ui.pad.hint.login") if translator != null else "")


static func attach_register(register: RegisterScreen, translator: TranslatorService) -> FocusKeeper:
	var username := register.get_node("%UsernameEdit") as Control
	return FocusKeeper.attach(register, func() -> Control: return username,
		func() -> String: return translator.t("ui.pad.hint.register") if translator != null else "")


static func attach_version_gate(gate: Control, translator: TranslatorService) -> FocusKeeper:
	var action := gate.get_node("%ActionButton") as Control
	return FocusKeeper.attach(gate, func() -> Control: return action,
		func() -> String: return translator.t("ui.pad.hint.window") if translator != null else "")
