extends SceneTree

## 경매장 창 화면을 PNG 로 저장한다(item 235). 서버 없이 계약의 예시 JSON 으로 만든 가짜 메시지
## (`tests/market_fixtures.gd`)를 디스패처에 넣어 그린다. 서버 구현이 필요한 끝에서 끝까지의 확인이 아니다.
## 창을 띄워야 하므로 `--headless` 는 쓰지 않는다.
##
##   godot --path godot --script res://tools/market_capture/market_capture.gd -- <출력 폴더> [장면...]
##
## 장면 이름을 주지 않으면 모두 저장한다. 파일 이름은 `market-<장면>-<언어>.png` 이다.

## 장면 이름 → 언어 목록. 한국어는 모두, 영어는 둘러보기와 몇 가지만 저장한다
const SCENES := {
	"browse": ["ko", "en"],
	"sell": ["ko", "en"],
	"mine": ["ko", "en"],
	"confirm": ["ko", "en"],
	"code": ["ko"],
	"code-invalid": ["ko"],
	"enroll": ["ko"],
	"empty": ["ko"],
	"reject": ["ko"],
}
const BACKDROP := Color("#1d1d2b")


## 보낸 프레임을 모으는 가짜 연결
class FakeConnection extends Connection:
	var counter := 0

	func next_seq() -> int:
		counter += 1
		return counter

	func send(_payload: Dictionary) -> bool:
		return true


var _state: GameStateStore = null
var _translator: TranslatorService = null
var _dispatcher: Dispatcher = null
var _sender: ActionSender = null
var _connection: FakeConnection = null
var _modal: MarketScreen = null
var _holder: Control = null


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("사용: -- <출력 폴더> [장면...]")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(args[0])
	var wanted: Array[String] = []
	for index: int in range(1, args.size()):
		wanted.append(args[index])
	_run(args[0], wanted)


func _run(out_dir: String, wanted: Array[String]) -> void:
	# 트리가 시작되기 전에는 노드의 준비가 미뤄진다. 한 프레임 기다린 뒤 시작한다
	await process_frame
	for scene: String in SCENES:
		if not wanted.is_empty() and not wanted.has(scene):
			continue
		for locale: String in Protocol.as_array(SCENES[scene]):
			await _setup(locale)
			await _play(scene)
			await _frames()
			var path := "%s/market-%s-%s.png" % [out_dir, scene, locale]
			if root.get_texture().get_image().save_png(path) != OK:
				push_error("저장하지 못했습니다: %s" % path)
			print("저장: ", path)
			_teardown()
	quit(0)


func _frames() -> void:
	for _i: int in 3:
		await process_frame


func _setup(locale: String) -> void:
	_state = GameStateStore.new()
	_translator = TranslatorService.new()
	_translator.load_translations()
	_translator.set_locale(locale)
	_dispatcher = Dispatcher.new()
	_dispatcher.state = _state
	_connection = FakeConnection.new()
	_sender = ActionSender.new()
	_sender.connection = _connection
	_sender.set_dispatcher(_dispatcher)
	_holder = Control.new()
	_holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(_holder)
	var backdrop := ColorRect.new()
	backdrop.color = BACKDROP
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_holder.add_child(backdrop)
	_modal = MarketEntry.create(_holder)
	_modal.bind(_state, _translator, _sender)
	_modal.set_gate(true)
	_feed({"type": "welcome", "protocol_version": 1, "channel": "game", "features": ["room_cells", "market"]})
	_state.apply_inventory(MarketFixtures.inventory())
	await process_frame


func _teardown() -> void:
	_holder.queue_free()
	for node: Node in [_sender, _connection, _state, _translator]:
		node.free()


func _feed(payload: Dictionary) -> void:
	_dispatcher.handle_frame(JSON.stringify(payload))


## 마지막으로 보낸 요청에 대한 서버 답으로 먹인다
func _answer(payload: Dictionary) -> void:
	var reply := payload.duplicate()
	reply["seq"] = _connection.counter
	_feed(reply)


func _open(unlocked: bool = true, enrolled: bool = true) -> void:
	_modal.open(MarketFixtures.NPC, _translator.pick({"en": "Auctioneer Osric", "ko": "경매인 오스릭"}))
	_answer(MarketFixtures.state(unlocked, enrolled))
	_answer(MarketFixtures.results())


func _first_listing() -> Dictionary:
	return Protocol.as_dict(Protocol.as_array(MarketFixtures.results().get("listings"))[0])


func _play(scene: String) -> void:
	match scene:
		"browse":
			_open()
			var browse: MarketBrowse = _modal.get_node("%BrowsePage")
			browse.select(MarketFixtures.CLOAK)
			await process_frame
			_answer(MarketFixtures.detail())
		"sell":
			_open()
			_modal.show_tab(MarketScreen.Tab.SELL)
			_answer(MarketFixtures.mine())
			var sell: MarketSell = _modal.get_node("%SellPage")
			sell.select("b8593baf-0001")
			var price: SpinBox = sell.get("_price")
			price.value = 48
			sell.call("_refresh_form")
		"mine":
			_open()
			_modal.show_tab(MarketScreen.Tab.MINE)
			_answer(MarketFixtures.mine())
		"confirm":
			_open()
			_modal.flow().begin(MarketIntents.buy(_first_listing(),
				ItemQuality.display_name(_first_listing(), _translator), _translator.t("premium.name")))
		"code":
			_open(false)
			_modal.flow().begin(MarketIntents.buy(_first_listing(),
				ItemQuality.display_name(_first_listing(), _translator), _translator.t("premium.name")))
			var code: LineEdit = _modal.get_node("%CodeEdit")
			code.text = "123"
		"code-invalid":
			_open(false)
			_modal.flow().begin(MarketIntents.buy(_first_listing(),
				ItemQuality.display_name(_first_listing(), _translator), _translator.t("premium.name")))
			_modal.flow().submit_code("000000")
			_answer(MarketFixtures.rejection("market_unlock", 0, "MFA_INVALID"))
		"enroll":
			_open(false, false)
			_modal.flow().begin(MarketIntents.buy(_first_listing(),
				ItemQuality.display_name(_first_listing(), _translator), _translator.t("premium.name")))
		"empty":
			_modal.open(MarketFixtures.NPC, _translator.pick({"en": "Auctioneer Osric", "ko": "경매인 오스릭"}))
			_answer(MarketFixtures.state(true))
			_answer(MarketFixtures.results(true))
		"reject":
			_open()
			_modal.flow().begin(MarketIntents.buy(_first_listing(),
				ItemQuality.display_name(_first_listing(), _translator), _translator.t("premium.name")))
			var ok: Button = _modal.get_node("%OverlayOk")
			ok.pressed.emit()
			_answer(MarketFixtures.rejection("market_buy", 0, "NOT_OPEN"))
