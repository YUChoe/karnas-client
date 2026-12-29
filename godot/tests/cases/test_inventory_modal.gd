extends TestCase

## 소지품 모달과 장착 판(item 114).
##
## 모달이 탐험 화면 가운데 영역 위에 뜨고 로그는 그대로 보이는지, 여닫기(머리줄 버튼·
## Esc·닫기·대화·전투), 슬롯 → 판 칸 대응, 빈 칸, 장착 칸의 아이콘·툴팁·벗기를 고정한다.

const MAIN_SCENE := preload("res://scenes/main/main.tscn")
const TranscriptCase := preload("res://tests/cases/test_dialogue_transcript.gd")
const CLUB_ID := "2be3c315-0000-0000-0000-0000000000c1"
const SHIRT_ID := "2be3c315-0000-0000-0000-0000000000c2"
const TORCH_ID := "2be3c315-0000-0000-0000-0000000000a1"
const SADDLE_ID := "2be3c315-0000-0000-0000-0000000000a2"

var _state: GameStateStore = null
var _translator: TranslatorService = null
var _main: MainScreen = null
var _sender: ActionSender = null
var _modal: InventoryScreen = null
## [verb, target, params]
var _actions: Array = []


func before_each() -> void:
	for node: Node in [_main, _sender, _state, _translator]:
		if node != null:
			node.free()
	KeyBindings.ensure()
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
	InventoryEntry.wire(_modal, _main, _state, _translator, _record,
		func(_key: String, _params: Dictionary) -> void: pass)
	_state.apply_inventory({
		"total_weight": 3.5, "max_weight": 20.0, "silver": 0,
		"items": [
			_item(CLUB_ID, "tutorial_club", "훈련용 곤봉", "right_hand", true, {"dice": "1d4"}),
			_item(SHIRT_ID, "tutorial_linen_shirt", "리넨 셔츠", "chest", true, {"defense": 1}),
			_item(TORCH_ID, "torch", "횃불", null, false, {}),
		],
		"equipped": {"right_hand": CLUB_ID, "chest": SHIRT_ID},
	})


## 러너는 루트가 트리에 들어가기 전에 돈다. 엔진처럼 자식부터 READY 를 보낸다
func _notify_ready(node: Node) -> void:
	for child: Node in node.get_children():
		_notify_ready(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)


func _record(verb: String, target: String, params: Dictionary) -> void:
	_actions.append([verb, target, params])


func _item(id: String, template: String, name: String, slot: Variant, equipped: bool,
		extra: Dictionary) -> Dictionary:
	var item := {"id": id, "template_id": template, "sprite": "object/" + template,
		"name": {"en": name, "ko": name}, "weight": 1.0, "category": "armor",
		"equipment_slot": slot, "is_equipped": equipped}
	item.merge(extra)
	return item


func _equipment() -> EquipmentPanel:
	return _modal.get_node("%EquipmentPanel") as EquipmentPanel


func _live(root: Node) -> Array[Button]:
	var buttons: Array[Button] = []
	for node: Node in root.get_children():
		if node is Button and not node.is_queued_for_deletion():
			buttons.append(node as Button)
	return buttons


# 판 규칙

func test_몸_부위_슬롯은_모두_판_안의_칸이고_겹치지_않는다() -> void:
	var board := Rect2(Vector2.ZERO, Paperdoll.BOARD)
	for slot: String in Items.SLOTS:
		assert_true(Paperdoll.has_cell(slot), "칸 없음: %s" % slot)
		assert_true(board.encloses(Paperdoll.cell_of(slot)), "판 밖: %s" % slot)
		for other: String in Items.SLOTS:
			if other != slot:
				assert_false(Paperdoll.cell_of(slot).intersects(Paperdoll.cell_of(other)),
					"%s 와 %s 가 겹친다" % [slot, other])


## 빈 칸에 적는 부위 이름은 두 언어 모두 낱말 가운데에서 꺾이지 않는다(영어 Shoulders)
func test_부위_이름의_낱말은_칸_폭_안이다() -> void:
	for locale: String in ["en", "ko"]:
		_translator.set_locale(locale)
		for slot: String in Items.SLOTS:
			var label := ItemCell.caption(_translator.t("ui.slot.%s" % slot))
			# 글자는 칸 안쪽 여백만큼 들어가 있다
			var room := Paperdoll.cell_of(slot).size.x - label.offset_left + label.offset_right
			label.autowrap_mode = TextServer.AUTOWRAP_OFF
			label.clip_text = false
			for word: String in label.text.split(" "):
				label.text = word
				var width := label.get_combined_minimum_size().x
				assert_true(width <= room, "%s %s %.0f > %.0f" % [locale, slot, width, room])
			label.free()


func test_무기와_몸통은_반지보다_크다() -> void:
	var ring := Paperdoll.cell_of("ring").get_area()
	for slot: String in ["right_hand", "left_hand", "chest"]:
		assert_true(Paperdoll.cell_of(slot).get_area() > ring * 4, slot)
	assert_true(Paperdoll.cell_of("right_hand").position.x < Paperdoll.cell_of("chest").position.x,
		"오른손은 화면 왼쪽")
	assert_true(Paperdoll.cell_of("head").end.y <= Paperdoll.cell_of("chest").position.y, "머리는 몸통 위")


func test_목걸이는_머리_오른쪽_반지_둘은_허리띠_양옆_등은_발_맞은편() -> void:
	var head := Paperdoll.cell_of("head")
	var neck := Paperdoll.cell_of("neck")
	assert_true(neck.position.x >= head.end.x and neck.position.y < head.end.y, "목걸이는 머리 오른쪽")
	var waist := Paperdoll.cell_of("waist")
	var ring := Paperdoll.cell_of("ring")
	var ring2 := Paperdoll.cell_of("ring2")
	assert_true(ring.end.x <= waist.position.x and ring2.position.x >= waist.end.x, "반지는 허리띠 양옆")
	assert_eq(ring.position.y, waist.position.y)
	assert_eq(ring2.size, ring.size)
	var back := Paperdoll.cell_of("back")
	var feet := Paperdoll.cell_of("feet")
	assert_eq(back.position.y, feet.position.y, "등은 발과 같은 줄")
	assert_true(back.end.x <= Paperdoll.cell_of("legs").position.x, "등은 화면 왼쪽")


func test_반지_두_개와_목걸이를_각자_칸에_그린다() -> void:
	var ring_a := "2be3c315-0000-0000-0000-0000000000b1"
	var ring_b := "2be3c315-0000-0000-0000-0000000000b2"
	var amulet := "2be3c315-0000-0000-0000-0000000000b3"
	_state.apply_inventory({
		"total_weight": 0.2, "max_weight": 20.0, "silver": 0,
		"items": [
			_item(ring_a, "", "구리 반지", "ring", true, {}),
			_item(ring_b, "", "은 반지", "ring2", true, {}),
			_item(amulet, "", "뼈 목걸이", "neck", true, {}),
		],
		"equipped": {"ring": ring_a, "ring2": ring_b, "neck": amulet},
	})
	assert_contains(_equipment().cell("ring").tooltip_text, "구리 반지")
	assert_contains(_equipment().cell("ring2").tooltip_text, "은 반지")
	assert_contains(_equipment().cell("neck").tooltip_text, "목걸이")
	assert_contains(_equipment().cell("neck").tooltip_text, "뼈 목걸이")
	assert_eq(_equipment().cell("ring2").position, Paperdoll.cell_of("ring2").position)
	assert_eq((_equipment().cell("back").get_child(0) as Label).text, "등")
	assert_eq(Paperdoll.extras({"ring": ring_a, "ring2": ring_b, "neck": amulet}), [] as Array[String])

	_equipment().cell("ring2").pressed.emit()
	var unequip: Button = null
	for button: Button in _live(_modal.get_node("%DetailVerbs")):
		if button.text == _translator.t("ui.verb.unequip"):
			unequip = button
	assert_true(unequip != null, "벗기 버튼 없음")
	if unequip == null:
		return
	unequip.pressed.emit()
	assert_eq(_actions.back(), ["unequip", ring_b, {}])


func test_판에_없는_레거시_슬롯만_아래_줄로_간다() -> void:
	var extras := Paperdoll.extras({"right_hand": CLUB_ID, "accessory": SADDLE_ID, "RING": "", "weapon": TORCH_ID})
	assert_eq(extras, ["accessory", "weapon"] as Array[String])


# 장착 판

func test_장착한_슬롯은_아이콘과_툴팁이_있고_빈_슬롯은_부위_이름이다() -> void:
	var club := _equipment().cell("right_hand")
	assert_true(club != null, "오른손 칸 없음")
	assert_eq(club.position, Paperdoll.cell_of("right_hand").position)
	var icon := club.get_child(0) as TextureRect
	assert_true(icon != null and icon.texture != null, "아이콘 없음")
	assert_eq(icon.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST)
	assert_true(icon.custom_minimum_size.x > float(IconSheet.CELL), "칸에 맞게 키우지 않음")
	assert_contains(club.tooltip_text, "오른손")
	assert_contains(club.tooltip_text, "훈련용 곤봉")
	assert_contains(club.tooltip_text, "1d4")

	var head := _equipment().cell("head")
	assert_eq((head.get_child(0) as Label).text, "머리")
	assert_false(head.toggle_mode, "빈 칸은 고를 것이 없다")


func test_장착_칸을_누르면_벗기가_뜨고_uuid_로_보낸다() -> void:
	_equipment().cell("right_hand").pressed.emit()
	assert_true(_equipment().cell("right_hand").button_pressed, "고른 칸 표시")
	var unequip: Button = null
	for button: Button in _live(_modal.get_node("%DetailVerbs")):
		if button.text == _translator.t("ui.verb.unequip"):
			unequip = button
	assert_true(unequip != null, "벗기 버튼 없음")
	if unequip == null:
		return
	unequip.pressed.emit()
	assert_eq(_actions.back(), ["unequip", CLUB_ID, {}])


func test_레거시_슬롯_장착은_판_아래_줄에_보인다() -> void:
	_state.apply_inventory({"items": [_item(SADDLE_ID, "saddle", "안장", "accessory", true, {})],
		"equipped": {"accessory": SADDLE_ID}})
	var extras := _equipment().get_node("%EquipmentExtras") as Control
	assert_true(extras.visible)
	assert_eq(_live(extras).size(), 1)
	assert_eq(_live(extras)[0].tooltip_text.get_slice("
", 0), "accessory", "번역 없는 슬롯은 원래 이름")


# 소지품 격자

func test_격자에는_장착하지_않은_것만_칸으로_선다() -> void:
	var cells := _live(_modal.get_node("%ItemGrid"))
	assert_eq(cells.size(), 1)
	assert_true(cells[0].tooltip_text.begins_with("횃불"))
	assert_eq(cells[0].custom_minimum_size, Vector2(InventoryScreen.GRID_EDGE, InventoryScreen.GRID_EDGE))
	assert_contains((_modal.get_node("%WeightLabel") as Label).text, "3.5")


# 여닫기

func test_머리줄_버튼으로_열고_다시_누르면_닫는다() -> void:
	var area := _main.get_node("%MainArea") as MainArea
	assert_eq(_modal.get_parent(), area, "가운데 영역 위 모달이 아니다")
	assert_eq(_modal.get_index(), area.get_child_count() - 1, "대화 모달보다 아래에 있다")
	assert_false(_modal.visible)
	_main.inventory_requested.emit()
	assert_true(_modal.visible)
	assert_eq(_actions.back(), ["request_inventory", "", {}], "열 때 최신 소지품을 요청한다")
	assert_true((_main.get_node("%EventLog") as Control).visible, "로그는 그대로 보인다")
	assert_false((_main.get_node("%RoomView") as RoomView).keys_enabled, "뒤 화면 키를 막는다")
	_main.inventory_requested.emit()
	assert_false(_modal.visible)
	assert_true((_main.get_node("%RoomView") as RoomView).keys_enabled, "닫으면 푼다")


func test_Esc_와_닫기_버튼으로_닫는다() -> void:
	_modal.open()
	assert_true(_modal.handle_escape())
	assert_false(_modal.visible)
	assert_false(_modal.handle_escape(), "닫혀 있으면 Esc 를 넘긴다")
	_modal.open()
	(_modal.get_node("%InventoryClose") as Button).pressed.emit()
	assert_false(_modal.visible)


func test_대화가_오거나_전투가_시작되면_닫는다() -> void:
	_modal.open()
	var payload := TranscriptCase.dialogue("9c4e1a55-0000-0000-0000-000000000007", "Psst.")
	_state.apply_dialogue(payload)
	assert_false(_modal.visible, "대화")
	_modal.open()
	_state.combat = {"combat_id": "c1", "is_over": false}
	_state.combat_changed.emit()
	assert_false(_modal.visible, "전투")


func test_I_키가_등록되어_있다() -> void:
	assert_true(InputMap.has_action(KeyBindings.TOGGLE_INVENTORY))
	var event := InputEventKey.new()
	event.physical_keycode = KEY_I
	event.pressed = true
	assert_true(event.is_action_pressed(KeyBindings.TOGGLE_INVENTORY))
