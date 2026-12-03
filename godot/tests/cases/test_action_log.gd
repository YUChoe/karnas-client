extends TestCase

## 내가 한 행동을 메인 로그에 남기는 규칙 검증.
##
## 서버가 결과 줄을 보내는 동사는 줄을 만들지 않고, 보내지 않는 동사만 만든다.
## 이동은 도착한 방 정보로 찍고, 거절되면 사유 줄을 잇는다.

const RAT_ID := "m-rat"
const MONK_ID := "m-monk"
const CHEST_ID := "o-chest"
const NOTE_ID := "i-note"
const DAGGER_ID := "o-dagger"

var _state: GameStateStore = null
var _log: ActionLog = null
var _translator: TranslatorService = null


func before_each() -> void:
	if _state != null:
		_state.free()
	if _translator != null:
		_translator.free()
	_state = GameStateStore.new()
	_log = ActionLog.new()
	_translator = TranslatorService.new()
	_translator.load_translations()
	_translator.set_locale("ko")
	_state.entities = {
		RAT_ID: {"id": RAT_ID, "kind": "monster",
			"name": {"en": "Small Rat", "ko": "작은 쥐"}},
		MONK_ID: {"id": MONK_ID, "kind": "monster",
			"name": {"en": "Brother Marcus", "ko": "마르쿠스 수도사"}},
		CHEST_ID: {"id": CHEST_ID, "kind": "object",
			"name": {"en": "Old Chest", "ko": "낡은 상자"}},
		DAGGER_ID: {"id": DAGGER_ID, "kind": "object",
			"name": {"en": "Rusty Dagger", "ko": "녹슨 단검"}},
	}
	_state.inventory = {"items": [
		{"id": NOTE_ID, "name": {"en": "Torn Note", "ko": "찢어진 쪽지"}},
	]}


func _text(message: Dictionary) -> String:
	return _translator.render(message)


func test_대화_시작과_선택은_대화_기록이_맡아_남기지_않는다() -> void:
	_state.dialogue = {"choices": [{"index": 1, "text": {"en": "Who?", "ko": "누구?"}}]}
	assert_true(_log.on_sent(1, "talk", MONK_ID, {}, _state).is_empty())
	assert_true(_log.on_sent(2, "dialogue_choice", "", {"choice": 1}, _state).is_empty())


func test_전투_밖_공격은_남긴다() -> void:
	var line := _log.on_sent(1, "attack", RAT_ID, {}, _state)
	assert_eq(_text(line), "\"작은 쥐\" 을(를) 공격합니다.")


func test_전투_중_공격은_서버_줄이_있어_남기지_않는다() -> void:
	_state.combat = {"combat_id": "c1", "is_over": false}
	assert_true(_log.on_sent(1, "attack", RAT_ID, {}, _state).is_empty())


func test_서버가_결과_줄을_보내는_동사는_남기지_않는다() -> void:
	for verb: String in [
			"get", "drop", "give", "put", "take_from", "equip", "unequip",
			"unequip_all", "use", "use_item", "rest", "stand", "absorb",
			"follow", "unfollow", "emote", "changename", "flee"]:
		assert_true(_log.on_sent(1, verb, DAGGER_ID, {}, _state).is_empty(), verb)


func test_시스템_요청은_남기지_않는다() -> void:
	for verb: String in ["look", "request_state", "request_inventory", "examine"]:
		assert_true(_log.on_sent(1, verb, "", {}, _state).is_empty(), verb)


func test_열기와_읽기는_방과_소지품_이름을_찾는다() -> void:
	assert_eq(_text(_log.on_sent(1, "open", CHEST_ID, {}, _state)),
		"\"낡은 상자\" 을(를) 엽니다.")
	assert_eq(_text(_log.on_sent(2, "read", NOTE_ID, {}, _state)),
		"\"찢어진 쪽지\" 을(를) 읽습니다.")


func test_쪽_넘김은_남기지_않는다() -> void:
	assert_true(_log.on_sent(1, "read", NOTE_ID, {"page": 2}, _state).is_empty())


func test_모르는_대상은_남기지_않는다() -> void:
	assert_true(_log.on_sent(1, "open", "nobody", {}, _state).is_empty())


func test_대화_끝내기는_화자_이름으로_남긴다() -> void:
	_state.dialogue = {
		"speaker": {"name": {"en": "Brother Marcus", "ko": "마르쿠스 수도사"}},
	}
	assert_eq(_text(_log.on_sent(3, "dialogue_end", "", {}, _state)),
		"\"마르쿠스 수도사\" 와(과)의 대화를 마칩니다.")


func test_턴_넘김을_남긴다() -> void:
	assert_eq(_text(_log.on_sent(1, "end_turn", "", {}, _state)), "턴을 넘깁니다.")


func test_이동은_보낼_때가_아니라_도착할_때_남긴다() -> void:
	assert_true(_log.on_sent(5, "move", "", {"direction": "north"}, _state).is_empty())
	var line := _log.on_room_changed({"x": 2, "y": 0, "room_type": "town"})
	assert_eq(_text(line), "북쪽으로 이동합니다 → 마을 (2, 0)")
	# 한 번 찍으면 다음 방 정보(재동기화 look)에는 찍지 않는다
	assert_true(_log.on_room_changed({"x": 2, "y": 0}).is_empty())


func test_통로_진입과_지형_없는_방() -> void:
	_log.on_sent(1, "enter", "", {}, _state)
	assert_eq(_text(_log.on_room_changed({"x": 3, "y": -1, "room_type": "unknown"})),
		"통로로 들어갑니다 → (3, -1)")


func test_요청_없이_온_방_정보는_남기지_않는다() -> void:
	assert_true(_log.on_room_changed({"x": 0, "y": 0}).is_empty())


func test_거절된_이동은_도착_줄을_남기지_않는다() -> void:
	_log.on_sent(7, "move", "", {"direction": "west"}, _state)
	assert_true(_log.on_rejected(7, {"reason_code": "NOT_APPLICABLE"}).is_empty())
	assert_true(_log.on_room_changed({"x": 0, "y": 0}).is_empty())


func test_행동_줄을_남긴_요청이_거절되면_사유를_잇는다() -> void:
	_log.on_sent(3, "open", CHEST_ID, {}, _state)
	var reason := _log.on_rejected(3, {"reason_code": "WRONG_STATE",
		"message": {"key": "rest.reject.in_combat", "params": {}}})
	assert_eq(reason.get("key"), "rest.reject.in_combat")
	# 같은 거절을 두 번 잇지 않는다
	assert_true(_log.on_rejected(3, {"reason_code": "WRONG_STATE"}).is_empty())


func test_행동_줄이_없는_요청의_거절은_잇지_않는다() -> void:
	_log.on_sent(4, "get", DAGGER_ID, {}, _state)
	assert_true(_log.on_rejected(4, {"reason_code": "INVENTORY_FULL"}).is_empty())


func test_locale_을_바꾸면_다시_번역된다() -> void:
	var line := _log.on_sent(1, "open", CHEST_ID, {}, _state)
	_translator.set_locale("en")
	assert_eq(_text(line), "You open \"%s\"." % _translator.pick(
		Protocol.as_dict(_state.entities[CHEST_ID]).get("name")))
	_log.on_sent(2, "move", "", {"direction": "east"}, _state)
	assert_eq(_text(_log.on_room_changed({"x": 1, "y": 1, "room_type": "forest"})),
		"You head east → %s (1, 1)" % _translator.t("ui.terrain.forest"))


func test_행동_줄_키가_모두_ko_en_에_있다() -> void:
	var keys: Array[String] = [
		"enter", "dialogue_end", "attack",
		"end_turn", "open", "read"]
	for direction: String in ["north", "south", "east", "west"]:
		keys.append("move." + direction)
	for tail: String in keys:
		var key := ActionLog.KEY_PREFIX + tail
		for locale: String in ["en", "ko"]:
			_translator.set_locale(locale)
			assert_ne(_translator.t(key), key, "%s %s" % [key, locale])


func test_송신기가_보낸_액션을_알린다() -> void:
	var sender := ActionSender.new()
	var seen: Array = []
	sender.action_sent.connect(
		func(seq: int, verb: String, _t: String, _p: Dictionary) -> void:
			seen.append([seq, verb]))
	# 연결이 없으면 보내지 못했으므로 알리지 않는다
	assert_eq(sender.send_action("talk", MONK_ID), 0)
	assert_eq(seen.size(), 0)
	sender.free()


## 이동 거절 사유는 행동 줄이 없어도 로그에 남는다(이슈 #45). 조립 지점은 탐험 화면이
## 떠 있으면 알림 줄에 띄우지 않는다
func test_이동_거절_사유는_행동_줄_없이도_남는다() -> void:
	for verb: String in ["move", "enter", "move_to"]:
		_log.on_sent(8, verb, "", {"direction": "north"}, _state)
		var reason := _log.on_rejected(8, {"verb": verb, "reason_code": "WRONG_STATE"})
		assert_eq(reason.get("key"), "ui.rejection.WRONG_STATE", verb)
	# 문구가 없는 코드는 남기지 않는다. 막힌 출구는 서버가 `movement.no_exit` 를 보낸다
	assert_true(_log.on_rejected(9, {"verb": "move", "reason_code": "NOT_APPLICABLE"}).is_empty())
