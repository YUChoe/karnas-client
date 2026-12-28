extends TestCase

## 패드 대상 고르기 규칙(게임패드 design 4절).

const ME := "me-0000"


func _candidate(id: String, cell: Vector2i, kind: String = RoomTargets.KIND_CREATURE) -> Dictionary:
	return {"id": id, "cell": cell, "kind": kind, "direction": ""}


func _exit(direction: String, cell: Vector2i) -> Dictionary:
	return {"id": RoomTargets.EXIT_PREFIX + direction, "cell": cell, "kind": RoomTargets.KIND_EXIT,
		"direction": direction}


func test_후보는_칸이_있는_엔티티와_출구와_통로다() -> void:
	var state := GameStateStore.new()
	state.player = {"id": ME, "display_name": "Dora"}
	state.entities = {
		"npc": {"id": "npc", "kind": "monster", "disposition": "friendly", "cell": [4, 5]},
		"box": {"id": "box", "kind": "object", "cell": [2, 2]},
		"ghost": {"id": "ghost", "kind": "monster"},
	}
	var layout := RoomLayout.parse(preload("res://tests/cases/test_room_layout.gd").sample())
	var ids: Array[String] = []
	for candidate: Dictionary in RoomTargets.candidates(state, layout):
		ids.append(Protocol.as_string(candidate.get("id")))
	ids.sort()
	assert_eq(ids, ["box", "exit:east", "exit:north", "exit:south", "npc", "passage"] as Array[String])
	assert_eq(RoomTargets.find(RoomTargets.candidates(state, layout), "box").get("kind"), RoomTargets.KIND_OBJECT)
	state.free()


func test_가장_가까운_엔티티를_고른다() -> void:
	var list: Array[Dictionary] = [_candidate("far", Vector2i(4, 8)), _candidate("near", Vector2i(5, 5)),
		_exit("east", Vector2i(5, 4))]
	assert_eq(RoomTargets.auto_pick(list, Vector2i(4, 4), Vector2i(0, 1)), "near", "출구는 저절로 고르지 않는다")


func test_같은_거리면_바라보는_쪽이다() -> void:
	var list: Array[Dictionary] = [_candidate("south", Vector2i(4, 3)), _candidate("north", Vector2i(4, 5))]
	assert_eq(RoomTargets.auto_pick(list, Vector2i(4, 4), Vector2i(0, 1)), "north")
	assert_eq(RoomTargets.auto_pick(list, Vector2i(4, 4), Vector2i(0, -1)), "south")


func test_같으면_생물이_물건보다_먼저다() -> void:
	var list: Array[Dictionary] = [_candidate("box", Vector2i(4, 5), RoomTargets.KIND_OBJECT),
		_candidate("rat", Vector2i(4, 5))]
	assert_eq(RoomTargets.auto_pick(list, Vector2i(4, 4), Vector2i(0, 1)), "rat")


func test_너무_멀면_저절로_고르지_않는다() -> void:
	var list: Array[Dictionary] = [_candidate("far", Vector2i(0, 8))]
	assert_eq(RoomTargets.auto_pick(list, Vector2i(6, 2), Vector2i(0, 1)), "")


func test_넘기기는_화면_시계_방향이고_출구는_끝이다() -> void:
	# 내 칸 (4,4). 화면 위는 북서 대각선 (3,5), 오른쪽은 북동 (5,5), 아래는 남동 (5,3), 왼쪽은 남서 (3,3)
	var list: Array[Dictionary] = [_candidate("left", Vector2i(3, 3)), _exit("north", Vector2i(4, 8)),
		_candidate("down", Vector2i(5, 3)), _candidate("up", Vector2i(3, 5)), _candidate("right", Vector2i(5, 5))]
	assert_eq(RoomTargets.cycle_order(list, Vector2i(4, 4)),
		["up", "right", "down", "left", "exit:north"] as Array[String])
	assert_eq(RoomTargets.cycle(list, Vector2i(4, 4), "", 1), "up", "없으면 처음")
	assert_eq(RoomTargets.cycle(list, Vector2i(4, 4), "", -1), "exit:north", "앞으로는 끝")
	assert_eq(RoomTargets.cycle(list, Vector2i(4, 4), "left", 1), "exit:north")
	assert_eq(RoomTargets.cycle(list, Vector2i(4, 4), "exit:north", 1), "up", "끝에서 처음으로")


func test_한_칸에_여럿이면_생물이_먼저다() -> void:
	var list: Array[Dictionary] = [_candidate("box", Vector2i(5, 5), RoomTargets.KIND_OBJECT),
		_candidate("rat", Vector2i(5, 5))]
	assert_eq(RoomTargets.cycle_order(list, Vector2i(4, 4)), ["rat", "box"] as Array[String])


func test_A_는_적이_아닌_생물에게_말_걸기다() -> void:
	var friendly := {"kind": "monster", "disposition": "friendly", "faction_id": "church"}
	assert_eq(RoomTargets.a_verb(friendly, ActionRules.for_monster(friendly)), ActionRules.TALK)
	var animal := {"kind": "monster", "disposition": "neutral", "faction_id": "animals"}
	assert_eq(RoomTargets.a_verb(animal, ActionRules.for_monster(animal)), ActionRules.ATTACK, "동물은 사냥감")
	var stranger := {"kind": "monster", "disposition": "neutral"}
	assert_eq(RoomTargets.a_verb(stranger, ActionRules.for_monster(stranger)), ActionRules.TALK, "세력 없는 중립 생물")
	var enemy := {"kind": "monster", "disposition": "hostile"}
	assert_eq(RoomTargets.a_verb(enemy, ActionRules.for_monster(enemy)), ActionRules.ATTACK)
	var box := {"kind": "object", "is_container": true}
	var verbs := ActionRules.for_room_object(box)
	assert_eq(RoomTargets.a_verb(box, verbs), ActionRules.default_verb(verbs))
