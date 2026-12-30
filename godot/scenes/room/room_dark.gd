class_name RoomDark
extends Control

## 방 위에 곱하는 어둠 막과, 그 위에 그려 어두워지지 않는 것(`top`). `RoomView` 의 자식이며 입력을 받지 않는다.

const SHADER := preload("res://scenes/room/room_dark.gdshader")

## 설정 "어두운 곳의 밝기"(0~2). `DarkSettings` 가 건다. 막의 색만 바꾼다
static var brightness := 0
## 이름표와 출구 표시를 그리는 자식
var top := Control.new()
var _veil := ColorRect.new()
var _material := ShaderMaterial.new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_material.shader = SHADER
	_veil.material = _material
	_veil.visible = false
	for child: Control in [_veil, top]:
		child.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(child)
		child.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## amount: 0(밝음)~1. lights: `RoomSight.lights`(로컬 좌표), xform: 로컬 → 화면
func show_lights(amount: float, lights: Array[Dictionary], xform: Transform2D) -> void:
	top.queue_redraw()
	_veil.visible = amount > 0.0
	if not _veil.visible:
		return
	var shapes: Array[Vector4] = []
	var colours: Array[Vector4] = []
	shapes.resize(RoomLight.MAX_LIGHTS)
	colours.resize(RoomLight.MAX_LIGHTS)
	for i: int in lights.size():
		var pos: Vector2 = lights[i].get("pos")
		var at := xform * (pos - Vector2(0, RoomLight.LIFT))
		var half := RoomLight.half_size(Protocol.as_float(lights[i].get("radius"))) * xform.get_scale()
		var colour: Color = lights[i].get("colour")
		shapes[i] = Vector4(at.x, at.y, half.x, half.y)
		colours[i] = Vector4(colour.r, colour.g, colour.b, 1.0) * Protocol.as_float(lights[i].get("power"))
	var dark := RoomLight.ambient(amount, brightness)
	_material.set_shader_parameter("ambient", Vector3(dark.r, dark.g, dark.b))
	_material.set_shader_parameter("count", lights.size())
	_material.set_shader_parameter("shape", shapes)
	_material.set_shader_parameter("colour", colours)
