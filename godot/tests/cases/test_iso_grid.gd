extends TestCase

## 칸 좌표와 아이소 화면 좌표의 변환(아이소 design 2절, tasks 1.6).


func test_동은_오른쪽_아래_북은_오른쪽_위다() -> void:
	var origin := IsoGrid.cell_to_local(Vector2i(4, 4))
	var east := IsoGrid.cell_to_local(Vector2i(5, 4)) - origin
	var north := IsoGrid.cell_to_local(Vector2i(4, 5)) - origin
	assert_true(east.x > 0 and east.y > 0, "동 %s" % east)
	assert_true(north.x > 0 and north.y < 0, "북 %s" % north)


func test_마름모_네_모서리_칸() -> void:
	var top := Vector2i(-1, -1)
	var bottom := Vector2i(-1, -1)
	var left := Vector2i(-1, -1)
	var right := Vector2i(-1, -1)
	var min_y := INF
	var max_y := -INF
	var min_x := INF
	var max_x := -INF
	for cy: int in range(IsoGrid.SIZE):
		for cx: int in range(IsoGrid.SIZE):
			var cell := Vector2i(cx, cy)
			var point := IsoGrid.cell_to_local(cell)
			if point.y < min_y:
				min_y = point.y
				top = cell
			if point.y > max_y:
				max_y = point.y
				bottom = cell
			if point.x < min_x:
				min_x = point.x
				left = cell
			if point.x > max_x:
				max_x = point.x
				right = cell
	assert_eq(top, Vector2i(0, 8), "위")
	assert_eq(bottom, Vector2i(8, 0), "아래")
	assert_eq(left, Vector2i(0, 0), "왼쪽")
	assert_eq(right, Vector2i(8, 8), "오른쪽")


func test_맵_칸은_DIAMOND_DOWN_축이다() -> void:
	assert_eq(IsoGrid.to_map(Vector2i(0, 8)), Vector2i(0, 0))
	assert_eq(IsoGrid.to_map(Vector2i(3, 2)), Vector2i(3, 6))
	assert_eq(IsoGrid.from_map(IsoGrid.to_map(Vector2i(7, 1))), Vector2i(7, 1))


func test_누른_점의_칸이_되돌아온다() -> void:
	var offsets: Array[Vector2] = [
		Vector2.ZERO, Vector2(20, 0), Vector2(-20, 0), Vector2(0, 10), Vector2(0, -10),
	]
	for cy: int in range(IsoGrid.SIZE):
		for cx: int in range(IsoGrid.SIZE):
			var cell := Vector2i(cx, cy)
			for offset: Vector2 in offsets:
				var point := IsoGrid.cell_to_local(cell) + offset
				assert_eq(IsoGrid.local_to_cell(point), cell, "%s + %s" % [cell, offset])


func test_격자_밖은_범위_밖_칸이다() -> void:
	var outside := IsoGrid.local_to_cell(IsoGrid.cell_to_local(Vector2i(0, 8)) + Vector2(0, -40))
	assert_false(IsoGrid.in_bounds(outside), "%s" % outside)


func test_앞쪽_칸이_나중에_그려진다() -> void:
	assert_true(IsoGrid.depth(Vector2i(0, 8)) < IsoGrid.depth(Vector2i(4, 4)))
	assert_true(IsoGrid.depth(Vector2i(4, 4)) < IsoGrid.depth(Vector2i(8, 0)))
	# 같은 화면 높이면 왼쪽부터
	assert_true(IsoGrid.depth(Vector2i(0, 0)) < IsoGrid.depth(Vector2i(8, 8)))


func test_칸_배열을_읽는다() -> void:
	assert_eq(IsoGrid.parse_cell([4, 1]), Vector2i(4, 1))
	# JSON 숫자는 float 으로 올 수 있다
	assert_eq(IsoGrid.parse_cell([4.0, 1.0]), Vector2i(4, 1))
	assert_eq(IsoGrid.parse_cell(null), null)
	assert_eq(IsoGrid.parse_cell([9, 0]), null)
	assert_eq(IsoGrid.parse_cell([-1, 0]), null)
	assert_eq(IsoGrid.parse_cell([1]), null)
	assert_eq(IsoGrid.parse_cell("4,1"), null)


func test_바닥_사각형이_모든_칸을_담는다() -> void:
	var rect := IsoGrid.floor_rect()
	for cy: int in range(IsoGrid.SIZE):
		for cx: int in range(IsoGrid.SIZE):
			for point: Vector2 in IsoGrid.diamond(Vector2i(cx, cy)):
				assert_true(rect.grow(0.01).has_point(point), "%s" % point)
