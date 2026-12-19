extends TestCase

## 던전 클리어·보상 패널·실패 문구·이어 하기(item 173 C4, instance-dungeon R9.6·R9.11, design 10장)와
## 서버 S5 계약(e7d8f44): `dungeon.cleared` 는 `inventory`·`player_state`(`state: cleared`) 뒤에 오고
## `rewards` 는 템플릿별로 합쳐 실버는 `silver_coin`, EoL 은 `essence_of_life` 로 온다.
## `dungeon.failed` 는 사유와 상관없이 한 문장이라 사유별 문구는 클라이언트가 고른다.

const MAIN_SCENE := preload("res://scenes/main/main.tscn")
const ExploreCase := preload("res://tests/cases/test_explore_layout.gd")

var _state: GameStateStore = null
var _translator: TranslatorService = null
var _sender: ActionSender = null
var _connection: ExploreCase.FakeConnection = null
var _dispatcher: Dispatcher = null
var _main: MainScreen = null
var _bar: DungeonBar = null
var _reward: DungeonReward = null
var _notice: DungeonNotice = null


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
	_reward = DungeonReward.attach(_main, _state, _translator, _bar, [])
	_notice = DungeonNotice.attach(_main, _state, _translator)


func _notify_ready(node: Node) -> void:
	for child: Node in node.get_children():
		_notify_ready(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)


func _receive(payload: Dictionary) -> void:
	_dispatcher.handle_frame(JSON.stringify(payload))


static func _instance(state: String = "active", expires_in: int = 2710, instance_id: String = "i1") -> Dictionary:
	return {"dungeon_id": "kobold_den", "name": {"en": "Kobold Den", "ko": "코볼드 굴"},
		"instance_id": instance_id, "index": 5, "total": 5, "state": state, "local": [1, 3],
		"expires_in": expires_in}


func _dungeon_room(state: String = "active", expires_in: int = 2710, entities: Array = []) -> void:
	_receive({"type": "room_info", "room": {"id": "r-boss", "x": -12, "y": 2, "exits": ["south"],
		"instance": _instance(state, expires_in)}, "entities": entities, "nearby_rooms": [],
		"nearby_radius": null})


func _world_room() -> void:
	_receive({"type": "room_info", "room": {"id": "r-altar", "x": -12, "y": 2, "exits": []},
		"entities": []})


func _player(dungeon: Variant, id: String = "me") -> void:
	_receive({"type": "player_state", "player": {"id": id, "dungeon": dungeon}})


func _event(key: String, params: Dictionary = {}) -> void:
	_receive({"type": "event", "category": "system", "message": {"key": key, "params": params}})


func _cleared(rewards: Array, first_clear: bool = true) -> void:
	_event("dungeon.cleared", {"instance_id": "i1", "dungeon_id": "kobold_den", "rewards": rewards,
		"first_clear": first_clear, "eject_in": 180})


func _inventory() -> void:
	_receive({"type": "inventory", "equipped": {}, "items": [
		{"id": "a", "kind": "object", "template_id": "kobold_trinket",
			"name": {"en": "Kobold Trinket", "ko": "코볼드 장신구"}, "stack_count": 2},
		{"id": "s", "kind": "object", "template_id": "silver_coin",
			"name": {"en": "Silver Coin", "ko": "은화"}, "stack_count": 40},
	]})


func _actions() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for sent: Dictionary in _connection.sent:
		if Protocol.as_string(sent.get("type")) == "action":
			out.append(sent)
	return out


func _last_action() -> Dictionary:
	var actions := _actions()
	return {} if actions.is_empty() else actions[actions.size() - 1]


func _label(owner: Node, name: String) -> String:
	var node := owner.find_child(name, true, false)
	if node is Label:
		return (node as Label).text
	return (node as Button).text


func _reward_rows() -> Array[String]:
	var out: Array[String] = []
	for row: Node in _reward.find_child("RewardList", true, false).get_children():
		if row.is_queued_for_deletion():
			continue
		for child: Node in row.get_children():
			if child is Label:
				out.append((child as Label).text)
	return out


func _last_log_text() -> String:
	var entry: Dictionary = _state.event_log[_state.event_log.size() - 1]
	return _translator.render(Protocol.as_dict(entry.get("message")))


# 규칙

func test_보상_줄은_수량이_있는_템플릿만_받은_순서대로다() -> void:
	var rows := DungeonView.rewards_of({"rewards": [
		{"template_id": "kobold_trinket", "quantity": 2}, {"template_id": "", "quantity": 1},
		{"template_id": "silver_coin", "quantity": 0}, {"template_id": "essence_of_life", "quantity": 3},
		"broken"]})
	assert_eq(rows, [{"template_id": "kobold_trinket", "quantity": 2},
		{"template_id": "essence_of_life", "quantity": 3}] as Array[Dictionary])
	assert_eq(DungeonView.rewards_of({}), [] as Array[Dictionary], "받은 것이 없으면 빈 배열")


func test_보상_이름은_소지품에서_찾고_없으면_실버와_EoL_은_번역_키_그_밖은_템플릿_id() -> void:
	var items := [{"id": "a", "template_id": "kobold_trinket", "name": {"ko": "코볼드 장신구"}}]
	assert_eq(DungeonView.reward_item("kobold_trinket", items, _translator).get("id"), "a")
	var eol := DungeonView.reward_item("essence_of_life", items, _translator)
	assert_eq(_translator.pick(eol.get("name")), "생명의 정수")
	assert_eq(ItemIcons.key_of(eol), "object/essence_of_life", "그림은 템플릿 열쇠")
	assert_eq(_translator.pick(DungeonView.reward_item("silver_coin", [], _translator).get("name")), "실버")
	assert_eq(_translator.pick(DungeonView.reward_item("odd_thing", [], _translator).get("name")), "odd_thing")


func test_실패는_아는_사유면_사유별_키로_바꾸고_모르면_서버_문장_그대로다() -> void:
	for reason: String in DungeonView.FAILED_REASONS:
		var message := DungeonView.event_message({"key": "dungeon.failed", "params": {"reason": reason}})
		assert_eq(message.get("key"), "ui.dungeon.failed." + reason)
		assert_eq(Protocol.as_dict(message.get("params")).get("reason"), reason, "params 는 그대로")
		for locale: String in ["en", "ko"]:
			_translator.set_locale(locale)
			assert_ne(_translator.render(message), message.get("key"), "%s %s" % [reason, locale])
		_translator.set_locale("ko")
	var odd := {"key": "dungeon.failed", "params": {"reason": "admin"}}
	assert_eq(DungeonView.event_message(odd), odd, "모르는 사유")
	var other := {"key": "dungeon.left", "params": {}}
	assert_eq(DungeonView.event_message(other), other)
	assert_true(DungeonView.is_failed_key("dungeon.failed"))
	assert_true(DungeonView.is_failed_key("ui.dungeon.failed.death"))


func test_실패_알림은_로그에_사유별_문구로_남는다() -> void:
	_world_room()
	_event("dungeon.failed", {"instance_id": "i1", "dungeon_id": "kobold_den", "reason": "abandon"})
	assert_eq(_last_log_text(), "굴을 그만두고 돌상 앞으로 물러났습니다. 바친 물건은 돌아오지 않습니다.")
	_event("dungeon.failed", {"instance_id": "i1", "dungeon_id": "kobold_den", "reason": "death"})
	assert_eq(_last_log_text(), "굴에서 쓰러져 돌상 앞에서 깨어났습니다. 이번 굴은 실패로 끝났습니다.")
	_event("dungeon.failed", {"instance_id": "i1", "dungeon_id": "kobold_den", "reason": "timeout"})
	assert_eq(_last_log_text(), "빛이 다할 때까지 굴을 끝내지 못해 돌상 앞으로 물러났습니다.")
	_event("dungeon.failed", {"instance_id": "i1", "dungeon_id": "kobold_den"})
	assert_eq(_last_log_text(), "굴에서 물러났습니다.", "사유가 없으면 서버 문장")


func test_클리어_문장은_S5_계약대로_무작위만_말한다() -> void:
	assert_eq(_translator.t("dungeon.cleared"), "굴을 끝까지 밝혔습니다. 보상은 그때마다 무작위로 정해집니다.")
	_translator.set_locale("en")
	assert_eq(_translator.t("dungeon.cleared"), "You have cleared the burrow. Rewards are decided at random each time.")


# 클리어 뒤 표시줄

func test_클리어하면_표시줄_남은_시간이_돌상_앞으로_카운트다운이_된다() -> void:
	_dungeon_room("active", 1800)
	assert_eq(_label(_bar, "DungeonClock"), "남은 시간 30:00")
	var summary := _instance("cleared", 180)
	summary.erase("local")
	_player(summary)
	assert_true(_bar.is_closing())
	assert_eq(_label(_bar, "DungeonClock"), "돌상 앞으로 3:00")
	_translator.set_locale("en")
	assert_eq(_label(_bar, "DungeonClock"), "Back to the offering table in 3:00")


func test_cleared_의_eject_in_으로도_맞춘다() -> void:
	_dungeon_room("active", 1800)
	_event("dungeon.cleared", {"instance_id": "i1", "dungeon_id": "kobold_den", "rewards": [],
		"first_clear": false, "eject_in": 95})
	assert_true(_bar.is_closing())
	assert_eq(_bar.seconds_left(), 95)
	assert_eq(_label(_bar, "DungeonClock"), "돌상 앞으로 1:35")


func test_다른_인스턴스의_클리어는_표시줄을_바꾸지_않는다() -> void:
	_dungeon_room("active", 1800)
	_event("dungeon.cleared", {"instance_id": "i-other", "rewards": [], "eject_in": 10})
	assert_false(_bar.is_closing())
	assert_eq(_bar.seconds_left(), 1800)


func test_클리어_상태의_방으로_돌아오면_처음부터_돌상_앞으로다() -> void:
	_dungeon_room("cleared", 120)
	assert_eq(_label(_bar, "DungeonClock"), "돌상 앞으로 2:00")
	_world_room()
	_dungeon_room("active", 3000)
	assert_eq(_label(_bar, "DungeonClock"), "남은 시간 50:00", "새 던전 인스턴스")


func test_이어_하기_알림의_expires_in_으로_맞추고_중앙에_알린다() -> void:
	_dungeon_room("active", 2000)
	_event("dungeon.resumed", {"instance_id": "i1", "dungeon_id": "kobold_den", "expires_in": 1700})
	assert_eq(_bar.seconds_left(), 1700)
	assert_eq(_notice.text(), "빛이 아직 굴을 비추고 있습니다. 하던 길을 이어 갑니다.")


# 보상 패널

func test_클리어하면_받은_것과_첫_클리어_표시와_나가기를_보인다() -> void:
	_dungeon_room()
	_inventory()
	_cleared([{"template_id": "kobold_trinket", "quantity": 2}, {"template_id": "silver_coin", "quantity": 40},
		{"template_id": "essence_of_life", "quantity": 3}])
	assert_true(_reward.is_open())
	assert_eq(_reward.get_parent(), _main.get_node("%MainArea"), "가운데 영역 위")
	assert_eq(_label(_reward, "RewardTitle"), "코볼드 굴 클리어")
	assert_eq(_label(_reward, "RewardLead"), "굴을 끝까지 밝혔습니다. 보상은 그때마다 무작위로 정해집니다.")
	assert_true((_reward.find_child("RewardFirstClear", true, false) as Control).visible)
	assert_eq(_reward_rows(), ["코볼드 장신구 ×2", "은화 ×40", "생명의 정수 ×3"] as Array[String])
	assert_false((_reward.find_child("RewardEmpty", true, false) as Control).visible)
	assert_eq(_label(_reward, "RewardClock"), "돌상 앞으로 3:00")
	assert_eq(_label(_reward, "RewardLeave"), "나가기")

	_reward.find_child("RewardLeave", true, false).emit_signal("pressed")
	assert_eq(_last_action().get("verb"), "dungeon_leave")
	assert_false(_last_action().has("params"), "클리어 뒤에는 서버가 확인을 묻지 않는다")


func test_두_번째_클리어는_첫_클리어_표시가_없고_빈_보상은_안내한다() -> void:
	_dungeon_room()
	_cleared([], false)
	assert_true(_reward.is_open())
	assert_false((_reward.find_child("RewardFirstClear", true, false) as Control).visible)
	assert_true((_reward.find_child("RewardEmpty", true, false) as Control).visible)
	assert_eq(_label(_reward, "RewardEmpty"), "이번에는 받은 것이 없습니다.")
	assert_eq(_reward_rows(), [] as Array[String])


func test_패널에는_확률이나_재물_효과가_없다() -> void:
	_dungeon_room()
	_cleared([{"template_id": "kobold_trinket", "quantity": 1}])
	for name: String in ["RewardTitle", "RewardLead", "RewardFirstClear", "RewardHeading"]:
		var text := _label(_reward, name)
		assert_false(text.contains("%"), name)
		assert_false(text.contains("확률"), name)
		assert_false(text.contains("재물"), name)


func test_던전_방을_벗어나면_닫고_같은_클리어로_돌아오면_다시_연다() -> void:
	_dungeon_room()
	_cleared([{"template_id": "kobold_trinket", "quantity": 1}])
	_state.reset_session()
	assert_false(_reward.is_open(), "접속이 끊겼다")
	_dungeon_room("cleared", 150)
	assert_true(_reward.is_open(), "이어 하기")
	assert_eq(_reward.rewards(), [{"template_id": "kobold_trinket", "quantity": 1}] as Array[Dictionary])
	_world_room()
	assert_false(_reward.is_open(), "내보내졌다")


func test_닫기로_닫으면_같은_인스턴스에서_다시_열지_않는다() -> void:
	_dungeon_room()
	_cleared([])
	assert_true(_reward.handle_escape())
	assert_false(_reward.is_open())
	_dungeon_room("cleared", 100)
	assert_false(_reward.is_open())
	assert_false(_reward.handle_escape(), "닫혀 있으면 Esc 를 넘긴다")


func test_보상_패널이_열리면_다른_모달을_닫는다() -> void:
	var other := DungeonReward.new()
	other.visible = true
	var panel := DungeonReward.attach(_main, _state, _translator, _bar, [other])
	_dungeon_room()
	_cleared([])
	assert_true(panel.is_open())
	assert_false(other.visible)
	other.free()


# 중앙 알림

func test_입장_문장과_단계_문장을_한_상자에_잇는다() -> void:
	_dungeon_room()
	_event("dungeon.entered", {"dungeon_id": "kobold_den", "dungeon": {"en": "Kobold Den", "ko": "코볼드 굴"},
		"instance_id": "i1", "tier": 2, "total": 5})
	_event("dungeon.kobold_den.enter")
	_event("dungeon.tier.2")
	assert_eq(_notice.text(), "코볼드 굴에 들어섰습니다.\n빛이 굴 바닥을 고르게 덮습니다.")


func test_실패는_사유별_문구로_중앙에_알린다() -> void:
	_world_room()
	_event("dungeon.failed", {"instance_id": "i1", "dungeon_id": "kobold_den", "reason": "timeout"})
	_event("dungeon.kobold_den.fade")
	assert_eq(_notice.text(), "빛이 다할 때까지 굴을 끝내지 못해 돌상 앞으로 물러났습니다.")


func test_끊긴_사이_던전이_끝났으면_다시_로그인한_뒤_알린다() -> void:
	_player(null)
	_dungeon_room()
	_state.reset_session()
	_receive({"type": "login_result", "success": true, "player": {"id": "me"}})
	_world_room()
	_player(null)
	assert_eq(_notice.text(), "접속이 끊긴 사이 굴이 닫혔습니다. 돌상 앞에서 다시 시작합니다.")
	assert_eq(_last_log_text_main(), "접속이 끊긴 사이 굴이 닫혔습니다. 돌상 앞에서 다시 시작합니다.")


func test_이어_하거나_나온_뒤거나_다른_캐릭터나_옛_서버면_끊김_알림이_없다() -> void:
	# 이어 하기
	_player(null)
	_dungeon_room()
	_state.reset_session()
	_receive({"type": "login_result", "success": true, "player": {"id": "me"}})
	_dungeon_room()
	_player(_instance())
	assert_eq(_notice.text(), "")
	# 정상으로 나온 뒤
	_event("dungeon.left", {"instance_id": "i1", "dungeon_id": "kobold_den"})
	_notice.hide()
	_state.reset_session()
	_receive({"type": "login_result", "success": true, "player": {"id": "me"}})
	_world_room()
	_player(null)
	assert_eq(_notice.text(), "")
	# 다른 캐릭터
	_dungeon_room()
	_state.reset_session()
	_receive({"type": "login_result", "success": true, "player": {"id": "alt"}})
	_world_room()
	_player(null, "alt")
	assert_eq(_notice.text(), "")
	# 옛 서버(`dungeon` 필드 없음)
	_player(null)
	_dungeon_room()
	_state.reset_session()
	_receive({"type": "login_result", "success": true, "player": {"id": "me"}})
	_world_room()
	_receive({"type": "player_state", "player": {"id": "me"}})
	assert_eq(_notice.text(), "")


func _last_log_text_main() -> String:
	var entries: Array[Dictionary] = _main._log._entries
	return _translator.render(Protocol.as_dict(entries[entries.size() - 1].get("message")))


# 나가기 확인과 팝오버

func test_나가기_확인_창을_띄우면_열린_팝오버를_닫는다() -> void:
	var shaft := {"id": "shaft-1", "kind": "object", "name": {"en": "Shaft of Dawn Light", "ko": "새벽빛 기둥"},
		"is_fixed": true, "dungeon_leave": true}
	_dungeon_room("active", 2710, [shaft])
	_main._on_entity_selected("shaft-1")
	var popover := _main.find_child("ActionPopover", true, false) as Control
	assert_true(popover.visible, "기둥 팝오버가 열렸다")
	_main._on_popover_action("dungeon_leave", "shaft-1")
	_bar.handle_rejected({"type": "action_rejected", "seq": 1, "verb": "dungeon_leave",
		"reason_code": "WRONG_STATE", "message": {"key": "dungeon.leave_confirm", "params": {}}})
	assert_false(popover.visible, "확인 창 뒤에 메뉴가 남지 않는다")


func test_C4_문구가_ko_en_에_있다() -> void:
	for key: String in ["ui.dungeon.eject_in", "ui.dungeon.reward.title", "ui.dungeon.reward.close",
			"ui.dungeon.reward.first_clear", "ui.dungeon.reward.heading", "ui.dungeon.reward.row",
			"ui.dungeon.reward.empty", "ui.dungeon.reward_name.silver_coin",
			"ui.dungeon.reward_name.essence_of_life", DungeonView.LOST_KEY]:
		for locale: String in ["en", "ko"]:
			_translator.set_locale(locale)
			assert_ne(_translator.t(key), key, "%s %s" % [key, locale])
