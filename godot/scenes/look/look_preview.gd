class_name LookPreview
extends Control

## 외형 미리보기(목업 1·2). 3D 자산이 있으면 큰 인물(고르는 모습) 하나는 실시간 3D(`Look3DLive`)로 그리고
## 끌어서 돌려 본다. 나머지 인물은 방·전투 화면과 같은 굽기 그림(`Look3DSprites`)이고, 굽기 전이나 자산이 없으면
## 1단계 도형(`FigurePainter`)을 배율만 달리해 그린다.
##
## - 만들기(`compare` 거짓): 위에 큰 인물(4배), 아래에 방 화면(1배)과 전투 화면(2배)
##   크기 비교. 둘 다 다른 플레이어 예시 하나를 곁에 세운다.
## - 바꾸기(`compare` 참): 지금 → 바꾼 뒤(2배), 아래에 둘의 방 화면(1배).

const BIG := 4.0
const COMBAT := 2.0
const PANEL := Color(0, 0, 0, 0.28)
const PANEL_LINE := Color(0.48, 0.38, 0.2, 0.6)
const CAPTION := Color(0.85, 0.8, 0.7)
const ARROW := Color("e2b04a")
## 끌기 1px 에 돌리는 각(라디안)
const TURN_PER_PX := 0.012
## 발에서 머리 위까지(배율 1)
const HEAD_TOP := 64.0
## 크기 비교에 곁들이는 다른 플레이어
const EXAMPLE := {
	"body": "body_2", "hair": "hair_bun", "beard": "beard_none", "torso": "torso_laced", "arms": "arms_long",
	"hands": "hands_bare", "legs": "legs_long_skirt", "feet": "feet_shoes", "skin": "skin_3", "hair_c": "hc_black",
	"torso_c": "cl_navy", "legs_c": "cl_linen", "feet_c": "fc_black",
}

var compare := false
var before: Dictionary = {}
var after: Dictionary = {}
var captions: Dictionary = {}
var _example: Dictionary = {}
var _looks := Look3DSprites.new()
var _live: Look3DLive = null
## 실시간 3D 인물을 그린 칸(끌어 돌리기). 없으면 빈 칸
var _live_rect := Rect2()
var _dragging := false


func _ready() -> void:
	resized.connect(queue_redraw)
	_example = LookLayers.figure(EXAMPLE)
	add_child(_looks)
	_looks.changed.connect(queue_redraw)
	if Look3DAssets.available():
		_live = Look3DLive.new()
		add_child(_live)


func show_figures(now: Dictionary, next: Dictionary) -> void:
	before = now
	after = next
	if _live != null:
		_live.set_figure(next)
	queue_redraw()


## 실시간 3D 인물을 그리는가(시험·캡처)
func is_live() -> bool:
	return _live != null and _live.is_showing()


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
	var box_h := minf(150.0, size.y * 0.34)
	var big_foot := Vector2(size.x * 0.5, size.y - box_h - 40.0)
	_figure(big_foot, after, minf(BIG, (size.y - box_h - 60.0) / 60.0), true)
	var gap := 10.0
	var room := Rect2(0, size.y - box_h, size.x * 0.4 - gap * 0.5, box_h)
	var combat := Rect2(room.end.x + gap, room.position.y, size.x - room.size.x - gap, box_h)
	for rect: Rect2 in [room, combat]:
		draw_rect(rect, PANEL)
		draw_rect(rect, PANEL_LINE, false, 1.0)
	var room_foot := Vector2(room.get_center().x, room.end.y - 34.0)
	draw_polyline(_ring(room_foot + Vector2(-22, 0)), RoomPainter.SELF_RING, 2.0, true)
	draw_polyline(_ring(room_foot + Vector2(22, 0)), RoomActors.PLAYER_RING, 2.0, true)
	_figure(room_foot + Vector2(-22, 0), after, 1.0)
	_figure(room_foot + Vector2(22, 0), _example, 1.0)
	var combat_foot := Vector2(combat.get_center().x, combat.end.y - 30.0)
	var combat_scale := minf(COMBAT, (box_h - 34.0) / 60.0)
	_figure(combat_foot + Vector2(-40, 0), after, combat_scale)
	_figure(combat_foot + Vector2(40, 0), _example, combat_scale)
	_caption(Rect2(room.position.x, room.end.y - 20.0, room.size.x, 18), Protocol.as_string(captions.get("room")))
	_caption(Rect2(combat.position.x, combat.end.y - 20.0, combat.size.x, 18), Protocol.as_string(captions.get("combat")))


func _draw_compare() -> void:
	var scale := minf(COMBAT * 1.3, size.y * 0.5 / 60.0)
	var foot_y := size.y * 0.56
	var left := Vector2(size.x * 0.27, foot_y)
	var right := Vector2(size.x * 0.73, foot_y)
	draw_polyline(_ring(right, 21.0 * scale, 9.0 * scale), RoomPainter.SELF_RING, 3.0, true)
	_figure(left, before, scale)
	_figure(right, after, scale, true)
	var font := get_theme_default_font()
	draw_string(font, Vector2(size.x * 0.5 - 12, foot_y - 30.0 * scale), "→", HORIZONTAL_ALIGNMENT_LEFT, -1, 28, ARROW)
	_caption(Rect2(left.x - 80, foot_y + 12 * scale, 160, 18), Protocol.as_string(captions.get("before")))
	_caption(Rect2(right.x - 80, foot_y + 12 * scale, 160, 18), Protocol.as_string(captions.get("after")))
	var small_y := size.y - 30.0
	_figure(Vector2(size.x * 0.5 - 24, small_y), before, 1.0)
	_figure(Vector2(size.x * 0.5 + 24, small_y), after, 1.0)
	_caption(Rect2(0, small_y + 6.0, size.x, 18), Protocol.as_string(captions.get("small")))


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
		# 안내는 머리 바로 위(키 약 60 + 여유)
		_caption(Rect2(foot.x - 160.0, foot.y - HEAD_TOP * scale - 22.0, 320.0, 18), Protocol.as_string(captions.get("turn")))
		return
	else:
		# 크게 그리는 인물은 2배로 구운 전투 묶음(서기, 남서), 방 화면 크기는 방 묶음
		var set_name := Look3DBaker.COMBAT if scale >= 1.5 else Look3DBaker.ROOM
		var pose := {"set": set_name, "row": Look3DStudio.SOUTH_WEST, "role": "idle"}
		_looks.draw(self, Vector2.ZERO, figure, pose, 0.0, Color.WHITE, scale >= 1.5, scale)
	draw_set_transform(Vector2.ZERO)


func _caption(rect: Rect2, text: String) -> void:
	var font := get_theme_default_font()
	var font_size := get_theme_font_size("font_size", "Label") - 2
	draw_string(font, Vector2(rect.position.x, rect.position.y + font_size), text,
		HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, font_size, CAPTION)


func _ring(centre: Vector2, rx: float = 21.0, ry: float = 9.0) -> PackedVector2Array:
	var points := RoomPainter.ellipse(centre, rx, ry)
	points.append(points[0])
	return points
