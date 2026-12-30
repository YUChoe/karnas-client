extends TestCase

## 메뉴 창과 나머지 창의 패드 버튼(게임패드 4단계 4-1): 메뉴 항목, B·Menu 닫기, 로그아웃 확인,
## 상태 처음 포커스, 기록 LB·RB 탭, 읽기 LT·RT 쪽, 큰 지도 옮기기·확대·상세·내 위치.

const MAIN_SCENE := preload("res://scenes/main/main.tscn")
const SETTINGS_SCENE := preload("res://scenes/settings/settings.tscn")
const READING_SCENE := preload("res://scenes/reading/reading.tscn")
const LOGIN_SCENE := preload("res://scenes/login/login.tscn")
## 가짜 전투 시작 메시지(combat_state)
const COMBAT_START := {"combat_id": "c-test", "is_over": false, "round": 1, "combatants": []}

var _state: GameStateStore = null
var _translator: TranslatorService = null
var _main: MainScreen = null
var _sender: ActionSender = null
var _root: Node = null
var _status: StatusScreen = null
var _journal: JournalScreen = null
var _settings: SettingsScreen = null
var _menu: PadMenu = null
var _dungeon: DungeonBar = null
var _actions: Array = []


func before_each() -> void:
	for node: Node in [_root, _main, _sender, _state, _translator, _settings]:
		if node != null:
			node.free()
	KeyBindings.ensure()
	PadInput.using_pad = true
	_state = GameStateStore.new()
	_translator = TranslatorService.new()
	_translator.load_translations()
	_translator.set_locale("ko")
	_actions = []
	_main = MAIN_SCENE.instantiate()
	_notify_ready(_main)
	_sender = ActionSender.new()
	_main.bind(_state, _translator, _sender)
	_root = Node.new()
	var inventory := InventoryEntry.create(_main)
	_notify_ready(inventory)
	InventoryEntry.wire(inventory, _main, _state, _translator, _record, func(_k: String, _p: Dictionary) -> void: pass)
	_journal = JournalEntry.create(_root)
	_notify_ready(_journal)
	JournalEntry.wire(_journal, _main, _state, _translator, _record)
	_journal.set_gate(true)
	_status = StatusEntry.create(_root)
	_notify_ready(_status)
	StatusEntry.wire(_status, _main, _state, _translator, _record, inventory, _journal)
	_status.set_gate(true)
	_settings = SETTINGS_SCENE.instantiate()
	_notify_ready(_settings)
	_settings.bind(_translator, ClientConfig.new())
	_dungeon = DungeonBar.attach(_main, _state, _translator, _sender)
	_menu = PadMenu.attach(_root, _main, _state, _translator, _status, _journal, _dungeon, _settings)
	_menu.notification(Node.NOTIFICATION_READY)


func _notify_ready(node: Node) -> void:
	for child: Node in node.get_children():
		_notify_ready(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)


func _record(verb: String, target: String, params: Dictionary) -> void:
	_actions.append([verb, target, params])


func _button(index: JoyButton) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = index
	event.pressed = true
	return event


func _trigger(axis: JoyAxis) -> InputEventJoypadMotion:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = 1.0
	return event


func _keeper(window: Node) -> FocusKeeper:
	return window.get_node("FocusKeeper") as FocusKeeper


func test_메뉴를_열면_첫_항목에_포커스가_가고_B_와_Menu_로_닫는다() -> void:
	_menu.open()
	_menu.keeper.tick()
	assert_eq(_menu.keeper.current_focus(), _menu.button(PadMenu.STATUS))
	assert_false(_menu.button(PadMenu.LEAVE).visible, "던전 밖에서는 굴에서 나가기가 없다")
	assert_true(_menu.handle(_button(JOY_BUTTON_B)))
	assert_false(_menu.visible)
	_dungeon.visible = true
	_menu.open()
	assert_true(_menu.button(PadMenu.LEAVE).visible, "던전 안에서는 굴에서 나가기")
	_dungeon.visible = false
	_menu.open()
	assert_true(_menu.handle(_button(JOY_BUTTON_START)))
	assert_false(_menu.visible)
	PadInput.using_pad = false


func test_메뉴_항목은_그_창을_연다() -> void:
	_menu.open()
	_menu.button(PadMenu.STATUS).pressed.emit()
	assert_false(_menu.visible, "고르면 메뉴는 닫힌다")
	assert_true(_status.visible, "상태")
	var opened: Array[String] = []
	_main.settings_requested.connect(func() -> void: opened.append("settings"))
	_menu.open()
	_menu.button(PadMenu.SETTINGS).pressed.emit()
	assert_eq(opened, ["settings"] as Array[String])
	_main.shop_requested.connect(func() -> void: opened.append("shop"))
	_menu.open()
	_menu.button(PadMenu.SHOP).pressed.emit()
	assert_eq(opened, ["settings", "shop"] as Array[String], "치장 상점(4-2)")
	PadInput.using_pad = false


func test_로그아웃은_확인_창의_확인을_눌러야_된다() -> void:
	var asked: Array[String] = []
	_settings.logout_requested.connect(func() -> void: asked.append("logout"))
	_menu.open()
	var logout := _menu.button(PadMenu.LOGOUT)
	assert_eq(str(logout.get_meta("pad_confirm")), "ui.pad.confirm.logout")
	var dialog := _menu.keeper.ask(logout)
	assert_eq(asked, [] as Array[String])
	dialog.canceled.emit()
	assert_eq(asked, [] as Array[String], "취소면 하지 않는다")
	dialog.confirmed.emit()
	assert_eq(asked, ["logout"] as Array[String])
	PadInput.using_pad = false


func test_상태의_처음_포커스는_흡수_버튼이_없으면_닫기다() -> void:
	_status.open()
	var keeper := _keeper(_status.get_node("%Frame"))
	keeper.tick()
	assert_eq(keeper.current_focus(), _status.get_node("%StatusClose"))
	PadInput.using_pad = false


func test_기록은_LB_RB_로_탭을_넘긴다() -> void:
	var keeper := _keeper(_journal.get_node("%Frame"))
	_journal.open()
	assert_eq(_journal.current_tab(), JournalModel.TAB_ACTIVE)
	assert_true(keeper.handle_action(_button(JOY_BUTTON_RIGHT_SHOULDER)))
	assert_eq(_journal.current_tab(), JournalModel.TAB_DONE)
	assert_eq(keeper.current_focus(), _journal.get_node("%DoneTab"), "넘긴 탭 버튼에 포커스")
	keeper.handle_action(_button(JOY_BUTTON_LEFT_SHOULDER))
	assert_eq(_journal.current_tab(), JournalModel.TAB_ACTIVE)
	PadInput.using_pad = false


func test_읽기는_LT_RT_로_쪽을_넘긴다() -> void:
	var reading: ReadingScreen = READING_SCENE.instantiate()
	_root.add_child(reading)
	_notify_ready(reading)
	reading.bind(_state, _translator)
	reading.action_requested.connect(_record)
	reading.show_content({"object_id": "book", "page": 2, "total_pages": 3, "content": {"en": "x", "ko": "x"}})
	var keeper := _keeper(reading)
	assert_true(keeper.handle_action(_trigger(JOY_AXIS_TRIGGER_RIGHT)))
	assert_eq(_actions, [["read", "book", {"page": 3}]])
	keeper.handle_action(_trigger(JOY_AXIS_TRIGGER_LEFT))
	assert_eq(_actions[1], ["read", "book", {"page": 1}])
	assert_eq(keeper.first.call(), reading.get_node("%ReadingClose"))
	PadInput.using_pad = false


func test_큰_지도는_LT_RT_확대_A_상세_Y_내_위치_스틱_옮기기다() -> void:
	var window := _main.get_node("%Minimap").get_node("%WorldMapWindow") as WorldMapWindow
	var canvas := window.get_node("%WorldCanvas") as MapCanvas
	canvas.size = Vector2(400, 300)
	canvas.set_data({Vector2i(0, 0): {"terrain": "plains"}}, Vector2i(0, 0), true)
	var size := canvas.cell_size
	assert_true(window.pad.handle(_trigger(JOY_AXIS_TRIGGER_RIGHT)))
	assert_true(canvas.cell_size > size, "RT 확대")
	window.pad.handle(_trigger(JOY_AXIS_TRIGGER_LEFT))
	assert_eq(canvas.cell_size, size, "LT 축소")
	window.pad.handle(_button(JOY_BUTTON_A))
	assert_contains(window.pad.detail(), "(0, 0)", "가운데 칸 상세")
	window.pad.pan(Vector2(1, 0), Vector2i.ZERO, 1.0)
	assert_eq(window.pad.detail(), "", "옮기면 상세를 지운다")
	assert_ne(canvas.cell_at(canvas.size / 2.0), Vector2i(0, 0), "스틱으로 옮겼다")
	window.pad.handle(_button(JOY_BUTTON_Y))
	assert_eq(canvas.cell_at(canvas.size / 2.0), Vector2i(0, 0), "Y 내 위치로")
	PadInput.using_pad = false


func _dialogue() -> Dictionary:
	return {"dialogue_id": "d-test", "speaker": {"id": "3914fbe8-0000-4000-8000-000000000101",
		"name": {"en": "Marcus", "ko": "마르쿠스"}}, "lines": [{"en": "Hello.", "ko": "안녕."}],
		"choices": [], "is_active": true, "input": null}


func test_전투가_시작되면_메뉴와_로그아웃_확인_창이_닫힌다() -> void:
	var asked: Array[String] = []
	_settings.logout_requested.connect(func() -> void: asked.append("logout"))
	_menu.open()
	var dialog := _menu.keeper.ask(_menu.button(PadMenu.LOGOUT))
	_state.apply_combat_state(COMBAT_START)
	assert_false(_menu.visible, "전투를 가리지 않는다")
	assert_false(dialog.visible)
	dialog.confirmed.emit()
	assert_eq(asked, [] as Array[String], "남은 확인 창의 A 로 로그아웃되지 않는다")
	PadInput.using_pad = false


func test_대화가_열리면_메뉴가_닫힌다() -> void:
	_menu.open()
	_state.apply_dialogue(_dialogue())
	assert_false(_menu.visible)
	PadInput.using_pad = false


func test_설정이_가려지면_게임_종료_확인_창은_누르지_않고_닫힌다() -> void:
	var quit: Array[String] = []
	_settings.quit_requested.connect(func() -> void: quit.append("quit"))
	var keeper := _keeper(_settings)
	keeper.tick()
	var dialog := keeper.ask(_settings.get_node("%QuitButton") as Button)
	_settings.visible = false  # 라우터가 전투 화면으로 바꾼다
	keeper.tick()
	dialog.confirmed.emit()
	assert_eq(quit, [] as Array[String])
	_settings.visible = true
	PadInput.using_pad = false


## 정보 창은 실제 조립처럼 트리 안에 붙인다. 트리 밖이면 _ready 보다 bind 가 먼저 불린다. 쓴 시험이 free 한다
func _about() -> AboutScreen:
	var login: LoginScreen = LOGIN_SCENE.instantiate()
	_root.add_child(login)
	_notify_ready(login)
	return AboutEntry.build((Engine.get_main_loop() as SceneTree).root, _translator, login, _settings, _state)


func test_패드로_연_정보_창은_전투가_시작되면_닫힌다() -> void:
	var about := _about()
	about.open()
	_keeper(about.get_node("%Frame")).tick()
	_state.apply_combat_state(COMBAT_START)
	assert_false(about.visible, "전투를 가리고 A 가 양쪽에 가지 않게")
	about.free()
	PadInput.using_pad = false


func test_마우스로_연_정보_창은_전투가_시작되어도_지금처럼_둔다() -> void:
	PadInput.using_pad = false
	var about := _about()
	about.open()
	_keeper(about.get_node("%Frame")).tick()
	_state.apply_combat_state(COMBAT_START)
	assert_true(about.visible)
	about.free()


func _map_pad() -> MainPad:
	var pad := MainPad.new()
	pad.bind(_main, _state, _translator, ScreenRouter.new(), Callable(), Callable())
	_root.add_child(pad)
	return pad


func test_패드로_연_큰_지도는_전투가_시작되면_닫히고_마우스로_연_것은_남는다() -> void:
	var pad := _map_pad()
	var window := _main.get_node("%Minimap").get_node("%WorldMapWindow") as WorldMapWindow
	window.visible = true
	window.visibility_changed.emit()  # 트리 밖이라 엔진이 보내지 않는다
	assert_true(window.pad.opened_by_pad)
	_state.apply_combat_state(COMBAT_START)
	pad.close_covered_map()
	assert_false(window.visible, "패드로 연 지도")
	PadInput.using_pad = false
	window.visible = true
	window.visibility_changed.emit()
	pad.close_covered_map()
	assert_true(window.visible, "마우스로 연 지도는 그대로")
	window.visible = false