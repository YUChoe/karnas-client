class_name LookPreview
extends Control

## 외형 미리보기(목업 1·2). 3D 자산이 있으면 큰 인물(고르는 모습) 하나는 실시간 3D(`Look3DLive`)로 그리고
## 끌어서 돌려 본다. 나머지 인물은 방·전투 화면과 같은 굽기 그림(`Look3DSprites`)이고, 굽기 전이나 자산이 없으면
## 1단계 도형(`FigurePainter`)을 배율만 달리해 그린다.
##
## - 만들기(`compare` 거짓): 큰 인물(4배) 하나와 오른쪽 위에 얼굴.
## - 바꾸기(`compare` 참): 지금 → 바꾼 뒤. 얼굴은 각 인물 밑에 둔다.
##
## 고르는 모습의 얼굴은 바꿀 때마다 바로 그리고(`Look3DLive` 의 얼굴), 지금 모습의 얼굴은 구운 것(`Faces`)이다.
## 그린 초상화를 골랐으면 얼굴 칸에는 그 그림이 나온다.

const BIG := 4.0
const PAIR_SCALE := 2.6
## 바꾸기에서 두 인물의 가로 자리와 발 높이(칸 크기에 대한 비율)
const PAIR_LEFT := 0.27
const PAIR_RIGHT := 0.73
const PAIR_FOOT := 0.56
const CAPTION := Color(0.85, 0.8, 0.7)
const ARROW := Color("e2b04a")
## 끌기 1px 에 돌리는 각(라디안)
const TURN_PER_PX := 0.012
## 발에서 머리 위까지(배율 1)
const HEAD_TOP := 64.0
## 돌려 보기 안내 글의 폭
const TURN_WIDTH := 240.0

## 만들기의 얼굴 한 변과 오른쪽 위에서 비키는 거리
const FACE_EDGE := 150.0
const FACE_AT := Vector2(8, 40)
## 바꾸기에서 인물 발 밑 이름표 아래로 얼굴까지, 두 얼굴 사이
const PAIR_FACE_DROP := 50.0
const PAIR_FACE_GAP := 10.0

var compare := false
var before: Dictionary = {}
var after: Dictionary = {}
var captions: Dictionary = {}
var _looks := Look3DSprites.new()
var _live: Look3DLive = null
## 실시간 3D 인물을 그린 칸(끌어 돌리기). 없으면 빈 칸
var _live_rect := Rect2()
var _dragging := false
var _face := FaceView.new(FACE_EDGE)
var _face_before := FaceView.new(FACE_EDGE)
var _face_live: Look3DLive = null


func _ready() -> void:
	resized.connect(queue_redraw)
	resized.connect(_layout_faces)
	_face_before.visible = compare
	add_child(_face)
	add_child(_face_before)
	add_child(_looks)
	_looks.changed.connect(queue_redraw)
	if Look3DAssets.available():
		_live = Look3DLive.new()
		add_child(_live)
		_face_live = Look3DLive.new(true)
		add_child(_face_live)
	_layout_faces()


## portrait_*: 고른 그린 초상화의 id. 비면 외형의 얼굴
func show_figures(now: Dictionary, next: Dictionary, portrait_now: String = "", portrait_next: String = "") -> void:
	before = now
	after = next
	if _live != null:
		_live.set_figure(next)
	var live := _face_live != null and _face_live.set_figure(next)
	if not portrait_next.is_empty():
		_face.set_face({Faces.PORTRAIT: portrait_next})
	elif live:
		_face.show_texture(_face_live.texture())
	else:
		_face.set_face(next)
	_face_before.set_face(now if portrait_now.is_empty() else {Faces.PORTRAIT: portrait_now})
	queue_redraw()


func _layout_faces() -> void:
	if not compare:
		_face.position = Vector2(size.x - FACE_EDGE - FACE_AT.x, FACE_AT.y)
		return
	var top := size.y * PAIR_FOOT + PAIR_FACE_DROP
	var edge := minf(size.x * (PAIR_RIGHT - PAIR_LEFT) - PAIR_FACE_GAP, size.y - top)
	for pair: Array in [[_face_before, PAIR_LEFT], [_face, PAIR_RIGHT]]:
		var view: FaceView = pair[0]
		view.custom_minimum_size = Vector2(edge, edge)
		view.size = view.custom_minimum_size
		view.position = Vector2(size.x * float(pair[1]) - edge * 0.5, top)


## 실시간 3D 인물을 그리는가(시험·캡처)
func is_live() -> bool:
	return _live != null and _live.is_showing()


## 고르는 모습의 얼굴(시험)
func face() -> FaceView:
	return _face


## 고르는 외형의 실시간 얼굴. 3D 로 그릴 수 없으면 null
func live_face() -> Texture2D:
	return _face_live.texture() if _face_live != null and _face_live.is_showing() else null


func live() -> Look3DLive:
	return _live


func _gui_input(event: InputEvent) -> void:
	if not is_live():
		return
	if event is InputEventMouseButton:
		var button: InputEventMouseButton = event
		if button.button_index == MOUSE_BUTTON_LEFT:
			_dragging = button.pressed and _live_rect.has_point(button.position)
			if button.double_click and _live_rect.has_point(button.position):
				_live.face_front()
			accept_event()
	elif event is InputEventMouseMotion and _dragging:
		var motion: InputEventMouseMotion = event
		_live.turn(motion.relative.x * TURN_PER_PX)
		accept_event()


func _draw() -> void:
	if after.is_empty():
		return
	if compare:
		_draw_compare()
	else:
		_draw_create()


func _draw_create() -> void:
	var foot := Vector2(size.x * 0.5, size.y - 40.0)
	_figure(foot, after, minf(BIG, (size.y - 80.0) / 60.0), true)


func _draw_compare() -> void:
	var scale := minf(PAIR_SCALE, size.y * 0.5 / 60.0)
	var foot_y := size.y * PAIR_FOOT
	var left := Vector2(size.x * PAIR_LEFT, foot_y)
	var right := Vector2(size.x * PAIR_RIGHT, foot_y)
	draw_polyline(_ring(right, 21.0 * scale, 9.0 * scale), RoomPainter.SELF_RING, 3.0, true)
	_figure(left, before, scale)
	_figure(right, after, scale, true)
	var font := get_theme_default_font()
	draw_string(font, Vector2(size.x * 0.5 - 12, foot_y - 30.0 * scale), "→", HORIZONTAL_ALIGNMENT_LEFT, -1, 28, ARROW)
	_caption(Rect2(left.x - 80, foot_y + 12 * scale, 160, 18), Protocol.as_string(captions.get("before")))
	_caption(Rect2(right.x - 80, foot_y + 12 * scale, 160, 18), Protocol.as_string(captions.get("after")))


## live: 고르는 모습의 큰 인물(실시간 3D 로 그릴 수 있으면 그렇게)
func _figure(foot: Vector2, figure: Dictionary, scale: float, live: bool = false) -> void:
	draw_set_transform(foot, 0.0, Vector2(scale, scale))
	if live and is_live():
		var size_1x := Look3DSprites.SIZE
		var rect := Rect2(Vector2(-size_1x.x * 0.5, -size_1x.y + Look3DStudio.FOOT * 0.5), size_1x)
		FigurePainter.draw_shadow(self, Vector2.ZERO, Color.WHITE)
		draw_texture_rect(_live.texture(), rect, false)
		_live_rect = Rect2(foot + rect.position * scale, rect.size * scale)
		draw_set_transform(Vector2.ZERO)
		# 안내는 머리 바로 위(키 약 60 + 여유). 비교 화면의 좁은 칸에서는 옆 줄과 겹치지 않게 안으로 당긴다
		var left := minf(foot.x - TURN_WIDTH * 0.5, size.x - TURN_WIDTH)
		_caption(Rect2(left, foot.y - HEAD_TOP * scale - 22.0, TURN_WIDTH, 18), Protocol.as_string(captions.get("turn")))
		return
	else:
		# 크게 그리는 인물은 2배로 구운 전투 묶음(서기, 남서), 방 화면 크기는 방 묶음
		var set_name := Look3DBaker.COMBAT if scale >= 1.5 else Look3DBaker.ROOM
		var pose := {"set": set_name, "row": Look3DStudio.SOUTH_WEST, "role": "idle"}
		_looks.draw(self, Vector2.ZERO, figure, pose, 0.0, Color.WHITE, scale >= 1.5, scale)
	draw_set_transform(Vector2.ZERO)


func _caption(rect: Rect2, text: String) -> void:
	var font := get_theme_default_font()
	var font_size := TextSize.of(13)
	draw_string(font, Vector2(rect.position.x, rect.position.y + font_size), text,
		HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, font_size, CAPTION)


func _ring(centre: Vector2, rx: float = 21.0, ry: float = 9.0) -> PackedVector2Array:
	var points := RoomPainter.ellipse(centre, rx, ry)
	points.append(points[0])
	return points
