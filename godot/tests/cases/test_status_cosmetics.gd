extends TestCase

## 상태 창의 치장 자리(`StatusCosmetics`): 입기, 바꾸기, 벗기, 유료 교체 확인, 비용이 바뀐 거절,
## 빈 자리, 경매에 올린 치장, 기능이 꺼진 서버, 다른 플레이어 치장 숨기기.

const WalletCase := preload("res://tests/cases/test_wallet.gd")
const MAIN_SCENE := preload("res://scenes/main/main.tscn")

var _state: GameStateStore = null
var _translator: TranslatorService = null
var _sender: ActionSender = null
var _root: Node = null
var _modal: StatusScreen = null
var _cosmetics: StatusCosmetics = null
## [verb, params]
var _actions: Array = []


func before_each() -> void:
	for node: Node in [_root, _sender, _state, _translator]:
		if node != null:
			node.free()
	KeyBindings.ensure()
	_state = GameStateStore.new()
	_translator = TranslatorService.new()
	_translator.load_translations()
	_translator.set_locale("ko")
	_actions = []
	_root = Node.new()
	var main: MainScreen = MAIN_SCENE.instantiate()
	_root.add_child(main)
	_notify_ready(main)
	_sender = ActionSender.new()
	main.bind(_state, _translator, _sender)
	var inventory := InventoryEntry.create(main)
	_notify_ready(inventory)
	var journal := JournalEntry.create(main)
	_notify_ready(journal)
	_modal = StatusEntry.create(_root)
	_notify_ready(_modal)
	StatusEntry.wire(_modal, main, _state, _translator, _record, inventory, journal)
	_modal.set_gate(true)
	_modal.open()
	_actions = []
	_cosmetics = _modal.get_node("%Cosmetics")
	_state.apply_player_state({"player": {"id": "me", "display_name": "Ann", "username": "ann"}})


func _notify_ready(node: Node) -> void:
	for child: Node in node.get_children():
		_notify_ready(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)


func _record(verb: String, _target: String, params: Dictionary) -> void:
	_actions.append([verb, params])


func _copy(id: String, slot: String, before: bool = false, status: String = "active") -> Dictionary:
	return {"id": id, "slot": slot, "status": status, "equipped_before": before}


func _wear(owned: Array, equipped: Dictionary) -> void:
	_state.wallet.apply_catalog(WalletCase.CATALOG)
	var slots := {"name_color": null, "title": null, "arrive": null, "tint": null}
	slots.merge(equipped, true)
	_state.wallet.apply_skin_state({"owned": owned, "equipped": slots})


func _choice(key: String) -> Button:
	for node: Node in _cosmetics.find_children("*", "Button", true, false):
		if node.get_meta("pad_key", "") == "skin:" + key:
			return node as Button
	return null


func _texts() -> String:
	var out: Array[String] = []
	for node: Node in _cosmetics.find_children("*", "Label", true, false):
		out.append((node as Label).text)
	return "\n".join(out)


func _identity() -> Label:
	return _modal.get_node("%IdentityLabel") as Label


func test_서버가_치장_상태를_보내지_않으면_보이지_않는다() -> void:
	assert_false(_cosmetics.visible)
	_wear([], {})
	assert_true(_cosmetics.visible)
	_state.wallet.reset()
	assert_false(_cosmetics.visible, "기능이 꺼진 서버로 다시 접속")


func test_가진_치장만_단추로_서고_지금_것이_눌려_있다() -> void:
	_wear([_copy("ember_name", "name_color", true)], {"name_color": "ember_name"})
	assert_true(_choice("name_color:ember_name").button_pressed)
	assert_false(_choice("name_color:").button_pressed)
	assert_eq(_choice("name_color:tide_name"), null, "가지지 않은 것은 없다")
	assert_eq(_choice("title:"), null, "가진 것이 없는 자리에는 단추가 없다")
	assert_contains(_texts(), _translator.t("ui.cosmetics.empty"))
	assert_false(_texts().contains("€"), "값을 보이지 않는다")


func test_입으면_창의_이름과_칭호가_바로_바뀐다() -> void:
	var owned := [_copy("ember_name", "name_color"), _copy("gilded_title", "title")]
	_wear(owned, {})
	assert_eq(_identity().text, "Ann (ann)")
	_choice("title:gilded_title").pressed.emit()
	assert_eq(_actions, [["skin_equip", {"slot": "title", "id": "gilded_title", "expected_cost": 0}]])
	assert_false(_choice("title:gilded_title").button_pressed, "서버가 받아들이기 전에는 그대로")
	_wear(owned, {"title": "gilded_title", "name_color": "ember_name"})
	assert_eq(_identity().text, "Ann, 금빛 (ann)")
	assert_eq(_identity().get_theme_color("font_color"), Color.html("#f2a56b"))
	_wear(owned, {})
	assert_eq(_identity().text, "Ann (ann)")
	assert_false(_identity().has_theme_color_override("font_color"))


func test_없음을_누르면_벗고_지금_것을_누르면_보내지_않는다() -> void:
	_wear([_copy("ember_name", "name_color", true)], {"name_color": "ember_name"})
	_choice("name_color:ember_name").pressed.emit()
	assert_eq(_actions, [])
	_choice("name_color:").pressed.emit()
	assert_eq(_actions, [["skin_equip", {"slot": "name_color", "id": null}]])


func test_유료_교체는_확인받은_뒤_보낸다() -> void:
	_wear([_copy("ember_name", "name_color", true), _copy("tide_name", "name_color", true)],
		{"name_color": "ember_name"})
	_choice("name_color:tide_name").pressed.emit()
	assert_eq(_actions, [], "확인 전에는 보내지 않는다")
	var confirm: ConfirmationDialog = _cosmetics.find_children("*", "ConfirmationDialog", true, false)[0]
	assert_contains(confirm.dialog_text, "20")
	assert_contains(confirm.dialog_text, "€0.20")
	assert_eq(confirm.cancel_button_text, "취소")
	confirm.confirmed.emit()
	assert_eq(_actions, [["skin_equip", {"slot": "name_color", "id": "tide_name", "expected_cost": 20}]])


func test_비용이_바뀌어_거절되면_새_비용으로_다시_확인받는다() -> void:
	_wear([_copy("ember_name", "name_color", true), _copy("tide_name", "name_color")],
		{"name_color": "ember_name"})
	_choice("name_color:tide_name").pressed.emit()
	assert_eq(_actions.size(), 1, "처음 입는 것은 무료라 바로 보낸다")
	_modal.show_rejection({"verb": "skin_equip", "reason_code": "COST_CHANGED",
		"message": {"key": "wallet.reject.cost_changed", "params": {"cost": 35}}})
	assert_contains((_modal.get_node("%StatusNotice") as Label).text, "35")
	assert_eq(_actions.size(), 1, "다시 확인받기 전에는 보내지 않는다")
	var confirm: ConfirmationDialog = _cosmetics.find_children("*", "ConfirmationDialog", true, false)[0]
	confirm.confirmed.emit()
	assert_eq(_actions[1], ["skin_equip", {"slot": "name_color", "id": "tide_name", "expected_cost": 35}])


func test_유료_교체_뒤_5분은_묻지_않고_바꾼다() -> void:
	var owned := [_copy("ember_name", "name_color", true), _copy("tide_name", "name_color", true)]
	_wear(owned, {"name_color": "tide_name"})
	_state.event_received.emit({"message": {"key": "wallet.skin_equipped",
		"params": {"slot": "name_color", "id": "tide_name", "cost": 20}}})
	assert_contains((_modal.get_node("%StatusNotice") as Label).text, "20")
	_choice("name_color:ember_name").pressed.emit()
	assert_eq(_actions, [["skin_equip", {"slot": "name_color", "id": "ember_name", "expected_cost": 0}]])


func test_경매에_올린_치장은_입을_수_없다() -> void:
	_wear([_copy("gilded_title", "title", false, "listed")], {})
	assert_true(_choice("title:gilded_title").disabled)
	assert_contains(_choice("title:gilded_title").text, "경매 등록 중")
	_wear([_copy("gilded_title", "title", false, "listed"), _copy("gilded_title", "title")], {})
	assert_false(_choice("title:gilded_title").disabled, "다른 사본이 있으면 입는다")


func test_입장_문구는_내_이름을_붙여_보인다() -> void:
	_wear([_copy("mist_arrive", "arrive")], {"arrive": "mist_arrive"})
	assert_contains(_texts(), "Ann 안개 속에서 나타난다.")
	assert_contains(_texts(), "Ann 안개 속으로 사라진다.")


func test_다른_플레이어_치장을_숨겨도_내_것은_보인다() -> void:
	_wear([_copy("gilded_title", "title")], {"title": "gilded_title"})
	Appearance.hidden = true
	_state.player_changed.emit()
	assert_eq(_identity().text, "Ann, 금빛 (ann)")
	Appearance.hidden = false
