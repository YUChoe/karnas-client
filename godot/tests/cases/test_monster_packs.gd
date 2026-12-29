extends TestCase

## 몹 무리 표시(mob-lairs K1): 이름 옆 "×N", 승리 줄의 수, 바깥 소굴 몹 도형, 새 시체 그림, 드문 EoL 문구.

var _state: GameStateStore = null
var _translator: TranslatorService = null


func before_each() -> void:
	for node: Node in [_state, _translator]:
		if node != null:
			node.free()
	_state = GameStateStore.new()
	_state.player = {"id": "me"}
	_translator = TranslatorService.new()
	_translator.load_translations()
	_translator.set_locale("ko")


func after_all() -> void:
	for node: Node in [_state, _translator]:
		if node != null:
			node.free()


func _rat(id: String, extra: Dictionary = {}) -> Dictionary:
	var rat := {"id": id, "kind": "monster", "name": {"en": "Small Rat", "ko": "작은 쥐"},
		"sprite": "monster/template_small_rat", "pack_id": "p1", "is_alive": true}
	rat.merge(extra, true)
	return rat


func _room(entities: Array) -> void:
	_state.apply_room_info({"room": {"id": "r"}, "entities": entities})


func _count(id: String) -> int:
	return Protocol.as_int(Protocol.as_dict(_state.entities.get(id)).get(MonsterPacks.COUNT_KEY))


func test_우두머리에만_살아_있는_구성원_수를_단다() -> void:
	_room([_rat("a"), _rat("b", {"pack_leader": true, "pack_size": 3}), _rat("c"),
		{"id": "solo", "kind": "monster", "name": {"ko": "작은 쥐"}}])
	assert_eq([_count("a"), _count("b"), _count("c"), _count("solo")], [0, 3, 0, 0])


func test_쓰러지거나_나가거나_들어오면_다시_센다() -> void:
	_room([_rat("a"), _rat("b", {"pack_leader": true}), _rat("c")])
	_state.apply_entity_update({"entity_id": "a", "changes": {"is_alive": false}})
	assert_eq(_count("b"), 2, "쓰러진 몹은 빼고 센다")
	_state.apply_entity_enter({"entity": _rat("d")})
	assert_eq(_count("b"), 3, "들어온 구성원")
	_state.apply_entity_leave({"entity_id": "d"})
	_state.apply_entity_leave({"entity_id": "c"})
	assert_eq(_count("b"), 0, "한 마리만 남으면 붙이지 않는다")


func test_우두머리가_없으면_방_순서로_첫_구성원에_단다() -> void:
	_room([_rat("c"), _rat("b", {"pack_leader": true}), _rat("a")])
	_state.apply_entity_leave({"entity_id": "b"})
	assert_eq([_count("c"), _count("a")], [2, 0])


func test_방_이름표_목록_팝오버가_같은_이름을_쓴다() -> void:
	_room([_rat("a"), _rat("b", {"pack_leader": true})])
	var leader := Protocol.as_dict(_state.entities["b"])
	var actor := RoomActors.build(leader, Vector2i(2, 2), EntityGroups.ANIMALS, 0, _translator)
	assert_eq(actor.get("name"), "작은 쥐 ×2")
	assert_eq(TargetDetails.name_text(leader, _translator), "작은 쥐 ×2")
	var button: EntityButton = preload("res://scenes/main/entity_button.tscn").instantiate()
	button.setup(leader, _translator)
	assert_true(button.text.ends_with("작은 쥐 ×2"), button.text)
	button.free()
	var member := RoomActors.build(Protocol.as_dict(_state.entities["a"]), Vector2i(2, 3), EntityGroups.ANIMALS, 0,
		_translator)
	assert_eq(member.get("name"), "작은 쥐")


func _victory(params: Dictionary) -> String:
	_state.apply_event({"category": "combat", "message": {"key": "combat.victory", "params": params}})
	var message := Protocol.as_dict(Protocol.as_dict(_state.event_log.back()).get("message"))
	return _translator.t(Protocol.as_string(message.get("key")), Protocol.as_dict(message.get("params")))


func test_승리_줄은_쓰러뜨린_수를_말한다() -> void:
	var rat := {"en": "Small Rat", "ko": "작은 쥐"}
	var kobold := {"en": "Kobold Scavenger", "ko": "코볼드 뒤짐꾼"}
	assert_eq(_victory({"monster": rat, "rewards": []}), "🎉 승리! 작은 쥐를 처치했습니다!", "monsters 없는 서버")
	assert_eq(_victory({"monster": rat, "monsters": [rat]}), "🎉 승리! 작은 쥐를 처치했습니다!")
	assert_eq(_victory({"monster": rat, "monsters": [rat, rat, rat]}), "🎉 승리! 작은 쥐 3마리를 처치했습니다!")
	assert_eq(_victory({"monster": rat, "monsters": [rat, kobold, kobold]}), "🎉 승리! 작은 쥐 외 2마리를 처치했습니다!")
	_translator.set_locale("en")
	assert_eq(_victory({"monster": rat, "monsters": [rat, rat]}), "🎉 Victory! You defeated Small Rat ×2!")
	assert_eq(_victory({"monster": rat, "monsters": [rat, kobold]}), "🎉 Victory! You defeated Small Rat and 1 more!")


func test_바뀐_승리_키도_승리로_끝난다() -> void:
	var feedback := CombatFeedback.new()
	feedback.note_event(MonsterPacks.VICTORY_PACK, {})
	assert_eq(feedback.outcome(""), CombatFeedback.VICTORY)


func test_바깥_소굴_몹은_서로_다른_도형이다() -> void:
	var shape := func(template: String) -> String:
		return EntitySprites.shape_of({"kind": "monster", "sprite": "monster/" + template, "faction_id": "animals"})
	assert_eq(shape.call("template_kobold_scavenger_surface"), shape.call("template_kobold_scavenger"))
	var shapes: Array[String] = []
	for template: String in ["template_small_rat", "template_cave_lurker", "template_feral_dog",
			"template_wild_boar", "template_kobold_scavenger_surface"]:
		var found: String = shape.call(template)
		assert_false(shapes.has(found), "%s 가 다른 몹과 같은 도형" % template)
		shapes.append(found)
	for found: String in [EntitySprites.SHAPE_FERAL_DOG, EntitySprites.SHAPE_WILD_BOAR,
			EntitySprites.SHAPE_CAVE_LURKER]:
		assert_true(BeastPainter.has_shape(found))
		assert_true(RoomPainter.SHAPE_SIZES.has(found) and RoomPainter.SHAPE_COLOURS.has(found))


func test_새_시체는_시체_아이콘으로_바닥과_소지품에_그린다() -> void:
	for template: String in ["dead_feral_dog", "dead_kobold", "dead_wild_boar"]:
		# 서버 정의가 다른 칸(가죽 237)을 실어도 시체 아이콘이다
		var item := {"id": template, "kind": "object", "template_id": template, "sprite": "object/" + template, "icon": 237}
		assert_eq(ItemIcons.number_of_item(item), ItemIcons.CORPSE_ICON, template)
		var actor := RoomActors.build(item, Vector2i(3, 3), EntityGroups.OBJECTS, 0, null)
		assert_ne(actor.get("icon"), null, "%s 바닥 그림" % template)


func test_드문_EoL_문구가_두_언어로_있다() -> void:
	for locale: String in ["ko", "en"]:
		_translator.set_locale(locale)
		assert_true(_translator.has_key("eol.found_rare"))
		assert_ne(_translator.t("eol.found_rare"), "eol.found_rare")
