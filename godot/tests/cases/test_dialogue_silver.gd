extends TestCase

## 대화 창 머리의 은화. 인벤토리와 같은 값·글이고, 거래 뒤 서버가 보내는 상태로 창을 닫지 않고 바뀐다.

const MODAL_SCENE := preload("res://scenes/dialogue/dialogue_modal.tscn")
const INVENTORY_SCENE := preload("res://scenes/inventory/inventory.tscn")
const HudWidth := preload("res://tests/cases/test_hud_width.gd")
## 탐험 화면 폭(1280 - 여백 24×2)에서 창 안쪽 여백 14×2 와 두 칸 사이를 뺀 것 가운데 대사 쪽(1.22 : 1)의 폭
const HEADER_WIDTH := (1280.0 - 24.0 * 2 - 14.0 * 2 - 32.0) * 1.22 / 2.22
## 머리줄에서 화자 이름에 남아야 하는 폭
const SPEAKER_WIDTH := 200.0

var _translator: TranslatorService = null
var _state: GameStateStore = null
var _dispatcher: Dispatcher = null
var _modal: DialogueModal = null
var _inventory: InventoryScreen = null


func before_each() -> void:
	for node: Node in [_modal, _inventory, _state, _translator]:
		if node != null:
			node.free()
	KeyBindings.ensure()
	_translator = TranslatorService.new()
	_translator.load_translations()
	_translator.set_locale("ko")
	_state = GameStateStore.new()
	_dispatcher = Dispatcher.new()
	_dispatcher.state = _state
	_modal = MODAL_SCENE.instantiate()
	_notify_ready(_modal)
	_modal.bind(_state, _translator, null)
	_inventory = INVENTORY_SCENE.instantiate()
	_notify_ready(_inventory)
	_inventory.bind(_state, _translator)


func _notify_ready(node: Node) -> void:
	for child: Node in node.get_children():
		_notify_ready(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)


func _receive(payload: Dictionary) -> void:
	_dispatcher.handle_frame(JSON.stringify(payload))


func _talk() -> void:
	_state.apply_dialogue({
		"dialogue_id": "9c4e1a55-0000-4000-8000-000000000201",
		"speaker": {"id": "3914fbe8-0000-4000-8000-000000000201", "name": {"en": "Nell", "ko": "넬"}},
		"lines": [{"en": "Hello.", "ko": "어서 오세요."}],
		"choices": [], "is_active": true, "input": null,
	})


func _shown(root: Control = _modal) -> String:
	return (root.get_node("%SilverLabel") as Label).text


func test_대화_머리에_인벤토리와_같은_은화가_보인다() -> void:
	_receive({"type": "player_state", "player": {"hp": 15, "max_hp": 15, "silver": 7}})
	_receive({"type": "inventory", "items": [], "equipped": {}, "silver": 30})
	_talk()
	assert_eq(_shown(), "은화 30")
	assert_eq(_shown(), _shown(_inventory), "두 창이 같은 글")
	assert_true((_modal.get_node("%SilverLabel") as Label).visible)
	_translator.set_locale("en")
	assert_eq(_shown(), "Silver 30")
	assert_eq(_shown(), _shown(_inventory))


func test_거래_뒤_소지품이_오면_창을_닫지_않아도_바뀐다() -> void:
	_receive({"type": "inventory", "items": [], "equipped": {}, "silver": 30})
	_talk()
	_receive({"type": "inventory", "items": [], "equipped": {}, "silver": 18})
	assert_true(_modal.is_open())
	assert_eq(_shown(), "은화 18")
	_receive({"type": "inventory", "items": [], "equipped": {}, "silver": 0})
	assert_eq(_shown(), "은화 0")
	assert_eq(_shown(_inventory), "은화 0")


func test_소지품을_받기_전에는_플레이어_상태의_은화다() -> void:
	_receive({"type": "player_state", "player": {"silver": 12}})
	_talk()
	assert_eq(_shown(), "은화 12")
	_receive({"type": "player_state", "player": {"silver": 9}})
	assert_eq(_shown(), "은화 9")


func test_은화가_없는_옛_서버_응답도_받는다() -> void:
	_receive({"type": "player_state", "player": {"hp": 15, "max_hp": 15}})
	_receive({"type": "inventory", "items": [], "equipped": {}})
	_talk()
	assert_eq(_shown(), "은화 0")
	assert_eq(_shown(_inventory), "은화 0")
	# 소지품에만 은화가 없으면 플레이어 상태의 값을 본다
	_receive({"type": "player_state", "player": {"silver": 5}})
	assert_eq(_shown(), "은화 5")
	assert_eq(_state.silver(), 5)


func test_여섯_자리_은화와_끝내기_확인에도_화자_자리가_남는다() -> void:
	_receive({"type": "player_state", "player": {"hp": 100, "max_hp": 100, "stamina": 10, "max_stamina": 10}})
	_receive({"type": "inventory", "items": [], "equipped": {}, "silver": 999999})
	_talk()
	_modal.handle_escape()
	var header := _modal.get_node("%SilverLabel").get_parent() as Control
	for locale: String in ["en", "ko"]:
		_translator.set_locale(locale)
		assert_true(_shown().ends_with("999999"))
		var width := HudWidth._width(header)
		assert_true(width + SPEAKER_WIDTH <= HEADER_WIDTH, "%s 머리줄 %.0f" % [locale, width])


func test_이름을_묻는_입력칸은_규칙을_적는다() -> void:
	# 규칙은 서버의 표시 이름 검사(4~12자, 한글·영문·숫자)와 같다
	var asked := {
		"dialogue_id": "9c4e1a55-0000-4000-8000-000000000201",
		"speaker": {"id": "3914fbe8-0000-4000-8000-000000000201", "name": {"en": "Marcus", "ko": "마르쿠스"}},
		"lines": [{"en": "Your name?", "ko": "이름이 무엇입니까?"}],
		"choices": [], "is_active": true, "input": {"kind": "display_name", "max_length": 12},
	}
	_state.apply_dialogue(asked)
	var edit := _modal.get_node("%DialogueInput") as LineEdit
	assert_eq(edit.placeholder_text, "이름 (4~12자, 한글·영문·숫자)")
	assert_eq(edit.max_length, 12)
	_translator.set_locale("en")
	_state.apply_dialogue(asked)
	assert_contains(edit.placeholder_text, "4–12")
