class_name NpcPoses
extends RefCounted

## NPC 자세(서버 엔티티 `pose`, posture-text 설계). 앉기·눕기·무릎 꿇기·일하기를 미리 구운 자세 그림으로 그린다.
##
## 자세 그림 한 장(`assets/npc_sheets/<그림 열쇠>@<자세>.png`)은 방 대각선 4줄(남동, 남서, 북서, 북동) x 자세 장 수다.
## 칸은 방 굽기 칸(`Look3DBaker.cell_size(ROOM)`, 108x144)의 `wide` 배 너비다(누운 몸은 칸 너비를 넘는다).
## 굽기는 `tools/npc_bake`(`PoseBaker`)가 한다. 실행 중에는 굽지 않는다.
##
## 모르는 자세, 그 그림 열쇠에 구운 자세 그림이 없는 자세, 걷는 중이면 지금처럼 선 그림이다(옛 서버·새 자세 호환).
## 가구 위 자리(`SEATS`)는 NPC 칸에 놓인 사물 그림(방향 접미사까지)으로 고른다. 없으면 바닥 자세다.

const SIT := "sit"
const LIE := "lie"
const KNEEL := "kneel"
const HONE := "hone"
const SIT_GROUND := "sit_ground"
const SLEEP_WALL := "sleep_wall"
const PRAY := "pray"
const SQUAT := "squat"
const BEAT := "beat"

## 자세 → 굽기와 그리기.
## anim: 동작 역할(`manifest.anims`), times: 장마다 동작 순간(0~1), wide: 칸 너비 배수,
## anchor: 굽기에서 발 자리로 옮기는 몸 점(`root` 그대로, `pelvis` 엉덩이, `body` 머리와 발 가운데),
## tilt: 몸을 옆 축으로 눕히는 각도(도, 음수면 등이 바닥), raise: 칸 안에서 발 자리를 올리는 높이(화면 px,
## 누운 몸이 칸 아래로 잘리지 않게), bend: 뼈 이름 → 동작 위에 더 돌릴 각도(뼈 자기 축 오일러, 도),
## straight: 바인드 자세(곧게)로 되돌릴 뼈, height: 이름표·체력 막대를 둘 높이(발 자리에서 화면 px),
## box: 누름 상자(화면 px, 아래 가운데가 발 자리)
const POSES := {
	SIT: {"anim": "rest", "times": [0.0, 0.5], "wide": 1, "anchor": "pelvis", "height": 50.0, "box": Vector2(40, 50)},
	LIE: {"anim": "idle", "times": [0.0], "wide": 2, "anchor": "body", "tilt": -90.0, "raise": 24.0, "height": 24.0,
		# 오른팔은 배 위에, 왼팔은 몸 옆에 붙인다
		"bend": {"upperarm_r": Vector3(60, 0, 0), "lowerarm_r": Vector3(60, 0, 0), "upperarm_l": Vector3(-30, 0, 0)},
		# 가장 낮은 뼈(등·뒤통수 관절)의 바닥 위 높이(m)
		"floor_y": 0.09,
		"box": Vector2(70, 26), "straight": ["thigh_l", "thigh_r", "calf_l", "calf_r", "foot_l", "foot_r"]},
	KNEEL: {"anim": "kneel", "times": [0.25, 0.5], "wide": 1, "anchor": "root", "height": 46.0, "box": Vector2(40, 46)},
	HONE: {"anim": "kneel", "times": [0.75, 0.875], "wide": 1, "anchor": "root", "height": 46.0,
		"box": Vector2(44, 46), "bend": {"spine_01": Vector3(-30, 0, 0)}},
	SIT_GROUND: {"anim": "rest", "times": [0.0, 0.5], "wide": 1, "anchor": "pelvis", "height": 36.0,
		"box": Vector2(44, 36), "floor_bone": "pelvis", "floor_y": 0.1, "raise": 14.0,
		# 땅바닥에 엉덩이를 대고 무릎을 세운다(의자 앉기에서 허벅지를 들고 종아리를 당긴다)
		"bend": {"thigh_l": Vector3(-60, 0, 0), "thigh_r": Vector3(-60, 0, 0), "calf_l": Vector3(70, 0, 0),
			"calf_r": Vector3(70, 0, 0)}},
	SLEEP_WALL: {"anim": "rest", "times": [0.0], "wide": 1, "anchor": "pelvis", "height": 38.0,
		"box": Vector2(44, 38), "floor_bone": "pelvis", "floor_y": 0.1, "raise": 10.0,
		# 다리를 뻗고 등을 뒤로 기대며 고개를 떨군다. 두 손은 품 앞에 모은다(보따리)
		"bend": {"calf_l": Vector3(-75, 0, 0), "calf_r": Vector3(-75, 0, 0), "spine_01": Vector3(-20, 0, 0),
			"lowerarm_r": Vector3(0, 0, 60), "lowerarm_l": Vector3(0, 0, -60), "Head": Vector3(35, 0, 0)}},
	PRAY: {"anim": "kneel", "times": [0.875], "wide": 1, "anchor": "root", "height": 46.0,
		"box": Vector2(40, 46),
		# 허리를 세우고 두 손을 배 앞에 모아 고개를 숙인다
		"bend": {"upperarm_r": Vector3(60, 0, -20), "upperarm_l": Vector3(60, 0, -60), "lowerarm_r": Vector3(-60, 0, 80),
			"lowerarm_l": Vector3(0, 0, 80), "spine_01": Vector3(-40, 0, 0), "Head": Vector3(20, 0, 0)}},
	SQUAT: {"anim": "crouch", "times": [0.0, 0.5], "wide": 1, "anchor": "root", "height": 44.0, "box": Vector2(40, 44)},
	BEAT: {"anim": "kneel", "times": [0.25, 0.75], "wide": 1, "anchor": "root", "height": 44.0,
		"box": Vector2(44, 44), "bend": {"spine_01": Vector3(-20, 0, 0)}},
}

## 가구 위 자리: 사물 그림(방향 접미사까지) → 자세 → {offset: 칸 가운데에서 몸 자리까지(화면 px),
## lift: 그림을 더 올릴 높이(px), row: 대각선 줄(`Look3DStudio.DIAGONALS`)}. 몸 자리가 고리·이름표·누름의 기준이다
const SEATS := {
	"prop/cot_s": {
		SIT: {"offset": Vector2(18, 6), "lift": 2.0, "row": Look3DStudio.SOUTH_EAST},
		LIE: {"offset": Vector2(0, 0), "lift": 8.0, "row": Look3DStudio.SOUTH_EAST},
	},
	"prop/straw_mat_e": {
		LIE: {"offset": Vector2(3, 4), "lift": 1.0, "row": Look3DStudio.NORTH_EAST},
	},
	"prop/long_bench_e": {
		SIT: {"offset": Vector2(10, 6), "lift": 0.0, "row": Look3DStudio.SOUTH_WEST},
	},
	# 돌 제단 동쪽 곁에 해 뜨는 쪽(동)을 보고 앉는다(제단지기)
	"prop/altar_block_s": {
		SIT_GROUND: {"offset": Vector2(34, 17), "lift": 0.0, "row": Look3DStudio.SOUTH_EAST, "floor": true},
	},
}

## 가구가 없는 바닥 자세의 대각선 줄
const FLOOR_ROW := Look3DStudio.SOUTH_WEST
## 가구 없이 바닥에 둘 때 자세마다 다른 자리. 벽에 기대어 잠들기는 북쪽 벽(화면 오른쪽 위)으로 등을 붙인다
const FLOOR := {
	SLEEP_WALL: {"offset": Vector2(14, -7), "lift": 0.0, "row": Look3DStudio.SOUTH_WEST, "floor": true},
}
## 자세 그림 줄의 화면 각도(도). 걷기 그림의 대각선(45도 간격)이 아니라 칸 축(동·남·서·북, 2:1 아이소에서 26.57도)을
## 따른다. 가구가 칸 축으로 놓이므로 누운 몸·앉은 방향이 가구와 나란해진다. 줄 순서는 `Look3DStudio.DIAGONALS` 와 같다
const ANGLES: Array[float] = [26.565, 153.435, 206.565, 333.435]


static func is_known(pose: String) -> bool:
	return POSES.has(pose)


static func spec_of(pose: String) -> Dictionary:
	return Protocol.as_dict(POSES.get(pose))


static func frame_count(pose: String) -> int:
	return maxi(1, Protocol.as_array(spec_of(pose).get("times")).size())


static func wide_of(pose: String) -> int:
	return maxi(1, Protocol.as_int(spec_of(pose).get("wide"), 1))


## 자세 그림 한 칸의 그림 크기(px, 방 굽기 해상도)
static func cell_of(pose: String) -> Vector2i:
	var cell := Look3DBaker.cell_size(Look3DBaker.ROOM)
	return Vector2i(cell.x * wide_of(pose), cell.y)


## 자세 그림 한 장의 크기(px)
static func sheet_size(pose: String) -> Vector2i:
	var cell := cell_of(pose)
	return Vector2i(cell.x * frame_count(pose), cell.y * Look3DStudio.DIAGONALS.size())


static func region_of(pose: String, row: int, frame: int) -> Rect2:
	var cell := cell_of(pose)
	return Rect2(Vector2(frame * cell.x, row * cell.y), Vector2(cell))


## 그림 열쇠의 자세 그림 경로(구운 것만). 없으면 빈 문자열
static func path_of(sprite: String, pose: String, paths: Dictionary = NpcSheetPaths.POSES) -> String:
	return Protocol.as_string(Protocol.as_dict(paths.get(sprite)).get(pose))


## 엔티티의 자세. 모르거나 그 그림 열쇠에 구운 그림이 없으면 빈 문자열(선 그림)
static func pose_of(entity: Dictionary, sprite: String, paths: Dictionary = NpcSheetPaths.POSES) -> String:
	var pose := Protocol.as_string(entity.get("pose"))
	if not is_known(pose) or path_of(sprite, pose, paths).is_empty():
		return ""
	return pose


## 가구 자리. 서버가 `seat`(방 배치 사물 id)를 보내면 그 사물, 아니면 NPC 칸에 놓인 사물이다.
## 가구에 그 자세 자리가 없으면 바닥 자리. 막는 가구(긴 의자 등)는 NPC 가 옆 칸에 서고 `seat` 로 가리킨다.
## 돌려주는 offset 은 NPC 칸 가운데에서 몸 자리까지다
static func seat_of(pose: String, cell: Vector2i, layout: RoomLayout, seat_id: String = "") -> Dictionary:
	if layout != null:
		for prop: Dictionary in layout.props:
			var matches: bool = Protocol.as_string(prop.get("id")) == seat_id if not seat_id.is_empty() else prop.get("cell") == cell
			if not matches:
				continue
			var seat := Protocol.as_dict(Protocol.as_dict(SEATS.get(Protocol.as_string(prop.get("sprite")))).get(pose)).duplicate()
			if seat.is_empty():
				break
			var at: Vector2i = prop.get("cell")
			var offset: Vector2 = seat.get("offset", Vector2.ZERO)
			seat["offset"] = offset + IsoGrid.cell_to_local(at) - IsoGrid.cell_to_local(cell)
			return seat
	if FLOOR.has(pose):
		return Protocol.as_dict(FLOOR[pose]).duplicate()
	return {"offset": Vector2.ZERO, "lift": 0.0, "row": FLOOR_ROW, "floor": true}


## 자세 그림 한 칸을 몸 자리(foot)에 그린다. 바닥 자세만 둥근 그림자를 둔다(가구 위는 가구 그림자가 있다)
static func draw(
	canvas: CanvasItem, foot: Vector2, sheet: Texture2D, pose: String, seat: Dictionary, frame: int,
	modulate: Color = Color.WHITE
) -> void:
	if Protocol.as_bool(seat.get("floor")):
		FigurePainter.draw_shadow(canvas, foot, modulate)
	var size := Vector2(Look3DSprites.SIZE.x * wide_of(pose), Look3DSprites.SIZE.y)
	var lift := Protocol.as_float(seat.get("lift"))
	var raise := Protocol.as_float(spec_of(pose).get("raise"))
	var at := foot - Vector2(size.x * 0.5, size.y - Look3DStudio.FOOT * 0.5 - raise + lift)
	var row := clampi(Protocol.as_int(seat.get("row")), 0, Look3DStudio.DIAGONALS.size() - 1)
	canvas.draw_texture_rect_region(sheet, Rect2(at, size), region_of(pose, row, frame % frame_count(pose)), modulate)


## 서기와 같은 시계로 자세 장을 고른다(장이 하나면 늘 0)
static func frame_at(pose: String, clock: float, phase: float) -> int:
	var count := frame_count(pose)
	return posmod(int(floor((clock + phase * NpcSheet.SECONDS) / NpcSheet.SECONDS * count)), count)
