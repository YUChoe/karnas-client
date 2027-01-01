extends TestCase

## 3D 외형의 방·전투 장면 고르기: 걸음 방향(`WalkAnimator.facing_of`), 방 장면(`RoomActors.pose_of`),
## 전투 동작(`CombatStage.motion_of`·`pose_of`).


## 뒤 시험(방·전투·외형 화면)이 3D 자산 없이 도는 것을 보게 자산 목록을 비운다(CI 와 같다)
func before_each() -> void:
	Look3DAssets.use_manifest({})


func test_걸음_방향은_마지막_걸음이고_멈춰도_남는다() -> void:
	var walks := WalkAnimator.new()
	assert_eq(walks.facing_of("a"), Vector2.ZERO, "걸은 적이 없으면 기본")
	walks.start("a", IsoGrid.cell_to_local(Vector2i(2, 2)), Vector2i(3, 2), 0.3)
	var facing := walks.facing_of("a")
	assert_eq(facing, IsoGrid.cell_to_local(Vector2i(3, 2)) - IsoGrid.cell_to_local(Vector2i(2, 2)))
	walks.advance(1.0)
	assert_true(not walks.is_walking("a"))
	assert_eq(walks.facing_of("a"), facing, "멈춘 뒤에도 그 방향")
	walks.stop()
	assert_eq(walks.facing_of("a"), facing, "같은 방을 다시 받아도 그 방향")
	walks.clear()
	assert_eq(walks.facing_of("a"), Vector2.ZERO, "방이 바뀌면 기본")


func test_방_장면은_걷기_쉬기_서기() -> void:
	var walks := WalkAnimator.new()
	var actor := {"id": "a", "resting": false}
	assert_eq(RoomActors.pose_of(actor, walks)["role"], "idle")
	assert_eq(RoomActors.pose_of(actor, walks)["row"], Look3DStudio.SOUTH_WEST, "처음은 남서")
	assert_eq(RoomActors.pose_of({"id": "a", "resting": true}, walks)["role"], "rest")
	walks.start("a", IsoGrid.cell_to_local(Vector2i(2, 2)), Vector2i(2, 1), 0.3)
	var pose := RoomActors.pose_of(actor, walks)
	assert_eq(pose["role"], "walk")
	assert_eq(pose["set"], Look3DBaker.ROOM)
	assert_eq(pose["row"], Look3DStudio.diagonal_of(walks.facing_of("a")))


func test_칸_걸음은_늘_화면_대각선() -> void:
	var walks := WalkAnimator.new()
	var seen: Dictionary = {}
	for step: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		walks.start("a", IsoGrid.cell_to_local(Vector2i(3, 3)), Vector2i(3, 3) + step, 0.3)
		seen[Look3DStudio.diagonal_of(walks.facing_of("a"))] = true
	assert_eq(seen.size(), 4, "네 걸음이 네 대각선으로 갈린다")


func test_전투_이벤트의_동작() -> void:
	var ids := {"actor_id": "p1", "target_id": "m1"}
	assert_eq(CombatStage.motion_of("combat.attack_swing", ids), {"id": "p1", "role": "attack"})
	assert_eq(CombatStage.motion_of("combat.hit", ids), {"id": "m1", "role": "hit"})
	assert_eq(CombatStage.motion_of("combat.critical_hit", ids), {"id": "m1", "role": "hit"})
	assert_eq(CombatStage.motion_of("combat.death", ids), {"id": "m1", "role": "death"})
	assert_eq(CombatStage.motion_of("combat.miss", ids), {})
	assert_eq(CombatStage.motion_of("combat.hit", {}), {}, "id 가 없으면 동작 없음")


func test_전투_장면() -> void:
	var ally := {"id": "p1", "alive": true, "enemy": false}
	var enemy := {"id": "p2", "alive": true, "enemy": true}
	assert_eq(CombatStage.pose_of(ally, {}, 10.0)["row"], Look3DStudio.SOUTH_WEST)
	assert_eq(CombatStage.pose_of(enemy, {}, 10.0)["row"], Look3DStudio.SOUTH_EAST)
	assert_eq(CombatStage.pose_of(ally, {}, 10.0)["role"], "idle")
	var attack := {"role": "attack", "at": 10.0}
	assert_eq(CombatStage.pose_of(ally, attack, 10.2)["role"], "attack")
	assert_eq(CombatStage.pose_of(ally, attack, 10.2)["set"], Look3DBaker.COMBAT)
	assert_eq(CombatStage.pose_of(ally, attack, 12.0)["role"], "idle", "동작이 끝나면 서기")
	var fallen := {"id": "p1", "alive": false, "enemy": false}
	var pose := CombatStage.pose_of(fallen, {}, 10.0)
	assert_eq(pose["role"], "death")
	assert_eq(Look3DSprites.column_of(Look3DBaker.COMBAT, "death", pose["time"], 0.0),
		Look3DBaker.columns_of(Look3DBaker.COMBAT, "death").x + 3, "쓰러짐 마지막 장(양옆 빈 칸)")


func test_이름표는_3D_인물_키_위에() -> void:
	var actor := {"id": "a", "shape": "person", "figure": LookLayers.figure({})}
	var looks := Look3DSprites.new()
	looks.enabled = true
	assert_eq(RoomActors.height_of(actor, looks), Look3DSprites.HEIGHT)
	looks.enabled = false
	assert_eq(RoomActors.height_of(actor, looks), RoomPainter.actor_size("person").y, "3D 를 안 쓰면 도형 키")
	assert_eq(RoomActors.height_of({"shape": "person"}, null), RoomPainter.actor_size("person").y, "외형 없는 엔티티")
	looks.free()
