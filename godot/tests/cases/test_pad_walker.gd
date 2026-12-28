extends TestCase

## 패드 걷기(게임패드 design 3절): 스틱 화면 방향 → 칸 걸음, 누르고 있을 때 한 칸씩, 막힘,
## 새 방에서 들어온 출구를 고르지 않기.

const N := Vector2i(0, 1)
const E := Vector2i(1, 0)
const S := Vector2i(0, -1)
const W := Vector2i(-1, 0)

var _now := 0
var _walker: PadWalker = null
var _blocked: Dictionary = {}


func before_each() -> void:
	_now = 1000
	_walker = PadWalker.new()
	_walker.now_ms = func() -> int: return _now
	_blocked = {}


func _passable(cell: Vector2i) -> bool:
	return IsoGrid.in_bounds(cell) and not _blocked.has(cell)


func _update(cell: Vector2i, steps: Array[Vector2i], ready: bool = true) -> Dictionary:
	return _walker.update(cell, steps, ready, _passable)


## 누르고 있는 동안 서버가 매번 보낸 칸으로 옮긴다고 치고 n 걸음 걷는다.
func _walk(start: Vector2i, stick: Vector2, count: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var cell := start
	var steps := PadWalker.screen_steps(stick)
	for i: int in count:
		var result := _update(cell, steps)
		if not result.has("send"):
			break
		cell = result.get("send")
		cells.append(cell)
		_now += 300
	return cells


func test_비스듬한_스틱은_칸_축_하나다() -> void:
	assert_eq(PadWalker.screen_steps(Vector2(0.894, -0.447)), [N] as Array[Vector2i], "오른쪽 위=북")
	assert_eq(PadWalker.screen_steps(Vector2(0.894, 0.447)), [E] as Array[Vector2i], "오른쪽 아래=동")
	assert_eq(PadWalker.screen_steps(Vector2(-0.894, 0.447)), [S] as Array[Vector2i], "왼쪽 아래=남")
	assert_eq(PadWalker.screen_steps(Vector2(-0.894, -0.447)), [W] as Array[Vector2i], "왼쪽 위=서")


func test_똑바른_스틱은_두_축이다() -> void:
	assert_eq(PadWalker.screen_steps(Vector2(1, 0)), [N, E] as Array[Vector2i], "오른쪽")
	assert_eq(PadWalker.screen_steps(Vector2(0, 1)), [E, S] as Array[Vector2i], "아래")
	assert_eq(PadWalker.screen_steps(Vector2(-1, 0)), [S, W] as Array[Vector2i], "왼쪽")
	assert_eq(PadWalker.screen_steps(Vector2(0, -1)), [W, N] as Array[Vector2i], "위")
	assert_eq(PadWalker.screen_steps(Vector2.ZERO), [] as Array[Vector2i], "놓음")


func test_똑바른_스틱은_화면에서_똑바로_간다() -> void:
	for stick: Vector2 in [Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1)]:
		before_each()
		var start := Vector2i(4, 4)
		var cells := _walk(start, stick, 4)
		assert_eq(cells.size(), 4, "네 걸음 %s" % stick)
		var moved := (IsoGrid.cell_to_local(cells[3]) - IsoGrid.cell_to_local(start)).normalized()
		assert_true(moved.distance_to(stick) < 0.01, "화면 방향 %s → %s" % [stick, moved])


func test_칸이_바뀔_때까지_다음_걸음을_보내지_않는다() -> void:
	var steps: Array[Vector2i] = [N]
	assert_eq(_update(Vector2i(4, 4), steps), {"send": Vector2i(4, 5)})
	_now += 100
	assert_eq(_update(Vector2i(4, 4), steps), {}, "아직 그 칸")
	_now += 200
	assert_eq(_update(Vector2i(4, 5), steps), {"send": Vector2i(4, 6)}, "옮기면 바로 다음 칸")
	assert_eq(_walker.facing, N)


func test_놓으면_보내지_않는다() -> void:
	_update(Vector2i(4, 4), [N] as Array[Vector2i])
	assert_eq(_update(Vector2i(4, 5), [] as Array[Vector2i]), {})
	assert_false(_walker.is_held())


func test_오래_그대로면_같은_걸음을_간격마다_다시_보낸다() -> void:
	var steps: Array[Vector2i] = [N]
	_update(Vector2i(4, 4), steps)
	_now += PadWalker.STALL_MS - 1
	assert_eq(_update(Vector2i(4, 4), steps), {}, "간격 전")
	_now += 1
	assert_eq(_update(Vector2i(4, 4), steps), {"send": Vector2i(4, 5)}, "응답이 늦음·지나가던 이")
	_now += 100
	assert_eq(_update(Vector2i(4, 4), steps), {}, "다시 기다린다")
	_now += PadWalker.STALL_MS
	assert_eq(_update(Vector2i(4, 4), steps), {"send": Vector2i(4, 5)}, "또 간격마다")


func test_멈춘_뒤_칸이_바뀌면_바로_이어_걷는다() -> void:
	var steps: Array[Vector2i] = [N]
	_update(Vector2i(4, 4), steps)
	_now += PadWalker.STALL_MS + 50
	_update(Vector2i(4, 4), steps)
	_now += 10
	assert_eq(_update(Vector2i(4, 5), steps), {"send": Vector2i(4, 6)})


func test_누가_서_있으면_다른_축으로_가거나_기다린다() -> void:
	var crowd := {Vector2i(4, 5): true}
	var occupied := func(cell: Vector2i) -> bool: return crowd.has(cell)
	var up := PadWalker.screen_steps(Vector2(0, -1))
	_walker.update(Vector2i(4, 4), [] as Array[Vector2i], true, _passable)
	assert_eq(_walker.update(Vector2i(4, 4), [N] as Array[Vector2i], true, _passable, occupied), {}, "기다린다")
	_now += PadWalker.STALL_MS
	crowd.clear()
	assert_eq(_walker.update(Vector2i(4, 4), [N] as Array[Vector2i], true, _passable, occupied),
		{"send": Vector2i(4, 5)}, "비면 간다")
	before_each()
	crowd[Vector2i(3, 4)] = true
	assert_eq(_walker.update(Vector2i(4, 4), up, true, _passable, occupied), {"send": Vector2i(4, 5)}, "다른 축")


func test_지도에서_막힌_칸은_되풀이하지_않는다() -> void:
	_blocked = {Vector2i(4, 5): true}
	var steps: Array[Vector2i] = [N]
	assert_eq(_update(Vector2i(4, 4), steps), {"refuse": Vector2i(4, 5)})
	_now += PadWalker.STALL_MS * 3
	assert_eq(_update(Vector2i(4, 4), steps), {}, "간격이 지나도 조용히")


func test_한_축이_막히면_다른_축으로_간다() -> void:
	_blocked[Vector2i(4, 5)] = true
	assert_eq(_update(Vector2i(4, 4), PadWalker.screen_steps(Vector2(0, -1))), {"send": Vector2i(3, 4)},
		"위: 북이 막혀 서")
	_blocked = {Vector2i(3, 4): true}
	before_each()
	_blocked = {Vector2i(3, 4): true}
	assert_eq(_update(Vector2i(4, 4), PadWalker.screen_steps(Vector2(0, -1))), {"send": Vector2i(4, 5)},
		"위: 서가 막혀 북")


func test_둘_다_막히면_한_번_표시하고_선다() -> void:
	_blocked = {Vector2i(4, 5): true}
	var steps: Array[Vector2i] = [N]
	assert_eq(_update(Vector2i(4, 4), steps), {"refuse": Vector2i(4, 5)})
	assert_eq(_update(Vector2i(4, 4), steps), {}, "두 번째는 조용히")


func test_준비가_안_되면_보내지_않는다() -> void:
	assert_eq(_update(Vector2i(4, 4), [N] as Array[Vector2i], false), {}, "전환 효과 중")
	assert_eq(_walker.update(null, [N] as Array[Vector2i], true, _passable), {}, "내 칸 모름")
	assert_eq(_update(Vector2i(4, 4), [N] as Array[Vector2i]), {"send": Vector2i(4, 5)}, "준비되면 바로")


func test_출구_칸으로_걸어_나간다() -> void:
	# 출구 칸도 걸을 수 있는 칸이다. 키보드와 같이 그 칸으로 보낸다
	assert_eq(_update(Vector2i(4, 7), [N] as Array[Vector2i]), {"send": Vector2i(4, 8)})


func test_새_방에서_번갈아_걷기가_들어온_출구를_고르지_않는다() -> void:
	var layout := RoomLayout.parse(preload("res://tests/cases/test_room_layout.gd").sample())
	# 남쪽 출구 (4,0) 바로 위에 들어왔다. 왼쪽(남·서)을 밀고 있다
	_walker.entered_room(Vector2i(4, 1), layout)
	var steps := PadWalker.screen_steps(Vector2(-1, 0))
	assert_eq(_update(Vector2i(4, 1), steps), {"send": Vector2i(3, 1)}, "남(출구) 대신 서")
	assert_eq(_update(Vector2i(3, 1), steps), {"send": Vector2i(3, 0)}, "출구가 아닌 남쪽 칸은 간다")


func test_새_방에서도_비스듬히_민_출구는_막지_않는다() -> void:
	var layout := RoomLayout.parse(preload("res://tests/cases/test_room_layout.gd").sample())
	_walker.entered_room(Vector2i(4, 1), layout)
	assert_eq(_update(Vector2i(4, 1), [S] as Array[Vector2i]), {"send": Vector2i(4, 0)})


func test_놓았다_다시_밀면_피하던_출구도_간다() -> void:
	var layout := RoomLayout.parse(preload("res://tests/cases/test_room_layout.gd").sample())
	_walker.entered_room(Vector2i(4, 1), layout)
	_update(Vector2i(4, 1), [] as Array[Vector2i])
	var steps := PadWalker.screen_steps(Vector2(-1, 0))
	assert_eq(_update(Vector2i(4, 1), steps), {"send": Vector2i(4, 0)})
