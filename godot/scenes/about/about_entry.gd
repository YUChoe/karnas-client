class_name AboutEntry
extends RefCounted

## 정보 창 조립. 조립 지점(`boot.gd`)이 한 줄로 부른다.
##
## 창은 조립 지점 바로 아래(모든 화면 위)에 붙어 화면 전체를 덮는다. 로그인 화면과 설정 화면의 [정보]
## 단추가 연다. 연결이나 인증 상태와 무관하므로 로그인 전에도, 게임 안에서도 같은 창이다.

const SCENE := preload("res://scenes/about/about.tscn")


static func build(root: Node, translator: TranslatorService, login: LoginScreen,
		settings: SettingsScreen, state: GameStateStore = null) -> AboutScreen:
	var modal: AboutScreen = SCENE.instantiate()
	root.add_child(modal)
	modal.bind(translator)
	# 내보낸 빌드에 목록이 실제로 들어갔는지 로그로 본다
	print("정보 창 목록: 아셋 %d개" % modal.entry_count())
	login.about_requested.connect(modal.open)
	settings.about_requested.connect(modal.open)
	# 게임패드(4단계): 처음 포커스는 [닫기]. 방향으로 링크·버튼, 오른쪽 스틱으로 굴리기
	var keeper := FocusKeeper.attach(modal.get_node("%Frame") as Control,
		func() -> Control: return modal.get_node("%AboutClose") as Control,
		func() -> String: return translator.t("ui.pad.hint.about"))
	# 패드로 연 정보 창은 전투가 시작되거나 대화가 열리면 닫는다. 화면 위에 남아 전투를 가리고 A 가 양쪽에 가지 않게.
	# 마우스·키보드로 연 창은 지금처럼 둔다
	if state != null:
		var close_if_pad := func() -> void:
			if modal.visible and keeper.opened_by_pad:
				modal.close()
		state.combat_changed.connect(func() -> void:
			if CombatEntry.in_combat(state.combat):
				close_if_pad.call())
		state.dialogue_changed.connect(func() -> void:
			if not state.dialogue.is_empty():
				close_if_pad.call())
	return modal
