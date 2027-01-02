extends TestCase

## 전투 화면 그리기(spec.client.combat-ui.design 3장, 5장).
##
## 차례 띠, 명령 창의 단계별 내용, 같은 이름 A/B, 무대 배치를 본다. 남의 차례에도 그리기가
## 멈추지 않아야 한다.

const COMBAT_SCENE := preload("res://scenes/combat/combat.tscn")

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
	_state.player = {"id": "me", "display_name": "하얀서리", "stamina": 4, "max_stamina": 5}
	_combat = COMBAT_SCENE.instantiate()
	_notify_ready(_combat)
	_combat.bind(_state, _translator)


func _notify_ready(node: Node) -> void:
	for child: Node in node.get_children():
		_notify_ready(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)


func _apply(turn: String) -> void:
	_state.apply_combat_state({"combat_id": "c1", "round": 7, "current_turn": turn,
		"is_my_turn": turn == "me", "turn_order": ["me", "r1", "r2"],
		"allies": [{"id": "me", "name": {"ko": "하얀서리"}, "hp": 12, "max_hp": 15, "is_alive": true}],
		"enemies": [{"id": "r1", "name": {"ko": "작은 쥐"}, "hp": 4, "max_hp": 6, "is_alive": true},
			{"id": "r2", "name": {"ko": "작은 쥐"}, "hp": 6, "max_hp": 6, "is_alive": true}],
		"is_over": false})
	_combat.settle()


func _texts(container: Node) -> Array[String]:
	var out: Array[String] = []
	for child: Node in container.get_children():
		if child is Label:
			out.append((child as Label).text)
	return out


func test_남의_차례에도_차례_띠와_안내를_그린다() -> void:
	_apply("r2")
	var strip: CombatTurnStrip = _combat.get_node("%TurnStrip")
	assert_eq(_texts(strip), ["라운드 1"] as Array[String], "이름은 글자로 늘어놓지 않는다")
	var faces := strip.faces()
	assert_eq(faces.map(func(face: CombatFaceChip) -> String: return face.name_text()), ["하얀서리", "작은 쥐 A", "작은 쥐 B"])
	assert_eq(faces.map(func(face: CombatFaceChip) -> String: return face.mark), ["", "A", "B"], "같은 이름은 글자로 가른다")
	assert_eq(faces.map(func(face: CombatFaceChip) -> bool: return face.now), [false, false, true])
	assert_eq(faces.map(func(face: CombatFaceChip) -> bool: return face.enemy), [false, true, true])
	var commands: CombatCommands = _combat.get_node("%Commands")
	assert_eq(commands.row_count(), 1, "명령 목록 대신 차례 안내 한 줄")
	# 처음에는 시작 띠가 안내를 덮는다(2단계). 지나면 차례 안내다
	var banner: CombatBanner = _combat.get_node("%BandPanel")
	banner._process(2.0)
	assert_eq(banner.text(), "작은 쥐 B의 차례")


func test_같은_이름의_적은_A_B_로_나눈다() -> void:
	_apply("me")
	var enemies: CombatRoster = _combat.get_node("%EnemyRows")
	assert_eq(enemies.row_ids, ["r1", "r2"] as Array[String])
	var stage: CombatStage = _combat.get_node("%Stage")
	assert_true(stage.actor_position("r1") is Vector2)
	assert_true(stage.actor_position("me") is Vector2)


func test_내_차례면_명령_넷을_보이고_아이템_단계에서_하위_메뉴로_바꾼다() -> void:
	_state.inventory = {"items": [{"id": "p1", "template_id": "health_potion", "name": {"ko": "체력 물약"}, "is_usable": true}]}
	_state.inventory_changed.emit()
	_apply("me")
	var commands: CombatCommands = _combat.get_node("%Commands")
	assert_eq(commands.row_count(), 4)
	_combat._apply(_combat.flow().choose(CombatKeys.USE_ITEM))
	assert_eq(_combat.flow().stage, CombatFlow.Stage.ITEMS)
	assert_eq(commands.row_count(), 1, "아이템 한 묶음")
	assert_true(_combat.handle_escape(), "Esc 로 명령 고르기로")
	assert_eq(commands.row_count(), 4)


func test_라운드는_한_바퀴_돌면_오른다() -> void:
	_apply("me")
	_apply("r1")
	_apply("r2")
	assert_eq(_combat.current_round(), 1)
	_apply("me")
	assert_eq(_combat.current_round(), 2)


const ALLY_LOOK := {"torso": "torso_tunic", "hair": "hair_short"}


func _ally(look: Variant) -> Dictionary:
	var ally := {"id": "p2", "name": {"ko": "바람결"}, "combatant_type": "player", "hp": 9, "max_hp": 12}
	if look != null:
		ally["look"] = look
	return ally


func test_먼저_전투에_든_동료는_참가자_look_으로_그린다() -> void:
	# 동료가 방 목록에서 빠져 방 엔티티가 없다
	var entity: Dictionary = _combat._entity_of(_ally(ALLY_LOOK), false, false)
	assert_eq(entity.get("kind"), ActionRules.KIND_PLAYER)
	assert_eq(entity.get("look"), ALLY_LOOK)
	assert_false(LookLayers.of_entity(entity).is_empty(), "기본 도형이 아니라 외형으로 그린다")


func test_참가자_look_이_방_엔티티_look_보다_먼저다() -> void:
	var room := {"id": "p2", "kind": "player", "look": {"torso": "torso_robe"}, "resting": true}
	_state.entities["p2"] = room
	var entity: Dictionary = _combat._entity_of(_ally(ALLY_LOOK), false, false)
	assert_eq(entity.get("look"), ALLY_LOOK)
	assert_eq(entity.get("resting"), true, "방 엔티티의 다른 값은 그대로 쓴다")
	assert_eq(room.get("look"), {"torso": "torso_robe"}, "방 엔티티 사본은 바꾸지 않는다")


func test_참가자_gear_look_으로_투구를_그린다() -> void:
	_state.entities["p2"] = {"id": "p2", "kind": "player", "look": ALLY_LOOK, "gear_look": {"chest": "leather"}}
	var ally := _ally(ALLY_LOOK)
	ally["gear_look"] = {"head": "metal"}
	var entity: Dictionary = _combat._entity_of(ally, false, false)
	assert_eq(entity.get("gear_look"), {"head": "metal"}, "참가자 값이 먼저다")
	assert_true(Protocol.as_dict(LookLayers.of_entity(entity).get("gear")).has("head"))


func test_전투_중에_투구를_벗은_동료는_방_엔티티의_투구로_그리지_않는다() -> void:
	# 모두 벗으면 참가자에 `gear_look` 이 없고, 방 엔티티는 전투 전 모습 그대로다
	_state.entities["p2"] = {"id": "p2", "kind": "player", "look": ALLY_LOOK, "gear_look": {"head": "metal"}}
	var figure := LookLayers.of_entity(_combat._entity_of(_ally(ALLY_LOOK), false, false))
	assert_true(Protocol.as_dict(figure.get("gear")).is_empty())


func test_동료의_초상화는_참가자의_것을_쓴다() -> void:
	_state.entities["p2"] = {"id": "p2", "kind": "player", "look": ALLY_LOOK, "portrait": "f_01"}
	var ally := _ally(ALLY_LOOK)
	assert_false(Faces.face_of(_combat._entity_of(ally, false, false)).has(Faces.PORTRAIT), "내 얼굴로 되돌린 동료")
	ally["portrait"] = "m_02"
	assert_eq(Faces.face_of(_combat._entity_of(ally, false, false)), {Faces.PORTRAIT: "m_02"})


func test_전투_중에_바꾼_내_장비를_바로_그린다() -> void:
	_apply("me")
	_state.player["look"] = ALLY_LOOK
	_state.player["gear_look"] = {"chest": "metal"}
	_state.player_changed.emit()
	var stage: CombatStage = _combat.get_node("%Stage")
	var mine := stage._actors.filter(func(actor: Dictionary) -> bool: return Protocol.as_bool(actor.get("is_me")))
	assert_eq(mine.map(func(actor: Dictionary) -> Variant: return Protocol.as_dict(actor["entity"]).get("gear_look")),
		[{"chest": "metal"}])


func test_내_참가자는_player_state_의_gear_look_이다() -> void:
	_state.player = {"id": "me", "display_name": "Me", "look": ALLY_LOOK, "gear_look": {"head": "leather"}}
	var entity: Dictionary = _combat._entity_of({"id": "me"}, false, true)
	assert_eq(entity.get("gear_look"), {"head": "leather"})


func test_참가자_look_이_없으면_방_엔티티_다음_기본_도형이다() -> void:
	var room := {"id": "p2", "kind": "player", "look": ALLY_LOOK}
	_state.entities["p2"] = room
	assert_eq(_combat._entity_of(_ally(null), false, false), room, "옛 서버는 방 엔티티의 외형")
	_state.entities.erase("p2")
	var entity: Dictionary = _combat._entity_of(_ally(null), false, false)
	assert_false(entity.has("look"))
	assert_true(LookLayers.of_entity(entity).is_empty(), "둘 다 없으면 기본 도형")


func test_같은_외형은_방과_전투에서_같은_굽기_열쇠다() -> void:
	var in_combat: Dictionary = _combat._entity_of(_ally(ALLY_LOOK), false, false)
	var in_room := {"id": "p2", "kind": "player", "look": ALLY_LOOK.duplicate()}
	var spec := Look3DParts.resolve(LookLayers.of_entity(in_combat))
	assert_eq(spec.get("key"), Look3DParts.resolve(LookLayers.of_entity(in_room)).get("key"))
	assert_eq(Look3DBaker.key_of(Look3DBaker.ROOM, spec),
		Look3DBaker.key_of(Look3DBaker.ROOM, Look3DParts.resolve(LookLayers.of_entity(in_room))))
