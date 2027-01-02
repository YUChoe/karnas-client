extends TestCase

## 횃불 켜기·끄기 단추, 남은 시간, 알림 글, 어두운 곳의 밝기 설정.

const MAIN_SCENE := preload("res://scenes/main/main.tscn")
const SETTINGS_SCENE := preload("res://scenes/settings/settings.tscn")
const RoomCase := preload("res://tests/cases/test_room_view.gd")
const ExploreCase := preload("res://tests/cases/test_explore_layout.gd")
const ME := RoomCase.ME
const CONFIG := "user://test_torch.cfg"

var _state: GameStateStore = null
var _translator: TranslatorService = null
var _sender: ActionSender = null
var _connection: ExploreCase.FakeConnection = null
var _dispatcher: Dispatcher = null
var _main: MainScreen = null
var _room := RoomCase.new()


func _free_all() -> void:
	for node: Node in [_main, _sender, _connection, _state, _translator]:
		if node != null:
			node.free()


func before_each() -> void:
	_free_all()
	KeyBindings.ensure()
	_state = GameStateStore.new()
	_dispatcher = Dispatcher.new()
	_dispatcher.state = _state
	_translator = TranslatorService.new()
	_translator.load_translations()
	_translator.set_locale("ko")
	_connection = ExploreCase.FakeConnection.new()
	_sender = ActionSender.new()
	_sender.connection = _connection
	_sender.set_dispatcher(_dispatcher)
	_main = MAIN_SCENE.instantiate()
	ExploreCase.new()._notify_ready(_main)
	_main.bind(_state, _translator, _sender)


func after_all() -> void:
	_free_all()
	RoomDark.brightness = 0
	if FileAccess.file_exists(CONFIG):
		DirAccess.remove_absolute(CONFIG)


func _send(payload: Dictionary) -> void:
	_dispatcher.handle_frame(JSON.stringify(payload))


func _enter(light: String, night: bool = false, features: Array = ["room_cells", "light"]) -> void:
	_send(_room._welcome(features))
	_me(null)
	var info := _room._room_info()
	info["room"]["light"] = light
	info["time_of_day"] = "night" if night else "day"
	_send(info)


func _me(left: Variant) -> void:
	var mine := _room._player_state([4, 1])
	mine["player"]["light"] = null if left == null else {"kind": "torch", "radius": 2, "left": left, "total": 3600}
	_send(mine)


func _torch(id: String, left: int, equipped: bool = false, slot: Variant = "left_hand") -> Dictionary:
	return {"id": id, "template_id": "torch", "name": {"en": "Torch", "ko": "횃불"}, "weight": 0.5, "category": "misc",
		"equipment_slot": slot, "is_equipped": equipped, "light": {"radius": 2, "left": left, "total": 3600}}


func _carry(items: Array) -> void:
	_state.apply_inventory({"total_weight": 1.0, "max_weight": 20.0, "silver": 0, "items": items, "equipped": {}})


func _button() -> TorchButton:
	return _main.get_node("%TorchButton") as TorchButton


func _last_action() -> Array:
	var frame := Protocol.as_dict(_connection.sent.back() if not _connection.sent.is_empty() else {})
	return [frame.get("verb"), frame.get("target")]


func test_횃불이_있고_어두운_방일_때만_단추가_나온다() -> void:
	_enter("dark")
	assert_false(_button().visible, "횃불이 없다")
	_carry([_torch("t1", 3600)])
	assert_true(_button().visible)
	assert_eq(_button().text, "횃불 켜기")
	_enter("lit", true)
	assert_false(_button().visible, "밝은 방")
	_enter("sky")
	assert_false(_button().visible, "낮의 바깥")
	_send({"type": "event", "category": "system", "message": {"key": "time.dusk"}})
	assert_true(_button().visible, "해가 졌다")
	_enter("dark", false, ["room_cells"])
	assert_false(_button().visible, "기능이 없는 서버")


func test_켤_수_없는_횃불이면_단추가_없다() -> void:
	_enter("dark")
	_carry([_torch("t1", 3600, false, null)])
	assert_false(_button().visible)


func test_단추는_타다_남은_것을_켜고_켠_것을_끈다() -> void:
	_enter("dark")
	_carry([_torch("new", 3600), _torch("used", 900)])
	_button().pressed.emit()
	assert_eq(_last_action(), ["equip", "used"])
	_carry([_torch("new", 3600), _torch("used", 900, true)])
	_me(900)
	assert_eq(_button().text, "횃불 끄기")
	_button().pressed.emit()
	assert_eq(_last_action(), ["unequip", "used"])


func test_키는_다른_단축키와_겹치지_않고_패드_바퀴에도_있다() -> void:
	var mine := InputMap.action_get_events(KeyBindings.TOGGLE_TORCH)[0]
	for action: StringName in InputMap.get_actions():
		if str(action).begins_with("karnas_") and action != KeyBindings.TOGGLE_TORCH:
			assert_false(InputMap.action_has_event(action, mine), str(action))
	assert_eq(RoomWalker.step_for(mine), Vector2i.ZERO, "걷기 키가 아니다")
	var wheel := PadWheel.attach(_main, _state, _translator)
	_enter("dark")
	wheel.open(PadWheel.ACTION, "")
	assert_eq(wheel.items().size(), 7, "횃불이 없으면 바퀴가 그대로다")
	_carry([_torch("t1", 3600)])
	wheel.open(PadWheel.ACTION, "")
	var last: Dictionary = wheel.items().back()
	assert_eq(last.get("text"), "횃불 켜기")
	var call: Callable = last.get("call")
	call.call()
	assert_eq(_last_action(), ["equip", "t1"])


func test_켠_것의_남은_시간은_받은_뒤_지난_만큼_준다() -> void:
	_enter("dark")
	var lit := _torch("t1", 3000, true)
	_carry([lit, _torch("t2", 3600)])
	_me(600)
	var at := _state.player_received_ms
	assert_eq(TorchRules.seconds_left(lit, _state, at), 600, "소지품에 적힌 값이 아니라 지금 상태를 쓴다")
	assert_eq(TorchRules.seconds_left(lit, _state, at + 90000), 510)
	assert_eq(TorchRules.seconds_left(lit, _state, at + 9000000), 0)
	assert_eq(TorchRules.seconds_left(_torch("t2", 3600), _state, at + 90000), 3600, "켜지 않은 것은 줄지 않는다")


func test_남은_시간_글() -> void:
	assert_eq(TorchRules.left_text(3600, _translator), "남은 시간 60분")
	assert_eq(TorchRules.left_text(61, _translator), "남은 시간 2분")
	assert_eq(TorchRules.left_text(60, _translator), "남은 시간 1분")
	assert_eq(TorchRules.left_text(59, _translator), "남은 시간 1분 미만")
	_translator.set_locale("en")
	assert_eq(TorchRules.left_text(3000, _translator), "50 min left")
	assert_eq(TorchRules.left_text(0, _translator), "Less than a minute left")


func test_소지품_창은_켜기와_끄기와_남은_시간을_보인다() -> void:
	_enter("lit")
	var modal := InventoryEntry.create(_main)
	ExploreCase.new()._notify_ready(modal)
	var none := func(_a: Variant = null, _b: Variant = null, _c: Variant = null) -> void: pass
	InventoryEntry.wire(modal, _main, _state, _translator, none, none)
	_carry([_torch("t1", 1500), {"id": "club", "name": {"ko": "곤봉"}, "equipment_slot": "right_hand"}])
	modal._select_item("t1")
	assert_eq(_verbs(modal), ["버리기", "켜기"] as Array[String])
	assert_true(_card_texts(modal).has("남은 시간 25분"))
	_carry([_torch("t1", 1500, true)])
	_me(30)
	modal._select_item("t1")
	assert_true(_verbs(modal).has("끄기"))
	assert_true(_card_texts(modal).has("남은 시간 1분 미만"))
	_carry([{"id": "club", "name": {"ko": "곤봉"}, "equipment_slot": "right_hand"}])
	modal._select_item("club")
	assert_true(_verbs(modal).has("장착"), "광원이 아니면 그대로다")
	assert_eq(_card_texts(modal), ["가방", "곤봉", "기타 · 오른손"] as Array[String], "보내지 않은 값은 줄이 없다")


func _card_texts(modal: InventoryScreen) -> Array[String]:
	var out: Array[String] = []
	for label: Label in modal.get_node("%DetailCards").find_children("*", "Label", true, false):
		if not label.get_parent() is PanelContainer:
			out.append(label.text)
	return out


func _verbs(modal: InventoryScreen) -> Array[String]:
	var out: Array[String] = []
	for button: Button in modal.verb_buttons():
		out.append(button.text)
	return out


func test_알림은_owner_가_고른_글이다() -> void:
	var name := {"ko": "횃불", "en": "Torch"}
	for row: Array in [
		["light.on", {}, "횃불을 켰습니다.", "You light the torch."],
		["light.off", {}, "횃불을 껐습니다.", "You put out the torch."],
		["light.low", {"minutes": 5}, "횃불이 5분쯤 더 탑니다.", "Your torch has about five minutes left."],
		["light.low", {"minutes": 1}, "횃불이 곧 꺼집니다. 1분쯤 남았습니다.", "Your torch is about to go out. About a minute left."],
		["light.out", {"count": 0}, "횃불이 다 타서 꺼졌습니다.", "Your torch has burnt out."],
		["light.out", {"count": 2}, "횃불이 다 타서 꺼졌습니다. 가방에 2개가 남아 있습니다.",
			"Your torch has burnt out. You have 2 left in your bag."],
	]:
		var params: Dictionary = row[1]
		_send({"type": "event", "category": "item", "message": {"key": row[0], "params": params.merged({"name": name})}})
		var entry: Dictionary = _state.event_log.back()
		_translator.set_locale("ko")
		assert_eq(_translator.render(entry.get("message")), row[2])
		_translator.set_locale("en")
		assert_eq(_translator.render(entry.get("message")), row[3])


func test_경매장_거절_글() -> void:
	var message := MarketRules.reject_message({"reason_code": "NOT_TRADABLE",
		"message": {"key": "market.reject.light_used", "params": {"reason": "light_used"}}}, _translator)
	assert_eq(_translator.render(message), "타다 남은 것은 경매에 올릴 수 없습니다.")


func test_밝기_설정은_기능이_있을_때만_나오고_저장된다() -> void:
	var config := ClientConfig.load_or_create(CONFIG)
	var settings: SettingsScreen = SETTINGS_SCENE.instantiate()
	ExploreCase.new()._notify_ready(settings)
	settings.bind(_translator, config)
	var box := DarkSettings.attach(settings, _translator, config, _state)
	assert_false(box.visible)
	_send(_room._welcome(["room_cells", "light"]))
	box.refresh()
	assert_true(box.visible)
	box._levels.item_selected.emit(2)
	assert_eq(RoomDark.brightness, 2)
	assert_eq(ClientConfig.load_or_create(CONFIG).dark_brightness, 2)
	settings.free()


func test_밝기_설정은_화면만_바꾸고_보이는_것은_그대로다() -> void:
	assert_true(RoomLight.ambient(1.0, 2).get_luminance() > RoomLight.ambient(1.0, 1).get_luminance())
	assert_true(RoomLight.ambient(1.0, 1).get_luminance() > RoomLight.ambient(1.0).get_luminance())
	assert_eq(RoomLight.ambient(0.0, 2), Color.WHITE, "밝은 방은 그대로다")
	RoomDark.brightness = 2
	_enter("dark")
	assert_true((_main.get_node("%RoomView") as RoomView).sight.is_unseen(RoomCase.RAIDER))
	RoomDark.brightness = 0
