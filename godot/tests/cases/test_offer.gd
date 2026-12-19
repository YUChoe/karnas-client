extends TestCase

## 재물 바치기 화면(item 173 C2, instance-dungeon R9.2·R9.3, design 10장).
##
## 규칙(`OfferRules`): 제단 판정, `offerable` 만 종류(템플릿)별로 묶기, 보유·99 상한, 12종 상한,
## `offer` params. 모달: 제단 동사 → 열기, 빈 안내, 수량·종류 상한, 확인 단계("돌아오지 않는다"),
## 전송, 거절 안내(로그 대신 모달), 입장(방 바뀜·`dungeon.entered`)에 닫기, 다른 모달과 겹치지 않기.
## 옛 서버(필드 없음)에서는 바치기 동사가 없다.

const MAIN_SCENE := preload("res://scenes/main/main.tscn")
const ExploreCase := preload("res://tests/cases/test_explore_layout.gd")

var _state: GameStateStore = null
var _translator: TranslatorService = null
var _sender: ActionSender = null
var _connection: ExploreCase.FakeConnection = null
var _dispatcher: Dispatcher = null
var _main: MainScreen = null
var _modal: OfferScreen = null
var _inventory: InventoryScreen = null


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
	_translator.set_locale("ko")
	_connection = ExploreCase.FakeConnection.new()
	_sender = ActionSender.new()
	_sender.connection = _connection
	_sender.set_dispatcher(_dispatcher)
	_main = MAIN_SCENE.instantiate()
	_notify_ready(_main)
	_main.bind(_state, _translator, _sender)
	_inventory = InventoryEntry.create(_main)
	_notify_ready(_inventory)
	InventoryEntry.wire(_inventory, _main, _state, _translator,
		func(_v: String, _t: String, _p: Dictionary) -> void: pass,
		func(_k: String, _p: Dictionary) -> void: pass)
	_modal = OfferEntry.create(_main)
	_notify_ready(_modal)
	var others: Array[Control] = [_inventory]
	OfferEntry.wire(_modal, _main, _state, _translator, _sender, others)


func _notify_ready(node: Node) -> void:
	for child: Node in node.get_children():
		_notify_ready(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)


func _receive(payload: Dictionary) -> void:
	_dispatcher.handle_frame(JSON.stringify(payload))


static func _altar() -> Dictionary:
	return {"id": "altar-1", "kind": "object", "name": {"en": "Stone Table", "ko": "돌상"},
		"is_fixed": true, "altar": {"dungeon_id": "kobold_den"}}


static func _item(id: String, template: String, offerable: bool, extra: Dictionary = {}) -> Dictionary:
	var item := {"id": id, "kind": "object", "template_id": template, "offerable": offerable,
		"name": {"en": template.capitalize(), "ko": template}, "stack_count": 1}
	item.merge(extra, true)
	return item


func _room(entities: Array, room_id: String = "r-altar") -> void:
	_receive({"type": "room_info", "room": {"id": room_id, "x": -12, "y": 2, "exits": []},
		"entities": entities})


func _carry(items: Array) -> void:
	_receive({"type": "inventory", "items": items, "equipped": {}})


func _actions() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for sent: Dictionary in _connection.sent:
		if Protocol.as_string(sent.get("type")) == "action":
			out.append(sent)
	return out


func _last_action() -> Dictionary:
	var actions := _actions()
	return {} if actions.is_empty() else actions[actions.size() - 1]


func _open() -> void:
	_room([_altar()])
	_main.offer_requested.emit("altar-1")


func _label(name: String) -> Label:
	return _modal.find_child(name, true, false) as Label


func _button(name: String) -> Button:
	return _modal.find_child(name, true, false) as Button


# 규칙

func test_altar_가_있는_오브젝트만_제단이다() -> void:
	assert_true(OfferRules.is_altar(_altar()))
	assert_eq(OfferRules.altar_of(_altar()), {"dungeon_id": "kobold_den"})
	var plain := _altar()
	plain.erase("altar")
	assert_false(OfferRules.is_altar(plain), "옛 서버")
	plain["altar"] = null
	assert_false(OfferRules.is_altar(plain))


func test_제단의_첫_동사는_재물_바치기이고_옛_서버는_없다() -> void:
	var verbs := ActionRules.for_room_entity(_altar())
	assert_eq(verbs, ["offer", "examine"] as Array[String])
	assert_eq(ActionRules.default_verb(verbs), "offer")
	var plain := _altar()
	plain.erase("altar")
	assert_false(ActionRules.for_room_entity(plain).has("offer"))


func test_offerable_참인_것만_종류별로_묶는다() -> void:
	var items := [
		_item("a1", "smooth_stone", true, {"stack_count": 3}),
		_item("b1", "club", true, {"quality": 4, "group_key": "g1"}),
		_item("s1", "silver_coin", false, {"stack_count": 40}),
		_item("a2", "smooth_stone", true, {"stack_count": 2}),
		_item("b2", "club", true, {"group_key": "g2"}),
		{"id": "old", "kind": "object", "name": {"en": "Smooth Stone"}},
	]
	var kinds := OfferRules.kinds(items)
	assert_eq(kinds.size(), 2, "화폐·필드 없는 옛 항목은 빠진다")
	assert_eq(kinds[0]["key"], "smooth_stone")
	assert_eq(kinds[0]["id"], "a1", "대표는 처음 나온 행")
	assert_eq(kinds[0]["count"], 5)
	assert_eq(kinds[1]["key"], "club", "강화·등급이 달라도 같은 템플릿은 한 줄")
	assert_eq(kinds[1]["count"], 2)


func test_수량_상한은_보유와_99_가운데_작은_값이다() -> void:
	var kinds := OfferRules.kinds([_item("h", "horseshoe", true, {"stack_count": 150})])
	assert_eq(kinds[0]["max"], 99)
	assert_eq(OfferRules.clamp_chosen({"horseshoe": 120}, kinds), {"horseshoe": 99})


func test_템플릿이_없으면_영어_이름으로_묶는다() -> void:
	assert_eq(OfferRules.kind_key({"name": {"en": "Old Boot", "ko": "낡은 장화"}}), "name:old boot")


func test_12종을_넘게_고를_수_없다() -> void:
	var items: Array = []
	for i: int in range(14):
		items.append(_item("i%d" % i, "t%02d" % i, true))
	var kinds := OfferRules.kinds(items)
	var chosen: Dictionary = {}
	for i: int in range(12):
		chosen["t%02d" % i] = 1
	assert_false(OfferRules.can_choose(chosen, "t12"))
	assert_true(OfferRules.can_choose(chosen, "t03"), "이미 고른 종류는 고칠 수 있다")
	chosen["t12"] = 1
	chosen["t13"] = 1
	assert_eq(OfferRules.clamp_chosen(chosen, kinds).size(), 12)
	assert_eq(Protocol.as_array(OfferRules.params_for(chosen, kinds).get("items")).size(), 12)


func test_params_는_대표_id_와_수량이다() -> void:
	var kinds := OfferRules.kinds([_item("a1", "smooth_stone", true, {"stack_count": 3}),
		_item("h1", "horseshoe", true)])
	assert_eq(OfferRules.params_for({}, kinds), {})
	assert_eq(OfferRules.params_for({"smooth_stone": 2, "horseshoe": 1, "gone": 4}, kinds),
		{"items": [{"id": "a1", "quantity": 2}, {"id": "h1", "quantity": 1}]})


func test_거절은_모달이_열려_있을_때만_모달이_안내한다() -> void:
	assert_true(RejectionPolicy.handled_by_offer("offer", true))
	assert_false(RejectionPolicy.handled_by_offer("offer", false))
	assert_false(RejectionPolicy.handled_by_offer("get", true))


# 모달

func test_팝오버의_재물_바치기가_모달을_열고_소지품을_요청한다() -> void:
	_room([_altar()])
	var popover := _main.get_node("%ActionPopover") as ActionPopover
	popover.show_target(_altar(), ActionRules.for_room_entity(_altar()))
	popover.activate()
	assert_true(_modal.visible)
	assert_eq(_modal.altar_id(), "altar-1")
	assert_eq(_last_action().get("verb"), "request_inventory")
	assert_contains(_label("OfferTitle").text, "코볼드 굴")


func test_제단이_아니면_열지_않는다() -> void:
	var plain := _altar()
	plain.erase("altar")
	_room([plain])
	_main.offer_requested.emit("altar-1")
	assert_false(_modal.visible)


func test_바칠_것이_없으면_안내를_보인다() -> void:
	_carry([_item("s1", "silver_coin", false, {"stack_count": 9})])
	_open()
	assert_true(_label("OfferEmpty").visible)
	assert_contains(_label("OfferEmpty").text, "장착을 풀거나")
	assert_true(_button("OfferButton").disabled)


func test_안내는_무작위만_말하고_수치를_보이지_않는다() -> void:
	_open()
	var intro := _label("OfferIntro").text
	assert_contains(intro, "무작위")
	assert_false(intro.contains("%"))
	for locale: String in ["en", "ko"]:
		_translator.set_locale(locale)
		for key: String in ["ui.offer.intro", "ui.offer.warning", "ui.offer.confirm_lead"]:
			var text := _translator.t(key)
			assert_false(text.contains("%") or text.contains("{"), "%s %s" % [locale, key])


func test_고르고_확인하고_보낸다() -> void:
	_carry([_item("a1", "smooth_stone", true, {"stack_count": 3}), _item("h1", "horseshoe", true)])
	_open()
	assert_eq(_modal.find_child("KindList", true, false).get_child_count(), 2)
	assert_true(_button("OfferButton").disabled)
	_modal.set_quantity("smooth_stone", 2)
	_modal.set_quantity("horseshoe", 1)
	assert_false(_button("OfferButton").disabled)
	assert_eq(_label("KindCount").text, "고른 종류 2/12")

	_button("OfferButton").pressed.emit()
	assert_true(_modal.is_confirming())
	assert_contains(_label("ConfirmWarning").text, "돌아오지 않습니다")
	assert_eq(_last_action().get("verb"), "request_inventory", "확인 전에는 보내지 않는다")

	_button("ConfirmOffer").pressed.emit()
	var sent := _last_action()
	assert_eq(sent.get("verb"), "offer")
	assert_eq(sent.get("target"), "altar-1")
	assert_eq(sent.get("params"), {"items": [{"id": "a1", "quantity": 2}, {"id": "h1", "quantity": 1}]})
	assert_true(_button("ConfirmOffer").disabled, "답을 기다리는 동안 다시 보내지 않는다")


func test_확인에서_Esc_는_고르기로_돌아가고_다시_Esc_는_닫는다() -> void:
	_carry([_item("h1", "horseshoe", true)])
	_open()
	_modal.set_quantity("horseshoe", 1)
	_button("OfferButton").pressed.emit()
	assert_true(_modal.handle_escape())
	assert_false(_modal.is_confirming())
	assert_true(_modal.visible)
	assert_eq(_modal.chosen(), {"horseshoe": 1}, "고른 것은 남는다")
	assert_true(_modal.handle_escape())
	assert_false(_modal.visible)


func test_입장하면_닫는다() -> void:
	_carry([_item("h1", "horseshoe", true)])
	_open()
	_modal.set_quantity("horseshoe", 1)
	_button("OfferButton").pressed.emit()
	_button("ConfirmOffer").pressed.emit()
	# 성공 응답 없이 입구 방 room_info 가 먼저 온다
	_room([], "r-inst")
	assert_false(_modal.visible)


func test_dungeon_entered_도_닫는다() -> void:
	_open()
	_receive({"type": "event", "category": "system", "message": {"key": "dungeon.entered",
		"params": {"dungeon_id": "kobold_den", "dungeon": {"en": "Kobold Den", "ko": "코볼드 굴"},
		"instance_id": "i1", "tier": 1, "total": 5}}})
	assert_false(_modal.visible)


func test_거절은_모달_안내_줄에_남기고_고르기로_돌아간다() -> void:
	_carry([_item("h1", "horseshoe", true)])
	_open()
	_modal.set_quantity("horseshoe", 1)
	_button("OfferButton").pressed.emit()
	_button("ConfirmOffer").pressed.emit()
	var seq := Protocol.as_int(_last_action().get("seq"))
	_receive({"type": "action_rejected", "seq": seq, "verb": "offer", "target": "altar-1",
		"reason_code": "NOT_APPLICABLE", "message": {"key": "dungeon.unavailable", "params": {}}})
	assert_true(_modal.visible)
	assert_false(_modal.is_confirming())
	assert_true(_label("OfferNotice").visible)
	assert_eq(_label("OfferNotice").text, "지금은 돌상에 무엇을 올려도 빛이 응답하지 않습니다.")
	assert_eq(_last_action().get("verb"), "request_inventory", "소지품을 다시 받는다")


func test_문장_없는_거절은_일반_안내다() -> void:
	_carry([_item("h1", "horseshoe", true)])
	_open()
	_modal.set_quantity("horseshoe", 1)
	_button("OfferButton").pressed.emit()
	_button("ConfirmOffer").pressed.emit()
	var seq := Protocol.as_int(_last_action().get("seq"))
	_receive({"type": "action_rejected", "seq": seq, "verb": "offer", "reason_code": "INVALID_PARAMS"})
	assert_eq(_label("OfferNotice").text, "돌상이 재물을 받지 않았습니다.")


func test_소지품이_바뀌면_고른_수량을_맞춘다() -> void:
	_carry([_item("a1", "smooth_stone", true, {"stack_count": 3}), _item("h1", "horseshoe", true)])
	_open()
	_modal.set_quantity("smooth_stone", 3)
	_modal.set_quantity("horseshoe", 1)
	_carry([_item("a1", "smooth_stone", true, {"stack_count": 2})])
	assert_eq(_modal.chosen(), {"smooth_stone": 2})


func test_소지품_모달과_겹쳐_열지_않는다() -> void:
	_open()
	_inventory.open()
	assert_false(_modal.visible)
	_main.offer_requested.emit("altar-1")
	assert_true(_modal.visible)
	assert_false(_inventory.visible)


func test_전투가_시작되면_닫는다() -> void:
	_open()
	_receive({"type": "combat_state", "combat_id": "c1", "is_over": false})
	assert_false(_modal.visible)
