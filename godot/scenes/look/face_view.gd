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
	queue_redraw()


func face() -> Dictionary:
	return _face


## 얼굴 그림을 그리는가(시험·캡처)
func is_baked() -> bool:
	return _texture != null


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	var low := back.darkened(BACK_FADE)
	draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]),
		PackedColorArray([back, back, low, low]))
	if not _face.is_empty():
		if _face.has(Faces.NPC) or Look3DAssets.available():
			var texture := Faces.shared(get_tree()).texture_of(_face)
			if texture != null:
				_texture = texture
			if _texture != null:
				draw_texture_rect(_texture, rect, false)
		else:
			_draw_figure()
	draw_rect(rect.grow(-1.0), frame, false, 2.0)


func _draw_figure() -> void:
	var scale_by := size.y / FIGURE_BUST
	draw_set_transform(Vector2(size.x * 0.5, (FIGURE_HEIGHT + 2.0) * scale_by), 0.0, Vector2(scale_by, scale_by))
	FigurePainter.draw(self, Vector2.ZERO, _face, false, 0.0, Color.WHITE, scale_by >= 1.5)
	draw_set_transform(Vector2.ZERO)
