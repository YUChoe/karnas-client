extends TestCase

## 소지품·상자 창의 패드 조작(게임패드 3단계): 칸에서 A 는 고르고 버리기가 아닌 첫 동작으로, X 장착·벗기,
## Y 모두 꺼내기·닫기, B 는 동작에서 칸으로, 패드 전용 칸.

const MAIN_SCENE := preload("res://scenes/main/main.tscn")
const CLUB_ID := "2be3c315-0000-0000-0000-0000000000c1"
const SWORD_ID := "2be3c315-0000-0000-0000-0000000000c3"
const POTION_ID := "2be3c315-0000-0000-0000-0000000000b1"
const BOX_ID := "b0b0b0b0-0000-0000-0000-000000000001"

var _state: GameStateStore = null
var _translator: TranslatorService = null
var _main: MainScreen = null
var _sender: ActionSender = null
var _modal: InventoryScreen = null
var _pad: InventoryPad = null
var _actions: Array = []
var _now := 1000


func before_each() -> void:
	for node: Node in [_main, _sender, _state, _translator]:
		if node != null:
			node.free()
	KeyBindings.ensure()
	PadInput.using_pad = true
	_now = 1000
	_state = GameStateStore.new()
	_translator = TranslatorService.new()
	_translator.load_translations()
	_translator.set_locale("ko")
	_actions = []
	_main = MAIN_SCENE.instantiate()
	_notify_ready(_main)
	_sender = ActionSender.new()
	_main.bind(_state, _translator, _sender)
	_modal = InventoryEntry.create(_main)
	_notify_ready(_modal)
	InventoryEntry.wire(_modal, _main, _state, _translator,
		func(verb: String, target: String, params: Dictionary) -> void: _actions.append([verb, target, params]),
		func(_key: String, _params: Dictionary) -> void: pass)
	_pad = _modal.get_node("InventoryPad") as InventoryPad
	_pad.keeper.now_ms = func() -> int: return _now
	_state.apply_inventory({"total_weight": 3.0, "max_weight": 20.0, "silver": 0, "items": [
		_item(CLUB_ID, "club", "곤봉", "right_hand", true, {}),
		_item(SWORD_ID, "short_sword", "짧은 검", "right_hand", false, {}),
		_item(POTION_ID, "health_potion", "체력 물약", null, false, {"is_usable": true}),
	], "equipped": {"right_hand": CLUB_ID}})
	_modal.open()
	_actions.clear()


func _notify_ready(node: Node) -> void:
	for child: Node in node.get_children():
		_notify_ready(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)


func _item(id: String, template: String, name: String, slot: Variant, equipped: bool, extra: Dictionary) -> Dictionary:
	var item := {"id": id, "template_id": template, "sprite": "object/" + template,
		"name": {"en": name, "ko": name}, "weight": 1.0, "category": "weapon",
		"equipment_slot": slot, "is_equipped": equipped}
	item.merge(extra)
	return item


func _button(index: JoyButton) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = index
	event.pressed = true
	return event


func _focus_key() -> String:
	var focus := _pad.keeper.current_focus()
	return "" if focus == null else str(focus.get_meta("pad_key", ""))


## 칸에서 A: 버튼이 눌린 것처럼 고르고 다음 프레임에 동작 버튼으로 옮긴다.
func _press_cell(item_id: String) -> void:
	_pad.keeper.focus_to(_pad.keeper.find_key(InventoryPad.ITEM + item_id))
	_now += FocusKeeper.GUARD_MS
	assert_false(_pad.handle(_button(JOY_BUTTON_A)), "칸의 A 는 버튼이 받는다")
	(_pad.keeper.find_key(InventoryPad.ITEM + item_id) as Button).pressed.emit()
	_pad._process(0.0)


func test_패드를_쓸_때만_아이템_칸이_포커스를_받는다() -> void:
	_pad.keeper.tick()
	assert_eq(_pad.keeper.find_key(InventoryPad.ITEM + SWORD_ID).focus_mode, Control.FOCUS_ALL)
	PadInput.using_pad = false
	_pad.keeper.tick()
	assert_eq(_pad.keeper.nearest(InventoryPad.ITEM, Vector2.ZERO), null, "마우스·키보드는 칸에 포커스가 없다")


func test_처음_포커스는_장착한_무기다() -> void:
	_pad.keeper.tick()
	assert_eq(_pad.first_control(), _pad.keeper.find_key(InventoryPad.ITEM + CLUB_ID))
	PadInput.using_pad = false


func test_칸에서_A_는_고르고_버리기가_아닌_첫_동작으로_간다() -> void:
	_pad.keeper.tick()
	_press_cell(POTION_ID)
	assert_eq(_modal.selected_id(), POTION_ID)
	assert_eq(_focus_key(), InventoryPad.VERB + ActionRules.USE, "버리기가 첫 동작이어도 쓰기로")
	assert_true(_pad.keeper.guarded(), "옮긴 직후 연달아 누른 A 는 받지 않는다")
	assert_eq(_actions, [], "고르기만 했다")
	PadInput.using_pad = false


func test_X_는_장착과_벗기다() -> void:
	_pad.keeper.tick()
	_pad.keeper.focus_to(_pad.keeper.find_key(InventoryPad.ITEM + SWORD_ID))
	assert_true(_pad.handle(_button(JOY_BUTTON_X)))
	assert_eq(_actions[0][0], ActionRules.EQUIP)
	assert_eq(_actions[0][1], SWORD_ID)
	_pad.keeper.focus_to(_pad.keeper.find_key(InventoryPad.ITEM + CLUB_ID))
	_pad.handle(_button(JOY_BUTTON_X))
	assert_eq(_actions[1][0], ActionRules.UNEQUIP)
	PadInput.using_pad = false


func test_동작에서_B_는_그_칸으로_돌아간다() -> void:
	_pad.keeper.tick()
	_press_cell(SWORD_ID)
	assert_eq(_focus_key(), InventoryPad.VERB + ActionRules.EQUIP)
	assert_true(_pad.handle(_button(JOY_BUTTON_B)))
	assert_eq(_focus_key(), InventoryPad.ITEM + SWORD_ID)
	assert_false(_pad.handle(_button(JOY_BUTTON_B)), "칸에서는 라우터가 창을 닫는다")
	PadInput.using_pad = false


func test_상자가_열려_있으면_Y_는_모두_꺼내기다() -> void:
	_state.entities[BOX_ID] = {"id": BOX_ID, "kind": "object", "name": {"ko": "상자", "en": "Chest"}}
	_state.container_contents_received.emit(BOX_ID, [
		{"id": "i1", "name": {"ko": "뼈", "en": "Bone"}}, {"id": "i2", "name": {"ko": "돌", "en": "Stone"}}])
	_pad.keeper.tick()
	assert_true(_pad.handle(_button(JOY_BUTTON_Y)))
	assert_eq(_actions, [["take_from", "i1", {"container": BOX_ID}], ["take_from", "i2", {"container": BOX_ID}]])
	assert_true(_modal.visible, "닫지 않는다")
	PadInput.using_pad = false


func test_상자가_없으면_Y_는_닫기다() -> void:
	_pad.handle(_button(JOY_BUTTON_Y))
	assert_false(_modal.visible)
	PadInput.using_pad = false


func test_LB_RB_는_분류를_넘긴다() -> void:
	_pad.handle(_button(JOY_BUTTON_RIGHT_SHOULDER))
	assert_eq(_modal._filter, Items.CATEGORIES[0])
	_pad.handle(_button(JOY_BUTTON_LEFT_SHOULDER))
	assert_eq(_modal._filter, InventoryScreen.FILTER_ALL)
	PadInput.using_pad = false


func test_창을_연_직후_A_는_칸_동작으로_이어지지_않는다() -> void:
	_pad.keeper.tick()
	_pad.keeper.focus_to(_pad.keeper.find_key(InventoryPad.ITEM + POTION_ID))
	assert_true(_pad.keeper.guarded(), "창을 연 A 는 FocusKeeper 가 먹는다")
	_pad.handle(_button(JOY_BUTTON_A))
	_pad._process(0.0)
	assert_eq(_pad._pending, "", "고르기로 이어지지 않는다")
	assert_eq(_actions, [])
	PadInput.using_pad = false


func test_버리기는_옮겨_가서_누를_때만_된다() -> void:
	_pad.keeper.tick()
	_press_cell(SWORD_ID)
	var drop := _pad.keeper.find_key(InventoryPad.VERB + ActionRules.DROP)
	assert_true(drop != null and bool(drop.get_meta("pad_no_auto")), "버리기 칸은 저절로 잡지 않는다")
	assert_ne(_focus_key(), InventoryPad.VERB + ActionRules.DROP)
	assert_eq(_actions, [], "칸의 A 로는 버리지 않는다")
	_pad.keeper.focus_to(drop)
	_now += FocusKeeper.GUARD_MS
	assert_false(_pad.handle(_button(JOY_BUTTON_A)), "동작의 A 는 버튼이 받는다")
	(drop as Button).pressed.emit()
	assert_eq(_actions[0][0], ActionRules.DROP)
	assert_eq(_actions[0][1], SWORD_ID)
	PadInput.using_pad = false


func test_칸이_사라지면_이웃_칸으로_가고_A_를_잠시_막는다() -> void:
	_pad.keeper.tick()
	_pad.keeper.focus_to(_pad.keeper.find_key(InventoryPad.ITEM + POTION_ID))
	_now += FocusKeeper.GUARD_MS
	_state.apply_inventory({"total_weight": 2.0, "max_weight": 20.0, "silver": 0, "items": [
		_item(CLUB_ID, "club", "곤봉", "right_hand", true, {}),
		_item(SWORD_ID, "short_sword", "짧은 검", "right_hand", false, {}),
	], "equipped": {"right_hand": CLUB_ID}})
	_pad.keeper.tick()
	assert_true(_focus_key().begins_with(InventoryPad.ITEM), "이웃 아이템 칸")
	assert_ne(_focus_key(), InventoryPad.ITEM + POTION_ID)
	assert_true(_pad.keeper.guarded(), "응답을 기다리며 연달아 누른 A 가 이웃 물건에 닿지 않는다")
	PadInput.using_pad = false

func test_두_칸_창에서_LB_RB_는_쪽을_바꾼다() -> void:
	_state.entities[BOX_ID] = {"id": BOX_ID, "kind": "object", "name": {"ko": "상자", "en": "Chest"}}
	_state.container_contents_received.emit(BOX_ID, [{"id": "i1", "name": {"ko": "뼈", "en": "Bone"}}])
	_pad.keeper.tick()
	assert_true(_pad.handle(_button(JOY_BUTTON_RIGHT_SHOULDER)))
	assert_true(_focus_key().begins_with(InventoryPad.ITEM), "RB 는 내 소지품 쪽")
	assert_true(_pad.handle(_button(JOY_BUTTON_LEFT_SHOULDER)))
	assert_eq(_focus_key(), InventoryPad.TAKE + "i1", "LB 는 상자 쪽")
	assert_eq(_modal._filter, InventoryScreen.FILTER_ALL, "분류는 넘기지 않는다")
	PadInput.using_pad = false