class_name RoomWipe
extends ColorRect

## 방을 옮길 때 가운데 칸을 덮었다 걷는 전환 효과.
##
## 사각형 한 장과 셰이더로 그린다. 칸별 진행도는 셰이더가 계산한다. 노드 수가
## 칸 수와 무관하고 웹(Compatibility)에서도 돈다.
##
## 대상 컨트롤 위에 겹친다. 컨테이너 배치에 끼지 않도록 top_level 로 두고, 효과가
## 도는 동안 매 프레임 대상의 전역 사각형을 따라간다. 입력은 가로채지 않는다.
## 효과를 껐거나 대상이 보이지 않으면(전투 화면 등) 새 방을 바로 그린다.

const SHADER := preload("res://scenes/main/room_wipe.gdshader")
## 긴 변의 칸 수 범위
const MIN_CELLS := 8
const MAX_CELLS := 12
## 칸 한 변 목표 길이(px). 긴 변 칸 수를 정한다
const CELL_TARGET := 56.0
## 칸 색. 화면 바탕색(project.godot 의 기본 지우기 색)과 같게 한다
const CLEAR_COLOR_SETTING := "rendering/environment/defaults/default_clear_color"

## 덮을 컨트롤
var target: Control = null
## 접속 설정. 효과 켜기·끄기를 읽는다. 없으면 켠 것으로 본다
var config: ClientConfig = null
var timeline := RoomWipeTimeline.new()

## 마지막으로 그린 방 id. 바뀌면 효과를 낸다
var _room_id := ""
## 응답을 기다리는 이동 요청의 seq. 거절·무응답이면 효과를 거둔다
var _move_seq := 0

var _material := ShaderMaterial.new()


func _ready() -> void:
	top_level = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	color = Color.WHITE
	_material.shader = SHADER
	_material.set_shader_parameter("tile_color",
		ProjectSettings.get_setting(CLEAR_COLOR_SETTING, Color(0.129, 0.11, 0.09)))
	material = _material
	_sync()


## 이동을 보냈다. 옛 방을 덮기 시작한다.
func cover() -> void:
	if _can_play():
		timeline.start_cover()
	_sync()


## 새 방이 왔다. 다 덮인 순간에 `apply` 로 새 방을 그리고 걷는다.
func arrive(apply: Callable) -> void:
	timeline.arrive(apply)
	if not _can_play():
		timeline.finish()
	_sync()


## 이동 요청의 seq 를 기억한다. 보내지 못했으면(0) 덮던 것을 거둔다.
func track(seq: int) -> void:
	_move_seq = seq
	if seq == 0:
		cancel()


## 요청이 응답·무응답으로 끝났다. 마지막 이동이면 덮던 것을 거둔다.
##
## 성공한 이동은 seq 응답이 없어 나중에 무응답으로 끝난다. 새 방이 온 뒤의
## 무응답이 다음 이동의 효과를 거두지 않도록 마지막 이동 seq 만 본다.
func settle(seq: int) -> void:
	if seq != 0 and seq == _move_seq:
		_move_seq = 0
		cancel()


## 방 정보가 왔다. 방 id 가 바뀌었으면 다 덮인 뒤 `apply` 로 그리고, 아니면 바로 그린다.
func show_room(room_id: String, apply: Callable) -> void:
	_move_seq = 0
	var moved := not _room_id.is_empty() and room_id != _room_id
	_room_id = room_id
	if moved:
		arrive(apply)
	else:
		apply.call()


## 이동이 거절되었거나 응답이 없다. 덮던 것을 거둔다.
func cancel() -> void:
	timeline.cancel()
	_sync()


## 남은 효과를 건너뛴다. 기다리던 새 방이 있으면 바로 그린다. 전투 배경을 뜨기 전에 부른다.
func finish() -> void:
	timeline.finish()
	_sync()


func is_active() -> bool:
	return timeline.is_active()


func _process(delta: float) -> void:
	timeline.advance(delta)
	_sync()


func _can_play() -> bool:
	if config != null and not config.room_transition:
		return false
	return target != null and is_inside_tree() and target.is_visible_in_tree()


## 진행 상태를 화면에 옮긴다. 쉬는 동안은 숨기고 처리도 멈춘다.
func _sync() -> void:
	var active := timeline.is_active()
	visible = active
	set_process(active)
	if not active or target == null:
		return

	var rect := target.get_global_rect()
	global_position = rect.position
	size = rect.size
	_material.set_shader_parameter("grid", RoomWipe.grid_for(rect.size))
	_material.set_shader_parameter("cover", timeline.cover)
	_material.set_shader_parameter("reveal", timeline.reveal)


## 칸 수. 긴 변을 MIN~MAX 칸으로 나누고 짧은 변은 칸이 정사각형에 가깝게 맞춘다.
static func grid_for(area: Vector2) -> Vector2:
	var long_side := maxf(area.x, area.y)
	var short_side := minf(area.x, area.y)
	if long_side <= 0.0:
		return Vector2(MIN_CELLS, MIN_CELLS)

	var long_cells := clampi(roundi(long_side / CELL_TARGET), MIN_CELLS, MAX_CELLS)
	var short_cells := maxi(1, roundi(short_side / (long_side / long_cells)))
	if area.x >= area.y:
		return Vector2(long_cells, short_cells)
	return Vector2(short_cells, long_cells)
