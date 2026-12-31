class_name LookPortrait
extends Control

## 내 외형 초상(owner item 137). 상태 화면은 머리·어깨(`bust`), 장비 판은 온몸을 그린다.
##
## 굽기 그림의 초상 한 장(`Look3DBaker.PORTRAIT`: 정면과 남서 사이, 서기, 칸 288x384)을 쓰고, 굽기 전이나
## 3D 자산이 없으면 1단계 도형(`FigurePainter`)을 같은 자리에 그린다. 모습(외형·장비 가림·색조)이 바뀌면 열쇠가
## 바뀌어 다시 굽고, 같은 모습이면 굽기 캐시(`user://`)를 다시 쓴다.

## 초상 칸 안에서 인물이 차지하는 곳(픽셀, 칸 288x384, 발은 아래에서 40, 키 240). 앞으로 내디딘 오른발은
## 그 아래로 32 더 내려간다(아래에서 8). 온몸은 장비 판의 초상 자리(160x296)와 같은 크기라 늘이지 않고 그린다
const FULL_REGION := Rect2(64, 82, 160, 296)
const BUST_REGION := Rect2(84, 86, 120, 120)
## 도형으로 그릴 때 키(배율 1)와 머리·어깨가 보이는 높이
const FIGURE_HEIGHT := 60.0
const FIGURE_BUST := 30.0

## 참이면 머리·어깨만
var bust := false
var _figure: Dictionary = {}
var _looks := Look3DSprites.new()
## 그리는 동안 텍스처를 붙잡아 둔다(굽기 쪽이 오래 쓰지 않은 묶음을 버려도 화면에서 사라지지 않게).
## 굽기 쪽이 뷰포트 텍스처를 그림 텍스처로 바꾸면 `sheet_ready` 로 다시 그려 새 것을 받는다
var _texture: Texture2D = null


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_looks)
	_looks.baker.sheet_ready.connect(func(_key: String) -> void: queue_redraw())
	resized.connect(queue_redraw)


## 닫혀 있던 모달(소지품·상태)이 다시 보이면 그 동안 바뀐 모습으로 다시 그린다
## (보이지 않는 동안의 다시 그리기 요청은 버려진다)
func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and is_visible_in_tree():
		queue_redraw()


## 그릴 모습(`LookLayers.figure`). 비면 아무것도 그리지 않는다
func set_figure(figure: Dictionary) -> void:
	if figure.hash() == _figure.hash():
		return
	_figure = figure
	_texture = null
	queue_redraw()


## 3D 초상을 그리는가(시험·캡처)
func is_baked() -> bool:
	return _texture != null


func _draw() -> void:
	if _figure.is_empty():
		return
	var texture := _looks.portrait_of(_figure) if is_inside_tree() else null
	if texture != null:
		_texture = texture
	if _texture != null:
		var region := BUST_REGION if bust else FULL_REGION
		draw_texture_rect_region(_texture, _fit(region.size), region)
		return
	# 도형: 온몸은 칸 높이에 맞추고, 머리·어깨는 위쪽 FIGURE_BUST 만큼을 칸 높이에 맞춘다
	var shown := FIGURE_BUST if bust else FIGURE_HEIGHT + 4.0
	var scale := size.y / shown
	var foot := Vector2(size.x * 0.5, (FIGURE_HEIGHT + 2.0) * scale if bust else size.y - 2.0 * scale)
	draw_set_transform(foot, 0.0, Vector2(scale, scale))
	FigurePainter.draw(self, Vector2.ZERO, _figure, false, 0.0, Color.WHITE, scale >= 1.5)
	draw_set_transform(Vector2.ZERO)


## 비율을 지키며 칸 안 가운데 아래에 맞춘 자리
func _fit(source: Vector2) -> Rect2:
	var scale := minf(size.x / source.x, size.y / source.y)
	var shown := source * scale
	return Rect2(Vector2((size.x - shown.x) * 0.5, size.y - shown.y), shown)
