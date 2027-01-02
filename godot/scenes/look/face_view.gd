class_name FaceView
extends Control

## 얼굴 초상 한 칸. 그림은 `Faces` 에서 받는다. 굽는 동안에는 바탕과 테두리만 보이고 칸 크기는 그대로다.
## 3D 자산이 없으면 1단계 도형(`FigurePainter`)의 머리·어깨를 그린다.

const FRAME := Color("5c4a33")
const BACK := Color("3d4650")
## 바탕 아래쪽을 어둡게 하는 정도
const BACK_FADE := 0.55
## 도형으로 그릴 때 키(배율 1)와 머리·어깨가 보이는 높이
const FIGURE_HEIGHT := 60.0
const FIGURE_BUST := 30.0

## 테두리와 바탕의 색. 차례 띠가 편을 가릴 때 바꾼다
var frame := FRAME
var back := BACK
var _face: Dictionary = {}
## 그리는 동안 붙잡아 둔다(굽기 쪽이 오래 쓰지 않은 그림을 버려도 화면에서 사라지지 않게)
var _texture: Texture2D = null


func _init(edge: float) -> void:
	custom_minimum_size = Vector2(edge, edge)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true


func _ready() -> void:
	Faces.shared(get_tree()).changed.connect(queue_redraw)
	resized.connect(queue_redraw)


## 닫혀 있던 창이 다시 보이면 그동안 바뀐 모습으로 다시 그린다(보이지 않는 동안의 다시 그리기 요청은 버려진다)
func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and is_visible_in_tree():
		queue_redraw()


## 보일 얼굴(`Faces`). 바뀌면 앞 얼굴은 바로 지운다
func set_face(face: Dictionary) -> void:
	if face.hash() == _face.hash():
		return
	_face = face
	_texture = null
	# 그린 초상화는 큰 그림 하나를 46px 까지 줄여 쓴다
	texture_filter = (CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if face.has(Faces.PORTRAIT)
		else CanvasItem.TEXTURE_FILTER_PARENT_NODE)
	queue_redraw()


func face() -> Dictionary:
	return _face


## `Faces` 를 거치지 않고 밖에서 그리는 얼굴(만들기 화면의 실시간 얼굴)
func show_texture(texture: Texture2D) -> void:
	_face = {}
	_texture = texture
	queue_redraw()


## 얼굴 그림을 그리는가(시험·캡처)
func is_baked() -> bool:
	return _texture != null


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	var low := back.darkened(BACK_FADE)
	draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]),
		PackedColorArray([back, back, low, low]))
	if _face.has(Faces.NPC) or _face.has(Faces.PORTRAIT) or (not _face.is_empty() and Look3DAssets.available()):
		var texture := Faces.shared(get_tree()).texture_of(_face)
		if texture != null:
			_texture = texture
	elif not _face.is_empty():
		_draw_figure()
	if _texture != null and _face.has(Faces.PORTRAIT):
		draw_texture_rect_region(_texture, rect, Portraits.region(Protocol.as_string(_face[Faces.PORTRAIT]), size.x))
	elif _texture != null:
		draw_texture_rect(_texture, rect, false)
	draw_rect(rect.grow(-1.0), frame, false, 2.0)


func _draw_figure() -> void:
	var scale_by := size.y / FIGURE_BUST
	draw_set_transform(Vector2(size.x * 0.5, (FIGURE_HEIGHT + 2.0) * scale_by), 0.0, Vector2(scale_by, scale_by))
	FigurePainter.draw(self, Vector2.ZERO, _face, false, 0.0, Color.WHITE, scale_by >= 1.5)
	draw_set_transform(Vector2.ZERO)
