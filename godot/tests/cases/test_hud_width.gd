extends TestCase

## 탐험 화면 윗줄 폭. 줄의 최소 폭이 탐험 화면 폭(캔버스 1280 - 여백 24×2)을 넘으면 화면이 양옆으로
## 넓어져 HP 글자·목록 손잡이·[설정]·나침반이 잘린다(itch v21 코볼드 굴 입구, 영어).
## 던전 표시줄을 HUD 와 한 줄에 두면 영어에서 넘친다. 그래서 HUD 아래 줄에 선다. 영어 HUD 꼬리표가
## 로그 문장(Your wounds run deep. You are out of breath.)이면 둘이 함께일 때 넘친다. 그래서 짧은 낱말이다.
##
## 창 크기는 1280×720 고정이고(`WindowPolicy`) 캔버스는 늘이기로 그 크기를 지키므로 이 폭 하나만 본다.
## 트리 밖이라 컨테이너의 최소 크기 캐시가 갱신되지 않는다. 글자 칸의 최소 크기에서 줄 폭을 직접 더한다.

const MAIN_SCENE := preload("res://scenes/main/main.tscn")
const ExploreCase := preload("res://tests/cases/test_explore_layout.gd")
## 탐험 화면 폭. `boot.tscn` 의 Margin 여백이 양옆 24 다
const SCREEN_WIDTH := 1280.0 - 24.0 * 2

const DUNGEONS := {
	"kobold_den": {"en": "Kobold Den", "ko": "코볼드 굴"},
	"goblin_den": {"en": "Goblin Den", "ko": "고블린 굴"},
}

var _state: GameStateStore = null
var _translator: TranslatorService = null
var _sender: ActionSender = null
var _connection: ExploreCase.FakeConnection = null
var _dispatcher: Dispatcher = null
var _main: MainScreen = null
var _bar: DungeonBar = null


func before_each() -> void:
	for node: Node in [_main, _sender, _connection, _state, _translator]:
		if node != null:
			node.free()
	KeyBindings.ensure()
	_state = GameStateStore.new()
	_dispatcher = Dispatcher.new()
	_dispatcher.state = _state
	_translator = TranslatorService.new()
	_translator.load_translations()
	_connection = ExploreCase.FakeConnection.new()
	_sender = ActionSender.new()
	_sender.connection = _connection
	_sender.set_dispatcher(_dispatcher)
	_main = MAIN_SCENE.instantiate()
	_notify_ready(_main)
	_main.bind(_state, _translator, _sender)
	_bar = DungeonBar.attach(_main, _state, _translator, _sender)
	# 기록 버튼은 퀘스트가 있으면 선다(`JournalEntry.wire`). 가장 넓은 경우로 세운다
	var journal := _main.get_node("%JournalButton") as Button
	journal.visible = true
	_translator.locale_changed.connect(func(_locale: String) -> void:
		journal.text = _translator.t("ui.journal.open"))
	_receive({"type": "player_state", "player": {"hp": 100, "max_hp": 100, "stamina": 5, "max_stamina": 5}})


func _notify_ready(node: Node) -> void:
	for child: Node in node.get_children():
		_notify_ready(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)


func _receive(payload: Dictionary) -> void:
	_dispatcher.handle_frame(JSON.stringify(payload))


func _dungeon_room(dungeon_id: String, state: String) -> void:
	_receive({"type": "room_info", "room": {"id": "r-inst-5", "x": -12, "y": 2, "exits": ["north"],
		"instance": {"dungeon_id": dungeon_id, "name": DUNGEONS[dungeon_id], "instance_id": "i1",
			"index": 5, "total": 5, "state": state, "local": [1, 1], "expires_in": 3599}},
		"entities": [], "nearby_rooms": [], "nearby_radius": null})


## 보이는 자식만 센다. 가로 상자는 자식 폭과 사이 간격의 합, 세로 상자는 가장 넓은 자식이다
static func _width(control: Control) -> float:
	var box := control as BoxContainer
	if box == null:
		return maxf(control.get_minimum_size().x, control.custom_minimum_size.x)
	var total := 0.0
	var shown := 0
	for child: Node in box.get_children():
		var item := child as Control
		if item == null or not item.visible:
			continue
		var width := _width(item)
		total = maxf(total, width) if box.vertical else total + width
		shown += 1
	if not box.vertical and shown > 1:
		total += box.get_theme_constant(&"separation") * (shown - 1)
	return maxf(total, box.custom_minimum_size.x)


func _assert_fits(note: String) -> void:
	var hud := _width(_main.get_node("%Hud") as Control)
	assert_true(hud <= SCREEN_WIDTH, "%s HUD %.0f > %.0f" % [note, hud, SCREEN_WIDTH])
	if _bar.visible:
		var bar := _width(_bar)
		assert_true(bar <= SCREEN_WIDTH, "%s 던전 표시줄 %.0f > %.0f" % [note, bar, SCREEN_WIDTH])


func test_세계_방의_HUD_는_화면_폭_안이다() -> void:
	for locale: String in ["en", "ko"]:
		_translator.set_locale(locale)
		_receive({"type": "room_info", "room": {"id": "r-altar", "x": -12, "y": 2, "exits": []}, "entities": []})
		assert_false(_bar.visible)
		_assert_fits(locale)


func test_던전_방의_HUD_와_표시줄은_화면_폭_안이다() -> void:
	for locale: String in ["en", "ko"]:
		_translator.set_locale(locale)
		for dungeon_id: String in DUNGEONS:
			for state: String in ["active", "cleared"]:
				_dungeon_room(dungeon_id, state)
				assert_true(_bar.visible)
				_assert_fits("%s %s %s" % [locale, dungeon_id, state])


## 가장 넓은 경우: 두 꼬리표와 상태 아이콘 넷(쉬기·짐 초과·상처·숨참), 세 자리 수치, 던전 안
func test_꼬리표와_상태_아이콘이_모두_서도_화면_폭_안이다() -> void:
	_receive({"type": "player_state", "player": {"hp": 199, "max_hp": 999, "stamina": 99, "max_stamina": 999,
		"resting": true, "overweight": 1.5}})
	var vitals := _main.get_node("%HudVitals")
	var icons := 0
	for child: Node in vitals.get_children():
		if child is TextureRect and (child as Control).visible:
			icons += 1
	assert_eq(icons, 4, "상태 아이콘")
	for locale: String in ["en", "ko"]:
		_translator.set_locale(locale)
		assert_eq((vitals.get_node("%ConditionTag") as Label).text,
			"Wounded Winded" if locale == "en" else "상처가 깊다. 숨이 차다.")
		_assert_fits("%s 세계" % locale)
		for dungeon_id: String in DUNGEONS:
			for state: String in ["active", "cleared"]:
				_dungeon_room(dungeon_id, state)
				_assert_fits("%s %s %s" % [locale, dungeon_id, state])

