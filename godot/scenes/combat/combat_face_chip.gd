class_name CombatFaceChip
extends Control

## 차례 띠의 참가자 한 칸: 얼굴(`Faces`)과 그 밑의 HP 막대. 얼굴이 없는 참가자(짐승, 고블린 등)는 방·전투와 같은
## 도형을 칸에 맞춰 그린다. 편은 바탕과 안쪽 테두리의 색으로, 지금 차례는 바깥의 금색 테두리로 가린다.
## 같은 이름이 여럿이면 이름 끝의 글자(`CombatRounds.suffixed` 의 A, B)를 칸 구석에 붙인다.
## 이름은 마우스를 올리거나 손가락으로 누르는 동안 칸 밑에 보인다.

const FACE := 46.0
## 지금 차례 테두리가 들어갈 둘레. 차례가 옮겨 가도 칸 크기가 바뀌지 않는다
const RIM := 3.0
const BAR := 5.0
const NOW := Color("f2c14e")
const ENEMY_FRAME := Color("d0584a")
const ENEMY_BACK := Color("7d4a41")
const ALLY_FRAME := Color("6f9fc4")
const ALLY_BACK := Color("547390")
const HP := Color("b5382f")
const BAR_BACK := Color("17130f")
const TEXT := Color("fff3cf")
const INK := Color(0.08, 0.066, 0.05, 0.94)
const FALLEN := Color(1, 1, 1, 0.45)
## 도형을 칸에 맞출 때 도형 크기에 두는 여유
const SHAPE_ROOM := 1.3

var id := ""
var enemy := false
var now := false
var alive := true
var hp_ratio := 1.0
## 같은 이름을 가르는 글자. 하나뿐이면 비운다
var mark := ""
var _entity: Dictionary = {}
var _face := FaceView.new(FACE)
## 도형을 칸 안에서 자르는 자리(긴 꼬리와 볏)
var _shape := Control.new()
var _name := Label.new()


func _init() -> void:
	custom_minimum_size = Vector2(FACE + RIM * 2.0, FACE + RIM * 2.0 + BAR)
	mouse_filter = Control.MOUSE_FILTER_PASS
	_face.position = Vector2(RIM, RIM)
	_face.size = Vector2(FACE, FACE)
	_face.show_behind_parent = true
	add_child(_face)
	_shape.position = _face.position
	_shape.size = _face.size
	_shape.clip_contents = true
	_shape.show_behind_parent = true
	_shape.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shape.draw.connect(_draw_shape)
	add_child(_shape)
	_name.visible = false
	_name.z_index = 2
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name.add_theme_color_override("font_color", TEXT)
	var style := StyleBoxFlat.new()
	style.bg_color = INK
	style.border_color = FaceView.FRAME
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 2
	style.content_margin_bottom = 2
	_name.add_theme_stylebox_override("normal", style)
	add_child(_name)
	mouse_entered.connect(_show_name.bind(true))
	mouse_exited.connect(_show_name.bind(false))


## `actor` 는 무대에 넘기는 참가자(`CombatStage.show_actors`), `combatant` 는 서버의 참가자다
func show_actor(actor: Dictionary, combatant: Dictionary, is_now: bool, translator: TranslatorService) -> void:
	enemy = Protocol.as_bool(actor.get("enemy"))
	alive = Protocol.as_bool(actor.get("alive"), true)
	now = is_now
	hp_ratio = clampf(Protocol.as_float(combatant.get("hp")) / maxf(1.0, Protocol.as_float(combatant.get("max_hp"), 1.0)), 0.0, 1.0)
	_entity = Protocol.as_dict(actor.get("entity"))
	_name.text = Protocol.as_string(actor.get("name"))
	mark = _name.text.trim_prefix(translator.pick(combatant.get("name"))).strip_edges()
	var face := Faces.face_of(_entity)
	_face.back = ENEMY_BACK if enemy else ALLY_BACK
	_face.frame = ENEMY_FRAME if enemy else ALLY_FRAME
	_face.set_face(face)
	_face.modulate = Color.WHITE if alive else FALLEN
	_face.queue_redraw()
	_shape.visible = face.is_empty()
	_shape.modulate = _face.modulate
	_shape.queue_redraw()
	queue_redraw()


func name_text() -> String:
	return _name.text


func is_name_shown() -> bool:
	return _name.visible


func _show_name(shown: bool) -> void:
	_name.visible = shown
	if not shown:
		return
	_name.reset_size()
	# 화면 왼쪽 끝을 넘지 않게 칸 가운데에 맞춘다
	var left := (size.x - _name.size.x) * 0.5
	_name.position = Vector2(maxf(left, -global_position.x), size.y + 2.0)


func _draw() -> void:
	var box := Rect2(RIM, RIM, FACE, FACE)
	if now:
		draw_rect(Rect2(Vector2.ZERO, size).grow(-RIM * 0.5), NOW, false, RIM)
	var bar := Rect2(RIM, RIM + FACE, FACE, BAR)
	draw_rect(bar, BAR_BACK)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * hp_ratio, bar.size.y)), HP)
	if not mark.is_empty():
		var tag := Rect2(box.end - Vector2(16, 18), Vector2(16, 18))
		draw_rect(tag, INK)
		draw_string(get_theme_default_font(), tag.position + Vector2(0, 14), mark, HORIZONTAL_ALIGNMENT_CENTER,
			tag.size.x, 13, TEXT)


func _draw_shape() -> void:
	var kind := EntitySprites.shape_of(_entity)
	var tall := RoomPainter.actor_size(kind) * SHAPE_ROOM
	var fit := FACE / maxf(tall.x, tall.y)
	_shape.draw_set_transform(Vector2(FACE * 0.5, FACE - 5.0), 0.0, Vector2(fit, fit))
	RoomPainter.draw_actor(_shape, Vector2.ZERO, RoomPainter.zone_colour(EntityGroups.zone_of(_entity), false), false, 0.0,
		null, Color.WHITE, kind, EntitySprites.is_armed(_entity))
	# 도형이 테두리를 덮지 않게 다시 긋는다
	_shape.draw_set_transform(Vector2.ZERO)
	_shape.draw_rect(Rect2(Vector2.ZERO, _shape.size).grow(-1.0), _face.frame, false, 2.0)
