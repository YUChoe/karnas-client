extends Node

## 조립 지점이자 화면 전환의 뿌리.
##
## 연결, 디스패처, 액션 송신, 상태 저장소를 엮는다. 각 부품은 서로를 직접 찾지
## 않고 이곳에서 주입받는다. autoload 식별자를 직접 참조하는 곳은 여기뿐이다.

const LOGIN_SCENE := preload("res://scenes/login/login.tscn")
const REGISTER_SCENE := preload("res://scenes/register/register.tscn")
const MAIN_SCENE := preload("res://scenes/main/main.tscn")
const READING_SCENE := preload("res://scenes/reading/reading.tscn")
const SETTINGS_SCENE := preload("res://scenes/settings/settings.tscn")

const LABEL_LOGOUT := "logout"


@onready var _connection: Connection = $Connection
@onready var _action_sender: ActionSender = $ActionSender
@onready var _screens: Control = %Screens
## 알림 줄. 화면 영역 밖 아래 여백 띠에 겹쳐 떠서 화면 영역 높이를 바꾸지 않는다
@onready var _notice: Label = %Notice

var _config: ClientConfig = null
var _dispatcher: Dispatcher = null
var _store: GameStateStore = null
var _translator: TranslatorService = null
var _login: LoginScreen = null
var _register: RegisterScreen = null
var _register_flow: RegisterFlow = null
var _login_flow: LoginFlow = null
var _main: MainScreen = null
var _inventory: InventoryScreen = null
var _journal: JournalScreen = null
var _offer: OfferScreen = null
var _dungeon_bar: DungeonBar = null
var _dungeon_reward: DungeonReward = null
var _combat: CombatScreen = null
var _approach: ApproachEntry = null
var _status: StatusScreen = null
var _market: MarketScreen = null
var _trade: TradeScreen = null
var _reading: ReadingScreen = null
var _settings: SettingsScreen = null
## 외형 만들기·바꾸기(모든 화면 위 막)
var _look: LookModal = null
## 화면 전환과 Esc
var _router := ScreenRouter.new()
## 설정 화면이 담고 있다. 예전에는 화면 최상단 줄에 있었다
var _indicator: ConnectionIndicator = null
## 콘텐츠 묶음 동기화와 게임 화면 진입 시점
var _content_sync: ContentSync = null
var _entry_gate: EntryGate = null
## 게임 화면에 한 번 들어왔는가. 화면 표시 상태로 판정하면 인벤토리나 상태
## 화면을 보는 중에 스냅샷이 오면 탐험 화면으로 밀려난다
var _in_game := false
## 안내 문구를 키로 들고 있는다. locale 이 바뀌면 다시 그려야 한다
var _notice_key := ""
var _notice_params: Dictionary = {}


func _ready() -> void:
	if LaunchGate.divert(self):
		return
	# 창모드만 지원한다. 크기 범위를 좁혀 레이아웃이 깨지는 폭을 줄인다
	WindowPolicy.attach(self)
	LegacyUserData.migrate()
	_config = ClientConfig.load_or_create()
	_store = get_node("/root/GameState") as GameStateStore
	_translator = get_node("/root/Translator") as TranslatorService
	_translator.set_locale(_config.locale)
	# 글자 모양 잡기와 줄바꿈이 엔진 locale 을 본다. 옵션을 준 모양과 상관없이 같게 한다
	TranslationServer.set_locale(_config.locale)
	_translator.locale_changed.connect(_on_locale_changed)

	_dispatcher = Dispatcher.new()
	_dispatcher.state = _store

	# 번역 계층이 먼저 실행 파일 번역을 읽었다. 검증된 캐시 묶음을 그 위에 합친다
	_content_sync = ContentSync.attach(self, _connection, _dispatcher, _translator)
	_entry_gate = EntryGate.new(_content_sync)
	_entry_gate.opened.connect(_on_entry_opened)

	_connection.set_dispatcher(_dispatcher)
	_connection.locale = _config.locale

	_action_sender.connection = _connection
	_action_sender.set_dispatcher(_dispatcher)

	_connection.state_changed.connect(_on_state_changed)
	_connection.protocol_unsupported.connect(_on_protocol_unsupported)
	_connection.channel_mismatch.connect(_on_channel_mismatch)
	_connection.closed.connect(_on_closed)

	_dispatcher.gateway_error.connect(_on_gateway_error)
	_dispatcher.action_rejected.connect(_on_action_rejected)
	_dispatcher.logout_result_received.connect(_on_logout_result)

	_action_sender.request_timed_out.connect(_on_request_timed_out)

	_store.resync_required.connect(_on_resync_required)
	_store.snapshot_received.connect(_on_snapshot_received)

	KeyBindings.ensure()
	add_child(_router)
	_build_screens()
	_clear_notice()
	print("%s\n접속 대상: %s (%s)" % [BuildInfo.load_current().describe(), _config.game_url(), _config.profile])
	_connection.open(_config.game_url())


## 순서가 중요하다. `@onready` 는 트리에 들어가야 차므로 `add_child` 전에 설정 메서드를 부르면 null 접근이다.
func _build_screens() -> void:
	_login = LOGIN_SCENE.instantiate()
	_screens.add_child(_login)
	_login.bind(_translator)
	_login.register_requested.connect(_show_register)
	_login.settings_requested.connect(_show_settings)
	_content_sync.syncing_changed.connect(_login.set_content_syncing)

	_login_flow = LoginFlow.new()
	_login_flow.bind(_action_sender, _login, _config, _store, _set_notice)
	_login_flow.accepted.connect(_on_login_accepted)
	_dispatcher.login_result_received.connect(_login_flow.on_result)

	_register = REGISTER_SCENE.instantiate()
	_screens.add_child(_register)
	_register.bind(_translator)
	_register.cancelled.connect(_show_login)

	_register_flow = RegisterFlow.new()
	_register_flow.bind(_action_sender, _register, _login)
	_register_flow.completed.connect(_show_login)
	_dispatcher.register_result_received.connect(_register_flow.on_result)

	_main = MAIN_SCENE.instantiate()
	_screens.add_child(_main)
	_main.bind(_store, _translator, _action_sender, _config.profile, _config)
	_main.settings_requested.connect(_show_settings)
	_main.notice_requested.connect(_report)
	# 서버 접근(`approach`)의 표시·알림·Esc 취소(combat-range C2)
	_approach = ApproachEntry.build(_main, _store, _action_sender, _report)
	# 소지품은 화면이 아니라 탐험 화면 가운데 영역 위 모달이다
	_inventory = InventoryEntry.build(_main, _store, _translator, _on_screen_action, _report)
	_journal = JournalEntry.build(self, _main, _store, _translator, _on_screen_action)
	# 두 모달은 겹쳐 열지 않는다
	_inventory.open_changed.connect(func(open: bool) -> void: if open: _journal.close())
	_journal.open_changed.connect(func(open: bool) -> void: if open: _inventory.close())
	# 재물 바치기(item 173 C2). 제단 팝오버가 열고 두 모달과 겹치지 않는다
	_offer = OfferEntry.build(_main, _store, _translator, _action_sender, [_inventory, _journal])
	# 던전 표시줄(item 173 C3). HUD 가운데에 붙고 나가기 확인을 묻는다
	_dungeon_bar = DungeonBar.attach(_main, _store, _translator, _action_sender)
	# 클리어 보상 패널과 입장·실패 중앙 알림(item 173 C4). 보상 패널은 세 모달과 겹치지 않는다
	_dungeon_reward = DungeonReward.attach(_main, _store, _translator, _dungeon_bar, [_inventory, _journal, _offer])
	DungeonNotice.attach(_main, _store, _translator)

	_combat = CombatEntry.build(_screens, _store, _translator, _main, _action_sender, _on_screen_action, _report)

	# 상태는 화면이 아니라 모든 화면 위 모달이다(item 203)
	_status = StatusEntry.build(self, _main, _store, _translator, _on_screen_action, _inventory, _journal)
	# 경매장 창도 모든 화면 위 모달이다(item 235). 다른 모달과 겹쳐 열지 않는다
	_market = MarketEntry.build(self, _main, _store, _translator, _action_sender,
		[_inventory, _journal, _status], _report)
	_trade = TradeEntry.build(self, _main, _store, _translator, _action_sender,
		[_inventory, _journal, _status], _report)

	_reading = READING_SCENE.instantiate()
	_screens.add_child(_reading)
	_reading.bind(_store, _translator)
	_reading.closed.connect(_show_main)
	_reading.action_requested.connect(_on_screen_action)

	ShopEntry.build(_screens, _store, _translator, _config, _dispatcher, _main, _router, _show_main, _on_screen_action)
	VersionGateEntry.build(_screens, _translator, _connection, _dispatcher, _router)

	# 설정 화면의 연결 상태는 여기서 배선한다. 트리에 넣은 뒤라야 `@onready` 가 차 있다
	_settings = SETTINGS_SCENE.instantiate()
	_screens.add_child(_settings)
	_settings.minimap_pulse_changed.connect(_main.set_minimap_pulse)
	_settings.bind(_translator, _config)
	DarkSettings.attach(_settings, _translator, _config, _store)
	_settings.closed.connect(_on_settings_closed)
	_settings.logout_requested.connect(_on_logout_requested)
	_settings.quit_requested.connect(_on_quit_requested)

	_indicator = _settings.connection_indicator()
	_indicator.bind(_connection, _translator)
	_indicator.reconnect_requested.connect(_on_reconnect_requested)

	_look = LookEntry.build(self, _main, _status, _store, _translator, _action_sender, _show_main)
	AboutEntry.build(self, _translator, _login, _settings, _store)
	# 탐험 화면의 게임패드 걷기·고르기(게임패드 1단계). 화면 전체 모달이 열려 있으면 쉰다. Menu 는 메뉴 창(4단계)
	MainPad.attach(self, _main, _store, _translator, _router,
		func() -> bool: return _look.visible or _market.visible or _trade.visible, _inventory.is_open,
		PadMenu.attach(self, _main, _store, _translator, _status, _journal, _dungeon_bar, _settings))

	_store.container_contents_received.connect(_on_container_contents)
	_store.readable_content_received.connect(_on_readable_content)
	_store.combat_changed.connect(_on_combat_changed)
	_store.dialogue_changed.connect(_on_dialogue_changed)

	_router.add(_login)
	_router.add(_register, _show_login)
	_router.add(_main, Callable(),
		func() -> bool: return _look.handle_escape() or _market.handle_escape() or _trade.handle_escape() or _status.handle_escape() or _inventory.handle_escape() or _journal.handle_escape() or _offer.handle_escape() 			or _dungeon_reward.handle_escape() or _main.handle_escape() or _approach.handle_escape())
	_router.add(_reading, _show_main)
	_router.add(_combat, Callable(), _combat.handle_escape)
	_router.add(_settings, _on_settings_closed)

	_login_flow.prefill()
	_show_login()


func _show_login() -> void:
	_show_only(_login)
	_login.set_busy(false)
	_entry_gate.reset()
	_in_game = false
	_login.focus_first()


## 회원가입 화면. 인증 전이므로 연결만 되어 있으면 열 수 있다.
func _show_register() -> void:
	_show_only(_register)
	_clear_notice()
	_register.reset()
	_register.focus_first()


## 설정 화면. 어드민과 로그아웃은 인증 상태에 따라 보인다.
##
## 로그인 전에도 열 수 있다.
func _show_settings() -> void:
	_show_only(_settings)
	_clear_notice()
	_settings.set_logout_available(_in_game)


## 열기 전 화면으로 돌아간다.
func _on_settings_closed() -> void:
	if _in_game:
		_show_main()
	else:
		_show_login()


func _show_main() -> void:
	_show_only(_main)
	_clear_notice()


func _show_inventory() -> void:
	if not _main.visible:
		_show_main()
	_inventory.open()


func _show_combat() -> void:
	_show_only(_combat)
	_clear_notice()


func _show_only(screen: Control) -> void:
	_router.show_only(screen)


## 대화는 탐험 화면 위의 모달이다. 다른 화면을 보는 중에 대화가 시작되면 탐험
## 화면으로 돌아온다. `is_active` 가 거짓이면 상태 저장소가 비운다.
func _on_dialogue_changed() -> void:
	if _in_game and not _store.dialogue.is_empty() and not _main.visible 			and not _combat.visible:
		_show_main()


## 전투가 시작되면 전투 화면으로, 끝나면 탐험 화면으로 돌아간다.
func _on_combat_changed() -> void:
	if _store.combat.is_empty():
		return
	if Protocol.as_bool(_store.combat.get("is_over")):
		# "전투 종료" 알림을 짧게 띄운 뒤 방 화면으로(전투 UI D4)
		if _combat.visible and not _combat.end_notice().is_playing():
			_combat.play_end(_show_main)
		return
	if not _combat.visible:
		CombatEntry.open(_combat, _main, _store, _show_combat)


## 화면이 요청한 액션을 보낸다. 화면이 네트워크 계층을 알지 않게 한다.
func _on_screen_action(verb: String, target_id: String, params: Dictionary) -> void:
	# 소모품을 쓰면 서버는 event 만 보내고 inventory 를 다시 밀지 않는다. 다음
	# 스냅샷까지 이미 없어진 물건이 목록에 남아 보이므로 미리 지운다. 거절되면
	# 되돌리고, 서버 목록이 오면 그 값이 이긴다
	if verb == "use" and _is_consumable(target_id):
		_store.hide_inventory_item(target_id)

	_action_sender.send_action(verb, target_id, params)


## 소지품에 있는 소모품인지 본다. 목록에 없으면 감출 것도 없다.
func _is_consumable(object_id: String) -> bool:
	if object_id.is_empty():
		return false

	for value: Variant in Protocol.as_array(_store.inventory.get("items")):
		var item: Dictionary = Protocol.as_dict(value)
		if Protocol.as_string(item.get("id")) == object_id:
			return Items.category_of(item) == "consumable"

	return false


## 본문이 도착하면 읽기 화면을 연다. 방과 소지품 어느 쪽에서 읽어도 같다.
func _on_readable_content(payload: Dictionary) -> void:
	_reading.show_content(payload)
	if not _reading.visible:
		_show_only(_reading)
		_clear_notice()


## 컨테이너를 열면 내용이 소지품 모달에 있으므로 모달을 연다.
func _on_container_contents(_container_id: String, _items: Array) -> void:
	if not _inventory.is_open() or not _main.visible:
		_show_inventory()


func _on_state_changed(state: Connection.State) -> void:
	_store.set_connection_state(int(state), _connection.get_reconnect_attempt())
	print("연결 상태: %s" % Connection.State.keys()[int(state)])

	if state == Connection.State.READY:
		_login.set_connected(true)
		_login_flow.try_auto_login()
		return

	if state == Connection.State.DISCONNECTED:
		# 응답이 올 수 없으므로 대기 중인 버튼을 되살린다
		_action_sender.clear_pending()
		# 서버 세션이 사라졌으므로 인증 상태도 버린다
		_store.reset_session()
		_login.set_connected(false)
		_show_login()


## 인증이 받아들여졌다. 계약이 이어서 보내는 스냅샷 셋을 기다린다.
func _on_login_accepted() -> void:
	_entry_gate.reset()
	_in_game = false
	print("로그인 성공: %s" % Protocol.as_string(_store.player.get("username"), "?"))


func _on_snapshot_received(kind: String) -> void:
	if not _store.authenticated or _in_game:
		return
	_entry_gate.on_snapshot(kind)


## 스냅샷과 콘텐츠 동기화가 모두 끝났다.
func _on_entry_opened() -> void:
	_in_game = true
	_show_main()
	_journal.prime()


func _on_logout_requested() -> void:
	_settings.set_logout_busy(true)
	var seq := _action_sender.send_request(Protocol.LOGOUT, {}, LABEL_LOGOUT)
	if seq == 0:
		_settings.set_logout_busy(false)


## 인증만 해제되고 연결은 유지된다. 다른 계정으로 다시 들어갈 수 있다.
func _on_logout_result(_payload: Dictionary) -> void:
	_settings.set_logout_busy(false)
	_show_login()
	_login.clear_message()
	_login.focus_first_empty()


## 거절 처리는 `RejectionPolicy` 가 정하고 실행만 여기서 한다(`NOT_APPLICABLE` 은 사유 문장이 있을 때만).
func _on_action_rejected(payload: Dictionary) -> void:
	var code := Protocol.as_string(payload.get("reason_code"), "UNKNOWN")
	var verb := Protocol.as_string(payload.get("verb"))
	var effect := RejectionPolicy.effect_for(code)
	# 나가기 확인(`dungeon.leave_confirm`)은 표시줄이 확인 창으로 묻는다
	if _dungeon_bar.handle_rejected(payload):
		return

	# 낙관적으로 감춘 소모품을 되돌린다. 서버가 쓰지 않았다고 답했다
	if verb == "use":
		_store.unhide_inventory_item(Protocol.as_string(payload.get("target")))

	# 이름 변경 거절은 그 화면이 안내한다. 잔여 시간이 담겨 오기 때문이다
	if RejectionPolicy.handled_by_status(verb, _status.visible):
		_status.show_rejection(payload)
		return

	match effect:
		RejectionPolicy.Effect.RESYNC_ROOM:
			_combat.forget_target(verb, Protocol.as_string(payload.get("target")))
			_action_sender.send_action("look")
		RejectionPolicy.Effect.RETURN_TO_LOGIN:
			# 연결은 살아 있고 서버 세션만 사라졌다
			_store.reset_session()
			_show_login()
			_login.show_message("ui.login.session_expired")
		RejectionPolicy.Effect.LOG_CLIENT_BUG:
			push_warning("클라이언트 버그: %s 가 %s 로 거절됐습니다" % [verb, code])
		_:
			# 버튼을 지운 뒤에도 서버가 실은 사유 문장(고정 사물 등)은 보인다
			if effect == RejectionPolicy.Effect.REMOVE_BUTTON:
				_main.on_not_applicable(verb, Protocol.as_string(payload.get("target")))
			var notice := RejectionPolicy.notice_message(payload)
			if (not notice.is_empty() and not RejectionPolicy.handled_by_screen(verb, _router.current() is ShopScreen)
					and not RejectionPolicy.handled_by_offer(verb, _offer.is_open())
					and not RejectionPolicy.handled_by_market(verb, _market.visible)
					and not RejectionPolicy.handled_by_trade(verb, _trade.visible)):
				_report(Protocol.as_string(notice.get("key")), Protocol.as_dict(notice.get("params")))


## 게임 행동의 거절·안내. 떠 있는 화면의 로그 한 곳에만 남긴다(`RejectionPolicy.sink_for`).
func _report(key: String, params: Dictionary = {}) -> void:
	match RejectionPolicy.sink_for(_main.visible, _combat.visible):
		RejectionPolicy.Sink.MAIN_LOG:
			_main.log_notice(key, params)
		RejectionPolicy.Sink.COMBAT_LOG:
			_combat.add_log_message({"key": key, "params": params})
		_:
			_set_notice(key, params)


func _on_request_timed_out(_seq: int, label: String) -> void:
	if label == RegisterFlow.LABEL:
		_register_flow.on_timed_out(label)
	elif label == LoginFlow.LABEL:
		_login_flow.on_timed_out(label)
	elif label == LABEL_LOGOUT:
		_settings.set_logout_busy(false)
		_set_notice("ui.notice.request_timeout", {"label": label})


func _on_protocol_unsupported(version: int) -> void:
	_set_notice("ui.notice.protocol_unsupported")
	push_warning("지원하지 않는 프로토콜 버전: %d" % version)


func _on_channel_mismatch(actual: String, expected: String) -> void:
	_set_notice("ui.notice.channel_mismatch",
		{"expected": expected, "actual": actual})


func _on_gateway_error(reason: String) -> void:
	_set_notice("ui.notice.gateway_error", {"reason": reason})


func _on_locale_changed(_locale: String) -> void:
	_render_notice()


func _set_notice(key: String, params: Dictionary = {}) -> void:
	_notice_key = key
	_notice_params = params
	_render_notice()


func _clear_notice() -> void:
	_notice_key = ""
	_notice_params = {}
	_notice.text = ""
	_notice.visible = false


func _render_notice() -> void:
	_notice.text = ("" if _notice_key.is_empty()
		else _translator.t(_notice_key, _notice_params))
	_notice.visible = not _notice.text.is_empty()


func _on_closed(code: int, reason: String) -> void:
	print("연결 종료 %d %s" % [code, reason])


## 엔티티 사본이 어긋났다. 방 전체를 다시 받는다.
func _on_resync_required(reason: String) -> void:
	push_warning("방 재동기화: %s" % reason)
	_action_sender.send_action("look")


func _on_reconnect_requested() -> void:
	_connection.open(_config.game_url())


## 사용자가 게임을 닫는다. 서버 세션은 연결이 끊기면서 정리된다.
func _on_quit_requested() -> void:
	print("사용자 종료")
	get_tree().quit()
