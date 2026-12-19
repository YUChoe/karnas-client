extends TestCase

## 던전 표시줄·나가기(item 173 C3, instance-dungeon R9.4, design 6.1·10장)와 서버 S4 계약
## (`run_loot`, `corpse_owner_id`, `obj.run_loot`·`corpse.not_yours`).
##
## 표시줄: 던전 인스턴스 방에서만 HUD 가운데에 이름·방 순서·남은 시간·나가기, 미니맵 숨김.
## 나가기: 대상 없이 보내고 `dungeon.leave_confirm` 거절이면 확인 창 → `confirm: true`.
## 옛 서버(필드 없음)에서는 표시줄·나가기 동사가 생기지 않는다.

const MAIN_SCENE := preload("res://scenes/main/main.tscn")
const ExploreCase := preload("res://tests/cases/test_explore_layout.gd")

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
	_translator.set_locale("ko")
	_connection = ExploreCase.FakeConnection.new()
	_sender = ActionSender.new()
	_sender.connection = _connection
	_sender.set_dispatcher(_dispatcher)
	_main = MAIN_SCENE.instantiate()
	_notify_ready(_main)
	_main.bind(_state, _translator, _sender)
	_bar = DungeonBar.attach(_main, _state, _translator, _sender)


func _notify_ready(node: Node) -> void:
	for child: Node in node.get_children():
		_notify_ready(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)


func _receive(payload: Dictionary) -> void:
	_dispatcher.handle_frame(JSON.stringify(payload))


static func _instance(index: int = 2, expires_in: int = 2710, instance_id: String = "i1") -> Dictionary:
	return {"dungeon_id": "kobold_den", "name": {"en": "Kobold Den", "ko": "코볼드 굴"},
		"instance_id": instance_id, "index": index, "total": 5, "state": "active", "local": [1, 1],
		"expires_in": expires_in}


func _dungeon_room(entities: Array = [], index: int = 2, expires_in: int = 2710) -> void:
	_receive({"type": "room_info", "room": {"id": "r-inst-%d" % index, "x": -12, "y": 2,
		"exits": ["north"], "instance": _instance(index, expires_in)},
		"entities": entities, "nearby_rooms": [], "nearby_radius": null})


func _world_room() -> void:
	_receive({"type": "room_info", "room": {"id": "r-altar", "x": -12, "y": 2, "exits": []},
		"entities": []})


static func _shaft() -> Dictionary:
	return {"id": "shaft-1", "kind": "object", "name": {"en": "Shaft of Dawn Light", "ko": "새벽빛 기둥"},
		"is_fixed": true, "dungeon_leave": true}


static func _corpse(owner: String) -> Dictionary:
	var corpse := {"id": "corpse-1", "kind": "object", "sprite": ActionRules.CORPSE_SPRITE,
		"is_fixed": true, "is_container": true}
	if not owner.is_empty():
		corpse["corpse_owner_id"] = owner
	return corpse


func _actions() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for sent: Dictionary in _connection.sent:
		if Protocol.as_string(sent.get("type")) == "action":
			out.append(sent)
	return out


func _last_action() -> Dictionary:
	var actions := _actions()
	return {} if actions.is_empty() else actions[actions.size() - 1]


func _node(path: String) -> Control:
	return _main.get_node(path) as Control


func _text(name: String) -> String:
	var node := _bar.find_child(name, true, false)
	if node is Label:
		return (node as Label).text
	return (node as Button).text


func _confirm() -> ConfirmationDialog:
	return _bar.find_child("DungeonLeaveConfirm", true, false) as ConfirmationDialog


static func _leave_confirm_rejection() -> Dictionary:
	return {"type": "action_rejected", "seq": 1, "verb": "dungeon_leave",
		"reason_code": "WRONG_STATE", "message": {"key": "dungeon.leave_confirm", "params": {}}}


# 표시줄

func test_세계_방과_옛_서버에서는_표시줄이_없고_빈칸이_그대로다() -> void:
	_world_room()
	assert_false(_bar.visible)
	assert_true(_node("%Hud/HudSpacer").visible)
	assert_true(_node("%Minimap").visible)
	assert_eq(_bar.get_parent(), _main.get_node("%Hud"), "HUD 안")
	assert_eq(_bar.get_index(), _main.get_node("%Hud/HudSpacer").get_index() + 1, "빈칸 바로 뒤")


func test_던전_방이면_이름과_방_순서와_남은_시간과_나가기를_보이고_미니맵을_숨긴다() -> void:
	_dungeon_room([], 2, 2710)
	assert_true(_bar.visible)
	assert_false(_node("%Hud/HudSpacer").visible, "표시줄이 가운데를 차지한다")
	assert_false(_node("%Minimap").visible, "세계 미니맵·좌표·지도 버튼")
	assert_eq(_text("DungeonPlace"), "코볼드 굴 · 방 2/5")
	assert_eq(_text("DungeonClock"), "남은 시간 45:10")
	assert_eq(_text("DungeonLeaveButton"), "나가기")
	_translator.set_locale("en")
	assert_eq(_text("DungeonPlace"), "Kobold Den · Room 2/5")
	assert_eq(_text("DungeonClock"), "Time left 45:10")
	assert_eq(_text("DungeonLeaveButton"), "Leave")


func test_방을_옮기면_순서와_시간을_다시_맞추고_세계로_나오면_숨는다() -> void:
	_dungeon_room([], 1, 3600)
	_dungeon_room([], 3, 1500)
	assert_eq(_text("DungeonPlace"), "코볼드 굴 · 방 3/5")
	assert_eq(_bar.seconds_left(), 1500)
	_world_room()
	assert_false(_bar.visible)
	assert_true(_node("%Hud/HudSpacer").visible)
	assert_true(_node("%Minimap").visible)
	assert_eq(_bar.seconds_left(), 0)


func test_player_dungeon_이_같은_인스턴스면_남은_시간을_맞춘다() -> void:
	_dungeon_room([], 2, 2710)
	var summary := _instance(2, 100)
	summary.erase("local")
	_receive({"type": "player_state", "player": {"id": "me", "dungeon": summary}})
	assert_eq(_bar.seconds_left(), 100)
	assert_eq(_text("DungeonClock"), "남은 시간 1:40")
	var other := _instance(2, 5, "i-other")
	_receive({"type": "player_state", "player": {"id": "me", "dungeon": other}})
	assert_eq(_bar.seconds_left(), 100, "다른 인스턴스 요약은 무시한다")
	_receive({"type": "player_state", "player": {"id": "me", "dungeon": null}})
	assert_eq(_bar.seconds_left(), 100, "null 은 방이 바뀔 때 room_info 가 정리한다")


func test_남은_시간은_분과_초다() -> void:
	assert_eq(DungeonView.clock_text(0), "0:00")
	assert_eq(DungeonView.clock_text(65), "1:05")
	assert_eq(DungeonView.clock_text(3600), "60:00")
	assert_eq(DungeonView.clock_text(-3), "0:00")
	assert_eq(DungeonView.expires_in({"expires_in": -1}), 0)
	assert_eq(DungeonView.expires_in({}), 0, "옛 서버")


# 나가기

func test_나가기는_대상_없이_보내고_확인_거절이면_확인_창에서_confirm_으로_다시_보낸다() -> void:
	_dungeon_room()
	_bar.find_child("DungeonLeaveButton", true, false).emit_signal("pressed")
	assert_eq(_last_action().get("verb"), "dungeon_leave")
	assert_false(_last_action().has("target"))
	assert_false(_last_action().has("params"), "처음에는 확인 없이 보낸다")

	assert_true(_bar.handle_rejected(_leave_confirm_rejection()), "표시줄이 맡고 로그에 남기지 않는다")
	assert_eq(_confirm().dialog_text, "지금 나가면 이번 굴은 실패로 끝나고 바친 물건은 돌아오지 않습니다.")
	assert_eq(_confirm().ok_button_text, "나간다")
	assert_eq(_confirm().cancel_button_text, "머문다")
	_confirm().confirmed.emit()
	assert_eq(_last_action().get("verb"), "dungeon_leave")
	assert_eq(_last_action().get("params"), {"confirm": true})


func test_확인이_아닌_거절은_공통_경로가_안내한다() -> void:
	_dungeon_room()
	var payload := {"type": "action_rejected", "verb": "dungeon_leave", "reason_code": "WRONG_STATE",
		"message": {"key": "dungeon.in_combat", "params": {}}}
	assert_false(_bar.handle_rejected(payload))
	var offer := _leave_confirm_rejection()
	offer["verb"] = "offer"
	assert_false(_bar.handle_rejected(offer), "다른 verb")


func test_회차_획득물이_있으면_확인_창에_사라진다는_줄을_잇는다() -> void:
	_dungeon_room()
	_receive({"type": "inventory", "equipped": {}, "items": [
		{"id": "a", "kind": "object", "name": {"en": "Trinket", "ko": "장신구"}, "run_loot": true,
			"stack_count": 2},
		{"id": "b", "kind": "object", "name": {"en": "Fang", "ko": "송곳니"}, "run_loot": true},
		{"id": "c", "kind": "object", "name": {"en": "Club", "ko": "곤봉"}},
	]})
	_bar.handle_rejected(_leave_confirm_rejection())
	assert_contains(_confirm().dialog_text, "\n굴에서 얻은 물건 3개도 사라집니다.")


func test_세계로_나온_뒤_확인을_눌러도_보내지_않는다() -> void:
	_dungeon_room()
	_bar.handle_rejected(_leave_confirm_rejection())
	_world_room()
	var before := _actions().size()
	_confirm().confirmed.emit()
	assert_eq(_actions().size(), before)


func test_새벽빛_기둥은_나가기가_첫_동사이고_팝오버에서_표시줄_길로_보낸다() -> void:
	var verbs := ActionRules.for_room_entity(_shaft())
	assert_eq(verbs, ["dungeon_leave", "examine"] as Array[String])
	assert_eq(ActionRules.default_verb(verbs), "dungeon_leave")
	var plain := _shaft()
	plain.erase("dungeon_leave")
	assert_false(ActionRules.for_room_entity(plain).has("dungeon_leave"), "옛 서버")
	assert_eq(_translator.t("ui.verb.dungeon_leave"), "굴에서 나가기")

	_dungeon_room([_shaft()])
	_main._on_popover_action("dungeon_leave", "shaft-1")
	assert_eq(_last_action().get("verb"), "dungeon_leave")
	assert_false(_last_action().has("target"), "계약: 대상 없음")


# 서버 S4: 회차 획득물과 본인 전용 시체

func test_남의_본인_전용_시체는_열기를_숨긴다() -> void:
	var mine := ActionRules.for_room_entity(_corpse("me"), {"self_id": "me"})
	assert_true(mine.has("open"))
	var others := ActionRules.for_room_entity(_corpse("someone"), {"self_id": "me"})
	assert_false(others.has("open"))
	assert_true(others.has("examine"))
	assert_true(ActionRules.for_room_entity(_corpse(""), {"self_id": "me"}).has("open"), "몬스터 시체")
	assert_true(ActionRules.for_room_entity(_corpse("someone")).has("open"), "내 id 를 모르면 서버가 거절한다")


func test_탐험_화면은_내_id_로_시체_동사를_고른다() -> void:
	_receive({"type": "player_state", "player": {"id": "me"}})
	_receive({"type": "room_info", "room": {"id": "r-altar", "x": -12, "y": 2, "exits": []},
		"entities": [_corpse("someone")]})
	assert_false(_main._verbs_for(_corpse("someone")).has("open"))
	assert_true(_main._verbs_for(_corpse("me")).has("open"))


func test_회차_획득물은_정보_줄에_굴에서_얻은_것을_붙인다() -> void:
	var item := {"id": "a", "kind": "object", "run_loot": true}
	assert_eq(ItemQuality.detail_text(item, _translator), "굴에서 얻은 것")
	assert_eq(ItemQuality.detail_text({"id": "b", "kind": "object"}, _translator), "", "일반 물건")
	assert_eq(DungeonView.run_loot_count([item, {"run_loot": true, "stack_count": 4}, {}]), 5)


func test_S4_거절_키와_표시줄_문구가_ko_en_에_있다() -> void:
	for key: String in ["obj.run_loot", "corpse.not_yours", "ui.verb.dungeon_leave",
			"ui.inventory.run_loot", "ui.dungeon.time_left", "ui.dungeon.leave", "ui.dungeon.leave_hint",
			"ui.dungeon.leave_title", "ui.dungeon.leave_loot", "ui.dungeon.leave_ok",
			"ui.dungeon.leave_cancel"]:
		for locale: String in ["en", "ko"]:
			_translator.set_locale(locale)
			assert_ne(_translator.t(key), key, "%s %s" % [key, locale])
