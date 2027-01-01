class_name NpcFacing
extends RefCounted

## 걸은 적이 없는 선 NPC 가 볼 쪽. 서버가 엔티티의 `facing` 을 보냈으면 그쪽이고, 없거나 모르는 값이면 방 배치로 정한다.
##
## 1. 바로 곁에 일하는 가구(계산대, 탁자, 모루 등)의 뒤에 서 있으면 그 가구 너머
## 2. 등 뒤가 막힌 쪽 가운데 앞이 가장 멀리 트인 쪽. 뒷모습이 보이는 북, 서는 등 뒤가 진짜 벽이나 방 끝일 때만 고른다
## 3. 둘레가 트였으면 얼굴이 보이는 남, 동 가운데 방 안쪽
## 4. 남, 동이 바로 막혔으면 가장 가까운 출구 쪽

const STEPS: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1)]
## 얼굴이 보이는 쪽
const FACES: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0)]
const ROWS := {
	Vector2i(0, -1): Look3DStudio.SOUTH_WEST, Vector2i(1, 0): Look3DStudio.SOUTH_EAST,
	Vector2i(-1, 0): Look3DStudio.NORTH_WEST, Vector2i(0, 1): Look3DStudio.NORTH_EAST,
}
const NAMES := {"south": Vector2i(0, -1), "east": Vector2i(1, 0), "west": Vector2i(-1, 0), "north": Vector2i(0, 1)}
const WORK: Array[String] = [
	"prop/counter", "prop/table", "prop/stall", "prop/smith_anvil", "prop/map_table", "prop/lectern",
	"prop/altar_block", "prop/cauldron", "prop/display_case",
]
const FAR := 4
const EXIT_BONUS := 1
## 앞이 이만큼은 트여야 등을 기댄 쪽으로 친다
const MIN_RUN := 2


## 그림의 줄(`Look3DStudio` 방향). data: 엔티티의 `facing`. 자리로 정한 답은 배치에 적어 두고 다시 쓴다
static func row_of(cell: Vector2i, layout: RoomLayout, data: String = "") -> int:
	if NAMES.has(data):
		return ROWS[NAMES[data]]
	if layout == null:
		return Look3DStudio.SOUTH_WEST
	if not layout.stand_rows.has(cell):
		layout.stand_rows[cell] = ROWS[step_of(cell, layout)["step"]]
	return layout.stand_rows[cell]


## {step, why}. why 는 고른 까닭(work, back, centre, exit, none)
static func step_of(cell: Vector2i, layout: RoomLayout) -> Dictionary:
	for step: Vector2i in STEPS:
		if _is_work(cell + step, step, layout) and is_open(cell + step * 2, layout):
			return {"step": step, "why": "work"}
	var best := Vector2i.ZERO
	var most := 0
	for step: Vector2i in STEPS:
		var ahead := run_of(cell, step, layout)
		var rest := is_wall(cell - step, layout) or (step in FACES and is_prop(cell - step, layout))
		if not rest or ahead["cells"] < MIN_RUN:
			continue
		var score: int = ahead["cells"] + (EXIT_BONUS if ahead["exit"] else 0)
		if score > most:
			most = score
			best = step
	if best != Vector2i.ZERO:
		return {"step": best, "why": "back"}
	var inward := -99
	for step: Vector2i in FACES:
		var gap := Vector2i(4, 4) - cell
		var toward := gap.x * step.x + gap.y * step.y
		if toward > inward and is_open(cell + step, layout):
			inward = toward
			best = step
	if best != Vector2i.ZERO:
		return {"step": best, "why": "centre"}
	var near := 99
	for value: Variant in layout.exits.values():
		var gap: Vector2i = value - cell
		var step := Vector2i(signi(gap.x), 0) if absi(gap.x) > absi(gap.y) else Vector2i(0, signi(gap.y))
		var far := absi(gap.x) + absi(gap.y)
		if step != Vector2i.ZERO and is_open(cell + step, layout) and far < near:
			near = far
			best = step
	return {"step": best, "why": "exit"} if best != Vector2i.ZERO else {"step": STEPS[0], "why": "none"}


## 벽 덩어리나 방 끝인가
static func is_wall(cell: Vector2i, layout: RoomLayout) -> bool:
	return not IsoGrid.in_bounds(cell) or layout.solid.has(cell)


## 등을 둘 만한 막는 사물인가. 불(화로, 모닥불)은 아니다
static func is_prop(cell: Vector2i, layout: RoomLayout) -> bool:
	for prop: Dictionary in layout.props:
		var sprite := Protocol.as_string(prop.get("sprite"))
		if prop.get("cell") == cell and Protocol.as_bool(prop.get("blocks")):
			return not (sprite.contains("brazier") or sprite.contains("campfire"))
	return false


static func is_open(cell: Vector2i, layout: RoomLayout) -> bool:
	return IsoGrid.in_bounds(cell) and not layout.is_blocked(cell)


static func run_of(cell: Vector2i, step: Vector2i, layout: RoomLayout) -> Dictionary:
	var cells := 0
	var exit := false
	while cells < FAR and is_open(cell + step * (cells + 1), layout):
		cells += 1
		exit = exit or not layout.exit_at(cell + step * cells).is_empty()
	return {"cells": cells, "exit": exit}


## 그 칸의 가구 뒤에 서 있는가. 가구 앞면은 그림 이름의 끝(_s 남, _e 동)이다
static func _is_work(cell: Vector2i, step: Vector2i, layout: RoomLayout) -> bool:
	for prop: Dictionary in layout.props:
		var sprite := Protocol.as_string(prop.get("sprite"))
		if prop.get("cell") != cell or not Protocol.as_bool(prop.get("blocks")) or sprite.contains("broken"):
			continue
		if not sprite.ends_with("_s" if step == STEPS[0] else "_e" if step == STEPS[1] else "_none"):
			continue
		for name: String in WORK:
			if sprite.begins_with(name):
				return true
	return false
