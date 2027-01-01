class_name Look3DLive
extends Node

## 만들기·바꾸기 미리보기의 실시간 3D 인물 한 명(design 5.2, tasks 4.4). 서기 동작을 틀고 돌려 볼 수 있다.
##
## 방·전투 화면은 굽기 그림이고, 실시간 3D 는 이 한 명뿐이다(웹 성능). 뷰포트는 굽기 칸과 같은 카메라·크기 비율이고
## `RESOLUTION` 배로 그려 크게 보여도 흐리지 않다. 그리는 쪽은 `texture()` 를 칸 크기(배율 1 = 72x96)로 그린다.
## 모습이 바뀌면 인물을 다시 짓고 보던 방향은 둔다.
##
## 얼굴(`Look3DLive.new(true)`)은 구운 얼굴과 같은 카메라로 모습이 바뀔 때 한 번만 그린다. 고르는 동안의 모습은
## 굽지 않아 캐시(`Look3DBakeCache`)에 쌓이지 않는다.

const RESOLUTION := 2
## 처음 보는 방향: 화면 남서(앞)
const FRONT := 135.0

var _viewport: SubViewport = null
var _character: Look3DCharacter = null
var _key := ""
var _yaw := 0.0
var _is_face := false


func _init(is_face: bool = false) -> void:
	_is_face = is_face
	if is_face:
		_viewport = Look3DStudio.make_face_viewport(Look3DBaker.cell_size(Look3DBaker.FACE))
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(_viewport)
		return
	_viewport = Look3DStudio.make_viewport(1, 1)
	_viewport.size = Look3DStudio.CELL * RESOLUTION
	# 그 텍스처가 화면에 그려질 때만 그린다(모달이 닫히거나 가려지면 멈춘다)
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_viewport)
	_yaw = Look3DStudio.yaw_of(FRONT)


## 그릴 모습(`LookLayers.figure`). 3D 로 그릴 수 없으면 거짓이고 부르는 쪽이 도형으로 그린다
func set_figure(figure: Dictionary) -> bool:
	var spec := Look3DParts.resolve(figure)
	if spec.is_empty():
		_clear()
		return false
	var key := Protocol.as_string(spec.get("key"))
	if key == _key and _character != null:
		return true
	_clear()
	_character = Look3DCharacter.build(spec, _is_face)
	if _character == null:
		return false
	_key = key
	_viewport.add_child(_character)
	if _is_face:
		_character.pose("idle", 0.0)
		Look3DStudio.stand_for_face(_character)
		_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		return true
	_character.position = Look3DStudio.cell_position(_viewport, 0, 0)
	_character.rotation.y = _yaw
	return true


func is_showing() -> bool:
	return _character != null


func texture() -> Texture2D:
	return _viewport.get_texture() if _viewport != null else null


## 돌린다(라디안, 양수면 시계 방향으로 보임)
func turn(radians: float) -> void:
	_yaw = wrapf(_yaw - radians, -PI, PI)
	if _character != null:
		_character.rotation.y = _yaw


## 앞(남서)으로 되돌린다
func face_front() -> void:
	turn(_yaw - Look3DStudio.yaw_of(FRONT))


func yaw() -> float:
	return _yaw


func _clear() -> void:
	if _character != null:
		_character.queue_free()
	_character = null
	_key = ""
