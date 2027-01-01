class_name Look3DStudio
extends RefCounted

## 3D 인물을 그리는 무대(design 5.2): 투명 배경 SubViewport, 직교 카메라, 빛 하나와 주변광.
##
## 카메라는 Kenney 아이소와 같은 2:1(고도 30도, 방위 45도)이다. 그림 한 칸은 2배 크기(144x192)이고
## 키 `HEIGHT_M` 인물이 `HEIGHT_PX` 가 되도록 투영을 재서 맞춘다. 발은 칸 아래에서 `FOOT` px 위다.
## 굽기(`Look3DBaker`)와 실시간 미리보기가 함께 쓴다.

const CELL := Vector2i(144, 192)
const HEIGHT_M := 1.75
const HEIGHT_PX := 120.0
const FOOT := 20.0
const ELEVATION := 30.0
const AZIMUTH := 45.0
## 화면 대각선 4방향(칸 걸음 방향). 화면 각도(도, 0 = 오른쪽, 시계 방향): 남동 45, 남서 135, 북서 225, 북동 315
const DIAGONALS: Array[float] = [45.0, 135.0, 225.0, 315.0]
const SOUTH_EAST := 0
const SOUTH_WEST := 1
const NORTH_WEST := 2
const NORTH_EAST := 3


## 얼굴 초상(머리·어깨): 원근 카메라가 눈높이보다 조금 아래에서 본다. 카메라가 담는 높이와 그 가운데(m), 시야각(도)
const FACE_SPAN := 0.375
const FACE_CENTRE := 1.62
const FACE_FOV := 18.0
const FACE_ELEVATION := -6.0
## 얼굴이 화면 오른쪽을 보는 각(도)
const FACE_TURN := 16.0


## rows x cols 칸을 한 카메라로 덮는 무대. 뷰포트는 부르는 쪽이 트리에 넣는다.
## world 를 주면 그 세계(빛·주변광 포함)를 함께 보고 카메라만 더한다(굽기의 줄별 뷰포트)
static func make_viewport(rows: int, cols: int, world: World3D = null) -> SubViewport:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(CELL.x * cols, CELL.y * rows)
	if world != null:
		viewport.world_3d = world
	else:
		viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_DISABLED
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.near = 0.1
	camera.far = 200.0
	camera.position = back() * 60.0
	viewport.add_child(camera)
	camera.transform = camera.transform.looking_at(Vector3.ZERO, Vector3.UP)
	camera.size = _ortho_size(rows)
	viewport.set_meta("rows", rows)
	viewport.set_meta("cols", cols)
	if world != null:
		return viewport
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-50.0, AZIMUTH - 30.0, 0.0)
	light.light_energy = 1.1
	viewport.add_child(light)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.85, 0.82, 0.78)
	env.environment.ambient_light_energy = 0.55
	viewport.add_child(env)
	return viewport


## 얼굴 초상 무대. 배경은 투명하고 가장자리를 다듬는다(MSAA)
static func make_face_viewport(size: Vector2i) -> SubViewport:
	var viewport := SubViewport.new()
	viewport.size = size
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_4X
	var camera := Camera3D.new()
	camera.fov = FACE_FOV
	camera.near = 0.05
	camera.far = 10.0
	var target := Vector3(0.0, FACE_CENTRE, 0.0)
	var pitch := deg_to_rad(FACE_ELEVATION)
	camera.position = target + Vector3(0.0, sin(pitch), cos(pitch)) * (FACE_SPAN * 0.5 / tan(deg_to_rad(FACE_FOV * 0.5)))
	camera.transform = camera.transform.looking_at(target, Vector3.UP)
	viewport.add_child(camera)
	viewport.add_child(_face_light(Vector3(-35.0, -40.0, 0.0), 0.8, Color(1.0, 0.95, 0.86)))
	viewport.add_child(_face_light(Vector3(-20.0, 150.0, 0.0), 0.35, Color(0.7, 0.82, 1.0)))
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.72, 0.72, 0.8)
	env.environment.ambient_light_energy = 0.42
	viewport.add_child(env)
	return viewport


static func _face_light(degrees: Vector3, energy: float, colour: Color) -> DirectionalLight3D:
	var light := DirectionalLight3D.new()
	light.rotation_degrees = degrees
	light.light_energy = energy
	light.light_color = colour
	return light


## 세워 둔 인물의 머리가 얼굴 무대의 가운데 세로줄에 오게 한다
static func stand_for_face(character: Look3DCharacter) -> void:
	character.rotation.y = deg_to_rad(FACE_TURN)
	var skeleton := character.skeleton
	var head := (skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("Head"))).origin
	character.position -= Vector3(head.x, 0.0, head.z)


## 칸(row, col)의 발 자리에 원점이 투영되는 세계 위치
static func cell_position(viewport: SubViewport, row: int, col: int) -> Vector3:
	var rows := int(viewport.get_meta("rows", 1))
	var cols := int(viewport.get_meta("cols", 1))
	var want := Vector2((col + 0.5) * CELL.x, (row + 1) * CELL.y - FOOT)
	var centre := Vector2(cols * CELL.x, rows * CELL.y) * 0.5
	var per_px := _ortho_size(rows) / float(rows * CELL.y)
	var b := back()
	var right := Vector3.UP.cross(b).normalized()
	var up := b.cross(right).normalized()
	# 직교 투영: 화면 1px 는 카메라 평면에서 per_px m 다. 화면 아래가 +y 다
	var delta := (want - centre) * per_px
	return right * delta.x - up * delta.y


## 화면 각도(도)를 보게 하는 인물 회전(+Z 가 앞). 화면 아래 1px 는 땅에서 카메라 쪽 2px 다
static func yaw_of(screen_degrees: float) -> float:
	var angle := deg_to_rad(screen_degrees)
	var screen := Vector2(cos(angle), sin(angle))
	var b := back()
	var toward := Vector3(b.x, 0.0, b.z).normalized()
	var right := Vector3.UP.cross(b).normalized()
	var world := right * screen.x + toward * screen.y * 2.0
	return atan2(world.x, world.z)


## 화면 방향 → 가장 가까운 대각선 번호(`DIAGONALS`). 방향이 없으면 fallback
static func diagonal_of(facing: Vector2, fallback: int = SOUTH_WEST) -> int:
	if facing.length() < 0.01:
		return fallback
	return posmod(int(floor(facing.angle() / (TAU / 4.0))), 4)


static func back() -> Vector3:
	var yaw := deg_to_rad(AZIMUTH)
	var pitch := deg_to_rad(ELEVATION)
	return Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))


## 키 HEIGHT_M 가 HEIGHT_PX 로 보이는 카메라 세로 길이(m). 직교에서 세로 기둥은 cos(고도)배로 줄어 보인다
static func _ortho_size(rows: int) -> float:
	var metres_per_px := HEIGHT_M * cos(deg_to_rad(ELEVATION)) / HEIGHT_PX
	return metres_per_px * CELL.y * rows
