extends TestCase

## 외형 만들기·바꾸기 화면의 흐름(spec.client.char-appearance requirements C1·C2).
## 서버 PR #117 본문의 메시지 예시를 쓴다.

const MAIN_SCENE := preload("res://scenes/main/main.tscn")
const STATUS_SCENE := preload("res://scenes/status/status.tscn")
const ExploreCase := preload("res://tests/cases/test_explore_layout.gd")
const LooksCase := preload("res://tests/cases/test_looks.gd")

var _state: GameStateStore = null
var _translator: TranslatorService = null
var _sender: ActionSender = null
var _connection: ExploreCase.FakeConnection = null
var _dispatcher: Dispatcher = null
var _main: MainScreen = null
var _status: StatusScreen = null
var _root: Node = null
var _modal: LookModal = null


func before_each() -> void:
	for node: Node in [_root, _main, _status, _sender, _connection, _state, _translator]:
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
	_status = STATUS_SCENE.instantiate()
	_notify_ready(_status)
	_status.bind(_state, _translator)
	_root = Node.new()
	_modal = LookEntry.build(_root, _main, _status, _state, _translator, _sender, func() -> void: pass)
	_modal.notification(Node.NOTIFICATION_READY)
	_modal.set_gate(true)


func _notify_ready(node: Node) -> void:
	for child: Node in node.get_children():
		_notify_ready(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)


func _receive(payload: Dictionary) -> void:
	_dispatcher.handle_frame(JSON.stringify(payload))


func _player(confirmed: bool, free: bool, seq: int = 0) -> void:
	var message := {"type": "player_state", "player": {"id": "me", "display_name": "Rowan", "look": LooksCase.LOOK,
		"look_confirmed": confirmed, "look_free": free}}
	if seq > 0:
		message["seq"] = seq
	_receive(message)


func _last_action() -> Dictionary:
	for i: int in range(_connection.sent.size() - 1, -1, -1):
		if Protocol.as_string(_connection.sent[i].get("type")) == "action":
			return _connection.sent[i]
	return {}


func _tailor(input: Variant) -> void:
	_receive({"type": "dialogue", "dialogue_id": "d1", "speaker": {"name": {"en": "Britta", "ko": "브리타"}},
		"lines": [{"key": "npc.tailor_britta.look.text.1", "params": {}}],
		"choices": [{"index": 8, "text": {"key": "npc.shop.choice.back", "params": {}}},
			{"index": 9, "text": {"key": "npc.dialogue.farewell", "params": {}}}],
		"is_active": true, "input": input})


func test_정하지_않았으면_만들기를_열고_정하면_닫는다() -> void:
	_player(true, true)
	assert_false(_modal.visible, "정한 캐릭터는 열지 않는다")
	_player(false, true)
	assert_true(_modal.visible)
	assert_eq(_modal.mode(), LookEdit.Mode.CREATE)
	assert_true(_modal.handle_escape(), "Esc 는 삼킨다")
	assert_true(_modal.visible, "만들기는 Esc 로 닫히지 않는다")
	_modal.edit().set_value("hair", "hair_bun")
	_modal.submit(false)
	var action := _last_action()
	assert_eq(action.get("verb"), "look_set")
	assert_eq(action["params"]["look"]["hair"], "hair_bun")
	assert_eq(action["params"]["expected_cost"], 0)
	_player(true, true, Protocol.as_int(action.get("seq")))
	assert_false(_modal.visible)
	assert_false(_modal.is_active())


func test_그대로는_상태를_다시_받아_닫는다() -> void:
	_player(false, true)
	_modal.submit(true)
	var verbs: Array[String] = []
	for sent: Dictionary in _connection.sent:
		verbs.append(Protocol.as_string(sent.get("verb")))
	assert_eq(verbs, ["look_set", "request_state"] as Array[String])
	assert_true(_modal.visible, "응답 전에는 남는다")
	_player(true, true, Protocol.as_int(_last_action().get("seq")))
	assert_false(_modal.visible)


func test_재단사_비용과_다시_확인() -> void:
	_player(true, false)
	_receive({"type": "inventory", "items": [], "equipped": {}, "silver": 112})
	_tailor({"kind": "look", "max_length": 0, "cost_per_item": {"silver": 15}})
	assert_true(_modal.visible)
	assert_eq(_modal.mode(), LookEdit.Mode.NPC)
	_modal.edit().set_value("hair", "hair_bun")
	_modal.edit().set_value("beard", "beard_full")
	_modal.refresh()
	_modal.submit(false)
	var action := _last_action()
	assert_eq(action["params"]["expected_cost"], 30)
	_receive({"type": "action_rejected", "seq": action.get("seq"), "verb": "look_set", "reason_code": "COST_CHANGED",
		"message": {"key": "look.reject.cost_changed", "params": {"cost": 45}}})
	assert_eq(_modal.edit().cost(), 45)
	_modal.submit(false)
	assert_eq(_last_action()["params"]["expected_cost"], 45)
	# 저장 뒤 재단사의 다음 대사(입력 없음)가 오면 닫는다
	_tailor(null)
	assert_false(_modal.visible)


func test_화면은_신체_키만_보인다() -> void:
	_player(false, true)
	assert_true(_modal.find_child("LookNext_hair", true, false) != null)
	assert_true(_modal.find_child("LookSwatch_hc_copper", true, false) != null)
	for name: String in ["LookNext_torso", "LookNext_legs", "LookSwatch_cl_rust", "LookSwatch_fc_tan"]:
		assert_true(_modal.find_child(name, true, false) == null, "만들기에 옷 줄이 없다: " + name)
	_player(true, true)
	var button: Button = _status.get_node("%LookButton")
	button.pressed.emit()
	assert_true(_modal.find_child("LookTab_clothes", true, false) == null, "옷 탭이 없다")
	assert_true(_modal.find_child("LookToggle_gear", true, false) == null, "입은 장비 겹쳐 보기가 없다")
	assert_true(_modal.find_child("LookToggle_skin", true, false) != null)


func test_미리보기는_입은_옷과_gear_look_이다() -> void:
	_receive({"type": "player_state", "player": {"id": "me", "display_name": "Rowan", "look": LooksCase.LOOK,
		"gear_look": {"head": "metal"}, "look_confirmed": false, "look_free": true}})
	_modal.randomize_look()
	assert_eq(_modal.edit().draft["torso"], LooksCase.LOOK["torso"], "무작위도 입은 옷 그대로")
	_modal.submit(false)
	var look: Dictionary = _last_action()["params"]["look"]
	assert_eq(look.keys(), Looks.CHOICE_KEYS)


func test_취소는_돌아가기_선택지를_보낸다() -> void:
	_player(true, false)
	_tailor({"kind": "look", "max_length": 0, "cost_per_item": {"silver": 15}})
	assert_true(_modal.handle_escape())
	assert_false(_modal.visible)
	var action := _last_action()
	assert_eq(action.get("verb"), "dialogue_choice")
	assert_eq(action["params"]["choice"], 8)


func test_튜토리얼_전에는_상태_화면_단추로_무료로_바꾼다() -> void:
	_player(true, true)
	var button: Button = _status.get_node("%LookButton")
	assert_true(button.visible)
	button.pressed.emit()
	assert_eq(_modal.mode(), LookEdit.Mode.FREE)
	_modal.edit().set_value("skin", "skin_2")
	assert_eq(_modal.edit().cost(), 0)
	_modal.submit(false)
	assert_eq(_last_action()["params"]["expected_cost"], 0)
	_player(true, false)
	assert_false(button.visible, "튜토리얼 뒤에는 숨는다")


func _traits(confirmed: bool, free: bool, fixed: String) -> void:
	_receive({"type": "player_state", "player": {"id": "me", "display_name": "Rowan", "look": LooksCase.LOOK,
		"look_confirmed": confirmed, "look_free": free, "trait_body": null if fixed.is_empty() else fixed,
		"trait_pending": fixed.is_empty(), "trait_bonuses": {}}})


func _label_text(name: String) -> String:
	var node := _modal.find_child(name, true, false) as Label
	return node.text if node != null else ""


func test_만들기_화면의_체형_안내() -> void:
	_traits(false, true, "")
	assert_eq(_label_text("LookBodyCaption_body_1"), "성벽 — 지구력 · 힘 +1")
	assert_eq(_label_text("LookBodyCaption_body_2"), "등불 — 대화 · 직감")
	var button := _modal.find_child("LookBody_body_2", true, false) as Button
	assert_eq(button.text, "등불")
	assert_eq(button.tooltip_text, "사람의 마음과 말 너머를 읽는다. 대화에서 [대화]·[직감] 선택지가 열린다.")
	assert_true(_modal.find_children("*", "Label", true, false).any(func(node: Node) -> bool:
		return (node as Label).text == _translator.t("ui.look.trait.pending")), "화면 아래 확정 전 안내")


func test_옛_서버는_체형_안내가_없다() -> void:
	_player(false, true)
	assert_true(_modal.find_child("LookBodyCaption_body_1", true, false) == null)
	assert_eq((_modal.find_child("LookBody_body_1", true, false) as Button).tooltip_text, "")
	assert_true(_modal.find_children("*", "Label", true, false).any(func(node: Node) -> bool:
		return (node as Label).text == _translator.t("ui.look.footnote")), "예전 각주 그대로")


func test_재단사_화면은_타고난_몸() -> void:
	_traits(true, false, "body_2")
	_tailor({"kind": "look", "max_length": 0, "cost_per_item": {"silver": 15}})
	_modal.show_tab("body")
	assert_eq(_label_text("LookBodyCaption_body_1"), "성벽 — 지구력 · 힘 +1")
	assert_true(_modal.find_children("*", "Label", true, false).any(func(node: Node) -> bool:
		return (node as Label).text == "타고난 몸: 등불(대화 · 직감). 체형을 바꿔도 바뀌지 않습니다."))


## 창이 `area` 로 적은 자리에 서는가. 러너는 화면 트리에 붙지 않아 사각형을 1280x720 에서 엔진 식으로 계산한다
## (비율 × 화면 + 여백, 최소 크기보다 작으면 늘어난다)
func _assert_frame(area: Rect2) -> void:
	var panel: Control = _modal.find_children("*", "StonePanel", true, false)[0]
	var begin := Vector2(panel.anchor_left, panel.anchor_top)
	var end := Vector2(panel.anchor_right, panel.anchor_bottom)
	assert_true(begin.is_equal_approx(area.position), "왼쪽 위 비율 %s" % begin)
	assert_true(end.is_equal_approx(area.end), "오른쪽 아래 비율 %s" % end)
	var screen := Vector2(1280, 720)
	var from := begin * screen + Vector2(panel.offset_left, panel.offset_top)
	var to := end * screen + Vector2(panel.offset_right, panel.offset_bottom)
	var rect := Rect2(from, (to - from).max(panel.get_combined_minimum_size()))
	var expected := Rect2(area.position * screen, area.size * screen)
	assert_true(rect.is_equal_approx(expected), "사각형 %s, 적은 자리 %s" % [rect, expected])


func test_만들기_창은_적은_자리에_선다() -> void:
	_player(false, true)
	_assert_frame(Rect2(0.02, 0.02, 0.96, 0.96))


func test_바꾸기_창은_적은_자리에_선다() -> void:
	_player(true, false)
	_tailor({"kind": "look", "max_length": 0, "cost_per_item": {"silver": 15}})
	_assert_frame(Rect2(0.12, 0.05, 0.76, 0.9))


const TINT_CATALOG := {"type": "store_catalog", "skins": [{"id": "ember_tint", "slot": "tint", "value": "#e07a4a"}]}


func _wear(tint: Variant) -> void:
	_receive({"type": "skin_state", "owned": [], "equipped": {"name_color": null, "title": null, "arrive": null, "tint": tint}})


## 겹쳐 보기 스위치를 그 값으로 두었을 때 바꾸기 화면이 그릴 "바꾼 뒤" 모습
func _shown(overlay: bool) -> Dictionary:
	var toggle: CheckButton = _modal._refs.get("skin")
	toggle.button_pressed = overlay
	_modal.refresh()
	var preview: LookPreview = _modal._refs.get("preview")
	return preview.after


## 서버는 내 스킨을 `skin_state` 로만 보낸다(`player_state` 에는 없다)
func test_장착한_색조를_겹쳐_보고_벗으면_같다() -> void:
	_player(true, true)
	_receive(TINT_CATALOG)
	_wear("ember_tint")
	_modal.open_change(_state.player.get("look"), LookEdit.Mode.FREE)
	assert_ne(_shown(true), _shown(false), "켜면 색조가 보인다")
	_wear(null)
	assert_eq(_shown(true), _shown(false), "벗으면 켜도 같다")


func test_내_색조는_초상_방_전투에서도_보인다() -> void:
	_player(true, true)
	_receive(TINT_CATALOG)
	var plain := LookLayers.self_figure(_state.player)
	var seen: Array[int] = [0]
	_state.player_changed.connect(func() -> void: seen[0] += 1)
	_wear("ember_tint")
	assert_eq(seen[0], 1, "장착하면 화면이 다시 그린다")
	var tinted := LookLayers.self_figure(_state.player)
	assert_ne(tinted, plain)
	assert_eq(LookLayers.of_entity(EntityGroups.self_entity(_state.player)), tinted, "방과 전투의 내 엔티티")
	_player(true, true)
	assert_eq(LookLayers.self_figure(_state.player), tinted, "상태를 다시 받아도 남는다")
	Appearance.hidden = true
	assert_eq(LookLayers.self_figure(_state.player), tinted, "다른 플레이어 치장 숨기기는 내 것을 가리지 않는다")
	Appearance.hidden = false
	_wear(null)
	assert_eq(LookLayers.self_figure(_state.player), plain, "벗으면 처음과 같다")
