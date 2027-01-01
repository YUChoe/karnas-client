extends TestCase

## 선 NPC 가 볼 쪽(`NpcFacing`): 서버의 `facing` 이 먼저이고, 없거나 모르는 값이면 방 배치로 정한다.

const SOUTH := Look3DStudio.SOUTH_WEST
const EAST := Look3DStudio.SOUTH_EAST
const WEST := Look3DStudio.NORTH_WEST
const NORTH := Look3DStudio.NORTH_EAST


## 막힌 칸과 사물만 있는 방. solid: 벽 덩어리 칸, props: [그림, 칸, 막는가]
static func _layout(solid: Array = [], props: Array = []) -> RoomLayout:
	var layout := RoomLayout.new()
	for cell: Vector2i in solid:
		layout.solid[cell] = true
		layout.blocked[cell] = true
	for prop: Array in props:
		layout.props.append({"id": "p", "sprite": prop[0], "cell": prop[1], "blocks": prop[2]})
		if prop[2]:
			layout.blocked[prop[1]] = true
	return layout


func test_서버가_보낸_쪽이_먼저다() -> void:
	var layout := _layout()
	var cell := Vector2i(4, 8)
	assert_eq(NpcFacing.row_of(cell, layout), SOUTH, "자리로는 남")
	assert_eq(NpcFacing.row_of(cell, layout, "north"), NORTH)
	assert_eq(NpcFacing.row_of(cell, layout, "east"), EAST)
	assert_eq(NpcFacing.row_of(cell, layout, "south"), SOUTH)
	assert_eq(NpcFacing.row_of(cell, layout, "west"), WEST)
	assert_eq(NpcFacing.row_of(cell, layout, "up"), SOUTH, "모르는 값이면 자리로")
	assert_eq(NpcFacing.row_of(cell, null), SOUTH, "배치가 없으면 기본")


func test_방_끝과_벽은_등진다() -> void:
	assert_eq(NpcFacing.row_of(Vector2i(4, 8), _layout()), SOUTH)
	assert_eq(NpcFacing.row_of(Vector2i(0, 4), _layout()), EAST)
	assert_eq(NpcFacing.row_of(Vector2i(8, 4), _layout()), WEST)
	assert_eq(NpcFacing.row_of(Vector2i(4, 0), _layout()), NORTH)
	assert_eq(NpcFacing.row_of(Vector2i(4, 4), _layout([Vector2i(5, 4)])), WEST, "벽 덩어리도 같다")


func test_사물에는_얼굴이_보이는_쪽으로만_기댄다() -> void:
	var cell := Vector2i(4, 4)
	assert_eq(NpcFacing.row_of(cell, _layout([], [["prop/barrel_s", Vector2i(3, 4), true]])), EAST)
	assert_eq(NpcFacing.step_of(cell, _layout([], [["prop/barrel_s", Vector2i(5, 4), true]]))["why"], "centre",
		"동쪽 사물을 등지면 뒷모습이라 고르지 않는다")
	assert_eq(NpcFacing.step_of(cell, _layout([], [["prop/brazier", Vector2i(3, 4), true]]))["why"], "centre",
		"불은 등지지 않는다")


func test_일하는_가구_뒤에서는_그_너머를_본다() -> void:
	var cell := Vector2i(0, 4)
	assert_eq(NpcFacing.row_of(cell, _layout([], [["prop/counter_s", Vector2i(0, 3), true]])), SOUTH)
	assert_eq(NpcFacing.row_of(cell, _layout([], [["prop/table_broken_s", Vector2i(0, 3), true]])), EAST, "부서진 것은 아니다")
	assert_eq(NpcFacing.row_of(cell, _layout([], [["prop/counter_e", Vector2i(0, 3), true]])), EAST, "앞면이 다른 쪽")


func test_둘레가_트였으면_얼굴이_보이는_방_안쪽() -> void:
	assert_eq(NpcFacing.row_of(Vector2i(2, 4), _layout()), EAST)
	assert_eq(NpcFacing.row_of(Vector2i(4, 6), _layout()), SOUTH)


func test_남과_동이_막혔으면_가까운_출구_쪽() -> void:
	var layout := _layout([], [["prop/crate_s", Vector2i(4, 3), true], ["prop/crate_s", Vector2i(5, 4), true]])
	layout.exits = {"north": Vector2i(4, 8), "west": Vector2i(0, 5)}
	assert_eq(NpcFacing.row_of(Vector2i(4, 4), layout), NORTH)


func test_자리로_정한_답은_배치마다_한_번만_셈한다() -> void:
	var layout := _layout()
	var cell := Vector2i(4, 8)
	NpcFacing.row_of(cell, layout)
	layout.stand_rows[cell] = WEST
	assert_eq(NpcFacing.row_of(cell, layout), WEST, "적어 둔 답을 쓴다")
	assert_eq(NpcFacing.row_of(cell, _layout()), SOUTH, "다른 배치는 따로다")
