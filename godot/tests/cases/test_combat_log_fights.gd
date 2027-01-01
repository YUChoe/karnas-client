extends TestCase

## 전투 기록 칸은 지금 싸움의 줄만 보인다(item 307).
##
## 새 싸움이 열렸는데 앞 싸움의 "승리!" 가 남아 있으면 방금 이긴 것으로 읽힌다. 같은 싸움으로 돌아온
## 때(재접속, 도주 뒤 합류)와 사람·몹이 더 들어온 때는 줄이 그대로 있어야 한다.

const COMBAT_SCENE := preload("res://scenes/combat/combat.tscn")
const LOG_SCENE := preload("res://scenes/main/event_log.tscn")
const HIT_KO := "✅ 명중! 하얀서리에게 1 데미지를 입혔습니다!"

var _translator: TranslatorService = null
var _state: GameStateStore = null
var _combat: CombatScreen = null


func before_each() -> void:
	for node: Node in [_combat, _state, _translator]:
		if node != null:
			node.free()
	_translator = TranslatorService.new()
	_translator.load_translations()
	_translator.set_locale("ko")
	_state = GameStateStore.new()
	_state.player = {"id": "me", "display_name": "하얀서리"}
	_combat = COMBAT_SCENE.instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(_combat)
	_combat.bind(_state, _translator)


func _fighter(id: String, hp: int) -> Dictionary:
	return {"id": id, "name": {"ko": id, "en": id}, "hp": hp, "max_hp": 9, "is_alive": hp > 0}


func _fight(combat_id: String, over: bool = false, allies: Array = ["me"], enemies: Array = ["r1"]) -> void:
	_state.apply_combat_state({"combat_id": combat_id, "current_turn": "me", "is_my_turn": true,
		"turn_order": allies + enemies, "is_over": over,
		"allies": allies.map(func(id: String) -> Dictionary: return _fighter(id, 9)),
		"enemies": enemies.map(func(id: String) -> Dictionary: return _fighter(id, 0 if over else 9))})


func _event(key: String, params: Dictionary = {}) -> void:
	_state.apply_event({"category": "combat", "message": {"key": key, "params": params}})


func _hit(params: Dictionary = {}) -> void:
	var all := {"target": {"ko": "하얀서리", "en": "Whitefrost"}, "damage": 1}
	all.merge(params)
	_event("combat.hit", all)


func _win(combat_id: String) -> void:
	_event("combat.victory", {"monster": {"ko": "작은 쥐", "en": "Small Rat"}, "rewards": []})
	_fight(combat_id, true)


func _text() -> String:
	_combat.settle()
	return ((_combat.get_node("%CombatLog") as EventLog).get_node("%LogView") as RichTextLabel).get_parsed_text()


func test_새_싸움은_앞_싸움의_줄을_보이지_않는다() -> void:
	_fight("c1")
	_hit()
	_win("c1")
	assert_contains(_text(), "승리!", "끝난 뒤 다음 싸움까지는 남는다")
	_fight("c2")
	assert_eq(_text(), "")
	_hit()
	assert_eq(_text(), HIT_KO)


func test_앞_싸움이_다_그려지기_전에_다음_싸움이_열려도_섞이지_않는다() -> void:
	# 차례 표시가 붙잡는 동안 끝과 새 싸움, 새 싸움의 첫 줄이 줄지어 기다린다
	_fight("c1")
	_hit()
	_win("c1")
	_fight("c2")
	_event("combat.start.aggro", {"name": {"ko": "작은 쥐", "en": "Small Rat"}})
	assert_eq(_text(), "작은 쥐가 당신을 알아채고 덤벼듭니다!")


func test_재접속으로_같은_싸움에_돌아오면_남는다() -> void:
	_fight("c1")
	_hit()
	_state.reset_session()
	_fight("c1")
	_event("combat.rejoined")
	assert_eq(_text(), HIT_KO + "\n⚔️ 진행 중인 전투에 복귀했습니다.")


func test_끊긴_사이_다른_싸움이_열렸으면_비운다() -> void:
	_fight("c1")
	_hit()
	_state.reset_session()
	_fight("c2")
	_event("combat.rejoined")
	assert_eq(_text(), "⚔️ 진행 중인 전투에 복귀했습니다.")


func test_몹이나_파티원이_더_들어와도_남는다() -> void:
	_fight("c1")
	_hit()
	_fight("c1", false, ["me", "p2"], ["r1", "r2"])
	assert_eq(_text(), HIT_KO)


func test_중간에_낀_사람은_앞_싸움_없이_들어온_뒤의_줄을_본다() -> void:
	_fight("c1")
	_win("c1")
	_fight("c2", false, ["p2", "me"])
	_hit()
	_fight("c2", false, ["p2", "me"])
	assert_eq(_text(), HIT_KO)


func test_도망쳤다가_같은_싸움에_다시_들면_남는다() -> void:
	_fight("c1", false, ["p2", "me"])
	_hit()
	_fight("c1", true, ["p2"])
	_fight("c1", false, ["p2", "me"])
	assert_eq(_text(), HIT_KO)


func test_방의_기록에는_지난_싸움이_남는다() -> void:
	# 탐험 화면의 기록 창이 하는 대로 잇는다
	var room_log: EventLog = LOG_SCENE.instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(room_log)
	room_log.bind(_translator)
	_state.event_received.connect(room_log.add_event)
	_fight("c1")
	_win("c1")
	_fight("c2")
	assert_eq(_text(), "")
	assert_contains((room_log.get_node("%LogView") as RichTextLabel).get_parsed_text(), "승리!")
	room_log.free()


func test_방어가_줄인_피해는_문장_뒤에_까닭을_단다() -> void:
	_fight("c1")
	_hit({"reduced": 3})
	assert_eq(_text(), HIT_KO + " (방어로 3 줄어듦)")
	_translator.set_locale("en")
	assert_eq(_text(), "✅ Hit! 1 damage to Whitefrost! (3 blocked by defence)")


func test_줄지_않았거나_명중이_아니면_붙이지_않는다() -> void:
	for message: Dictionary in [
		{"key": "combat.hit", "params": {"damage": 4}},
		{"key": "combat.hit", "params": {"damage": 4, "reduced": 0}},
		{"key": "combat.hit", "params": {"damage": 4, "reduced": null}},
		{"key": "combat.miss", "params": {"reduced": 3}},
	]:
		assert_eq(CombatFeedback.reduced_text(message, _translator), "", str(message))
	# JSON 의 수는 float 으로 온다
	assert_eq(CombatFeedback.reduced_text({"key": "combat.critical_hit", "params": {"reduced": 4.0}}, _translator),
		"(방어로 4 줄어듦)")


func test_주운_개수의_한국어에는_x_를_쓰지_않는다() -> void:
	var params := {"name": {"ko": "생명의 정수", "en": "Essence of Life"}, "username": "넬", "count": 10}
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://resources/translations/item.json"))
	var texts: Array[String] = []
	for key: String in source:
		var ko := Protocol.as_string(Protocol.as_dict(source[key]).get("ko"))
		if ko.contains("{count}개를 획득"):
			texts.append(_translator.t(key, params))
	assert_eq(texts, ["📦 생명의 정수 10개를 획득했습니다.", "📦 넬님이 생명의 정수 10개를 획득했습니다."] as Array[String])


func test_한국어_문장은_x_와_개를_함께_쓰지_않는다() -> void:
	var doubled := RegEx.create_from_string(r"[xX×]\s*\{[^}]*\}\s*개")
	for key: String in _translator._messages:
		var ko := Protocol.as_string(Protocol.as_dict(_translator._messages[key]).get("ko"))
		assert_true(doubled.search(ko) == null, "%s: %s" % [key, ko])
