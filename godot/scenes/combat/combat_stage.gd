class_name CombatStage
extends Control

## 전투 무대(spec.client.combat-ui.design 3장, owner item 133 D1·D5).
##
## 흐린 방 배경 위에 적은 왼쪽, 우리 편은 오른쪽에 세운다. 열(전열/후열)은 없다. 그림은
## 방 화면과 같다(스프라이트 그림이 있으면 그 그림, 없으면 `RoomPainter.draw_actor` 의 절차
## 도형)이고 `SCALE` 배로 그린다. 대상 고르기 중에는 대상 발밑에 고리와 삼각 커서를 그린다.
##
## 클릭과 올림은 신호로만 알린다. 대상이 되는지는 `CombatFlow` 가 정한다(D2).

signal actor_pressed(combatant_id: String)
signal actor_hovered(combatant_id: String)
signal back_requested()

const SCALE := 2.0
## 접힌 기록 창의 자리(Stage 아래 가운데 기준 왼쪽·위·오른쪽·아래)
const LOG_COLLAPSED := Vector4(-250, -150, 250, -8)
## 편마다 발 위치의 가로 비율. 같은 편 안에서는 아래로 갈수록 바깥으로 조금씩 비킨다
const ENEMY_X := 0.24
const ALLY_X := 0.74
const SLANT := 48.0
const TOP := 0.5
const BOTTOM := 0.78
## 누를 수 있는 범위(발 기준, 배율 적용 전)
const HIT_SIZE := Vector2(44, 56)
const BACKDROP_TINT := Color(0.5, 0.48, 0.45)
const FALLBACK_TOP := Color("1d1914")
const FALLBACK_BOTTOM := Color("2b241d")
const CURSOR := Color("f2c14e")
const TARGET_RING := Color("fff176")
const TURN_RING := Color(0.95, 0.76, 0.3, 0.6)
const FALLEN_TINT := Color(1, 1, 1, 0.4)
const LABEL_COLOUR := Color("f2e9a0")
const LABEL_SIZE := 15
## 떠오르는 숫자·글자(design 6장): 머리 위에서 `POP_RISE` 만큼 `POP_SECONDS` 동안 오르며 옅어진다
const POP_SECONDS := 1.1
const POP_RISE := 36.0
const POP_SIZE := 26
const POP_BIG_SIZE := 38

var _backdrop: Texture2D = null
## [{"id", "foot", "entity", "name", "alive", "is_me", "enemy"}]
var _actors: Array[Dictionary] = []
var _cursor_id := ""
var _targets: Array[String] = []
var _turn_id := ""
## [{"id", "text", "colour", "size", "age"}]
var _pops: Array[Dictionary] = []
## 외형 인물: 3D 굽기 그림(전투 묶음), 굽기 전·자산 없음이면 모습별로 구운 도형
var _looks := Look3DSprites.new()
## 3D 외형의 전투 동작: 참가자 id → {"role", "at": 시작 초}
var _motions: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	resized.connect(_layout)
	add_child(_looks)
	_looks.changed.connect(queue_redraw)
	set_process(false)


## 참가자 머리 위에 숫자나 글자를 띄운다. 같은 참가자에 겹치면 조금씩 위로 비킨다.
func pop(combatant_id: String, text: String, colour: Color, big: bool = false) -> void:
	_pops.append({"id": combatant_id, "text": text, "colour": colour,
		"size": POP_BIG_SIZE if big else POP_SIZE, "age": 0.0})
	set_process(true)
	queue_redraw()


## 떠 있는 글자. 시험이 쓴다.
func pops() -> Array[String]:
	var out: Array[String] = []
	for item: Dictionary in _pops:
		out.append("%s:%s" % [item.get("id"), item.get("text")])
	return out


func _process(delta: float) -> void:
	var alive: Array[Dictionary] = []
	for item: Dictionary in _pops:
		item["age"] = Protocol.as_float(item.get("age")) + delta
		if Protocol.as_float(item.get("age")) < POP_SECONDS:
			alive.append(item)
	_pops = alive
	if _pops.is_empty():
		set_process(false)
	queue_redraw()


## 전투 직전 방 화면을 흐리게 한 그림. null 이면 단색 바탕이다.
func set_backdrop(texture: Texture2D) -> void:
	_backdrop = texture
	queue_redraw()


func has_backdrop() -> bool:
	return _backdrop != null


## 참가자를 다시 둔다. `actors` 는 편 순서대로 {"id", "entity", "name", "alive", "is_me", "enemy"}.
func show_actors(actors: Array[Dictionary], turn_id: String) -> void:
	_actors = actors.duplicate(true)
	_turn_id = turn_id
	_layout()


## 전투 이벤트의 동작을 그 참가자에 건다(공격·맞음·쓰러짐, 서버 params 의 `actor_id`·`target_id`).
func note_event(key: String, params: Dictionary) -> void:
	var motion := motion_of(key, params)
	if motion.is_empty():
		return
	_motions[motion["id"]] = {"role": motion["role"], "at": Time.get_ticks_msec() / 1000.0}
	queue_redraw()


## 이벤트 → {"id", "role"}. 동작이 없는 이벤트면 빈 Dictionary
static func motion_of(key: String, params: Dictionary) -> Dictionary:
	var role := ""
	var id := ""
	match key:
		"combat.attack_swing":
			role = "attack"
			id = Protocol.as_string(params.get("actor_id"))
		"combat.hit", "combat.critical_hit":
			role = "hit"
			id = Protocol.as_string(params.get("target_id"))
		"combat.death":
			role = "death"
			id = Protocol.as_string(params.get("target_id"))
	if id.is_empty():
		return {}
	return {"id": id, "role": role}


## 3D 외형의 장면. 우리 편은 남서, 적은 남동을 본다. 동작은 끝날 때까지, 쓰러지면 쓰러짐 마지막 장에 멈춘다
static func pose_of(actor: Dictionary, motion: Dictionary, now: float) -> Dictionary:
	var id := Protocol.as_string(actor.get("id"))
	var role := "idle"
	var time := 0.0
	if not motion.is_empty():
		var started := Protocol.as_float(motion.get("at"))
		var moving := Protocol.as_string(motion.get("role"))
		if now - started < Protocol.as_float(Look3DSprites.SECONDS.get(moving, 0.0)) or moving == "death":
			role = moving
			time = now - started
	if not Protocol.as_bool(actor.get("alive"), true) and role != "death":
		role = "death"
		time = 1000.0
	return {
		"set": Look3DBaker.COMBAT, "role": role, "time": time, "phase": float(posmod(hash(id), 1000)) / 1000.0,
		"row": Look3DStudio.SOUTH_EAST if Protocol.as_bool(actor.get("enemy")) else Look3DStudio.SOUTH_WEST,
	}


## 대상 고르기 커서. `targets` 가 비면 커서를 그리지 않는다.
func show_cursor(cursor_id: String, targets: Array[String]) -> void:
	_cursor_id = cursor_id
	_targets = targets.duplicate()
	queue_redraw()


## 참가자 발의 화면 좌표(이 컨트롤 기준). 없으면 null. 시험과 캡처가 쓴다.
func actor_position(combatant_id: String) -> Variant:
	for actor: Dictionary in _actors:
		if Protocol.as_string(actor.get("id")) == combatant_id:
			return actor.get("foot")
	return null


func _layout() -> void:
	var enemies: Array[int] = []
	var allies: Array[int] = []
	for i: int in _actors.size():
		if Protocol.as_bool(_actors[i].get("enemy")):
			enemies.append(i)
		else:
			allies.append(i)
	_place(enemies, ENEMY_X, -1.0)
	_place(allies, ALLY_X, 1.0)
	queue_redraw()


## 한 편을 세로로 고르게 둔다. `outward` 는 아래로 갈수록 비키는 방향이다.
func _place(indices: Array[int], x_ratio: float, outward: float) -> void:
	var count := indices.size()
	for n: int in count:
		var t := 0.5 if count == 1 else float(n) / float(count - 1)
		var y := lerpf(TOP, BOTTOM, t) * size.y
		var x := x_ratio * size.x + outward * SLANT * (t - 0.5) * 2.0
		_actors[indices[n]]["foot"] = Vector2(x, y)


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	if _backdrop != null:
		# 비율을 지키며 무대를 덮도록 가운데를 잘라 쓴다
		var source := _backdrop.get_size()
		var cover := maxf(size.x / source.x, size.y / source.y)
		var part := size / cover
		draw_texture_rect_region(_backdrop, rect, Rect2((source - part) * 0.5, part), BACKDROP_TINT)
	else:
		draw_polygon(PackedVector2Array([rect.position, Vector2(rect.end.x, 0), rect.end, Vector2(0, rect.end.y)]),
			PackedColorArray([FALLBACK_TOP, FALLBACK_TOP, FALLBACK_BOTTOM, FALLBACK_BOTTOM]))

	for actor: Dictionary in _sorted_actors():
		_draw_actor(actor)
	for actor: Dictionary in _actors:
		_draw_label(actor)
	_draw_pops()


func _draw_pops() -> void:
	var font := get_theme_default_font()
	var stacked: Dictionary = {}
	for item: Dictionary in _pops:
		var foot: Variant = actor_position(Protocol.as_string(item.get("id")))
		if not (foot is Vector2):
			continue
		var id := Protocol.as_string(item.get("id"))
		var order := Protocol.as_int(stacked.get(id))
		stacked[id] = order + 1
		var t := Protocol.as_float(item.get("age")) / POP_SECONDS
		var entity: Dictionary = {}
		for actor: Dictionary in _actors:
			if Protocol.as_string(actor.get("id")) == id:
				entity = Protocol.as_dict(actor.get("entity"))
		var height := _height_of(entity) * SCALE
		var anchor: Vector2 = foot
		var pos := anchor + Vector2(-100.0, -height - 34.0 - POP_RISE * t - 30.0 * order)
		var colour: Color = item.get("colour", Color.WHITE)
		colour.a = 1.0 - maxf(0.0, t - 0.6) / 0.4
		var font_size := Protocol.as_int(item.get("size"), POP_SIZE)
		draw_string_outline(font, pos, Protocol.as_string(item.get("text")), HORIZONTAL_ALIGNMENT_CENTER, 200.0,
			font_size, 6, Color(0, 0, 0, colour.a * 0.85))
		draw_string(font, pos, Protocol.as_string(item.get("text")), HORIZONTAL_ALIGNMENT_CENTER, 200.0, font_size, colour)


## 위에 선 참가자를 먼저 그린다(아래가 앞).
func _sorted_actors() -> Array[Dictionary]:
	var sorted := _actors.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var foot_a: Vector2 = a.get("foot", Vector2.ZERO)
		var foot_b: Vector2 = b.get("foot", Vector2.ZERO)
		return foot_a.y < foot_b.y)
	var out: Array[Dictionary] = []
	out.assign(sorted)
	return out


func _draw_actor(actor: Dictionary) -> void:
	var id := Protocol.as_string(actor.get("id"))
	var foot: Vector2 = actor.get("foot", Vector2.ZERO)
	var entity: Dictionary = Protocol.as_dict(actor.get("entity"))
	var alive := Protocol.as_bool(actor.get("alive"), true)
	var targeted := id == _cursor_id and _targets.has(id)

	if id == _turn_id and alive:
		draw_polyline(_ring(foot, 30.0, 11.0), TURN_RING, 2.0, true)
	if targeted:
		draw_polyline(_ring(foot, 36.0, 13.0), TARGET_RING, 3.0, true)

	var sprite := EntitySprites.resolve(entity)
	var zone := EntityGroups.zone_of(entity)
	var is_me := Protocol.as_bool(actor.get("is_me"))
	var tint := Appearance.tint(entity) if alive else FALLEN_TINT
	var texture := EntitySprites.texture_of(sprite)
	# 플레이어는 외형 도형이다. 쓰러지면 옅게 그린다(색조는 옷 부위에만, `LookLayers`)
	var figure := LookLayers.of_entity(entity) if zone == EntityGroups.PLAYERS and texture == null else {}
	draw_set_transform(foot, 0.0, Vector2(SCALE, SCALE))
	if texture != null and EntitySprites.is_sheet(entity):
		# 미리 구운 NPC 그림: 우리 편은 남서, 적은 남동. 쓰러지면 옅게 그린다
		var clock := Time.get_ticks_msec() / 1000.0
		var diagonal := Look3DStudio.SOUTH_EAST if Protocol.as_bool(actor.get("enemy")) else Look3DStudio.SOUTH_WEST
		NpcSheet.draw(self, Vector2.ZERO, texture, Look3DBaker.COMBAT, diagonal,
			NpcSheet.frame_of(clock, float(posmod(hash(id), 1000)) / 1000.0), Color.WHITE if alive else FALLEN_TINT)
		_looks.note_drawn()
	elif not figure.is_empty():
		var pose := pose_of(actor, Protocol.as_dict(_motions.get(id)), Time.get_ticks_msec() / 1000.0)
		_looks.draw(self, Vector2.ZERO, figure, pose, 0.0, Color.WHITE if alive else FALLEN_TINT, true, SCALE)
	else:
		RoomPainter.draw_actor(self, Vector2.ZERO, RoomPainter.zone_colour(zone, is_me), not alive, 0.0,
			texture, tint, EntitySprites.shape_of(entity), EntitySprites.is_armed(entity))
	draw_set_transform(Vector2.ZERO)

	if targeted:
		var tip := foot + Vector2(-46.0, -18.0)
		draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-16, -10), tip + Vector2(-16, 10)]), CURSOR)


func _draw_label(actor: Dictionary) -> void:
	var font := get_theme_default_font()
	var entity: Dictionary = Protocol.as_dict(actor.get("entity"))
	var height := _height_of(entity) * SCALE
	var foot: Vector2 = actor.get("foot", Vector2.ZERO)
	var text := Protocol.as_string(actor.get("name"))
	var width := 200.0
	var pos := foot + Vector2(-width * 0.5, -height - 14.0)
	var colour := LABEL_COLOUR if Protocol.as_bool(actor.get("alive"), true) else LABEL_COLOUR * FALLEN_TINT
	draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, width, LABEL_SIZE, 4, Color(0, 0, 0, 0.8))
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, width, LABEL_SIZE, colour)


func _ring(centre: Vector2, rx: float, ry: float) -> PackedVector2Array:
	var points := RoomPainter.ellipse(centre, rx, ry)
	points.append(points[0])
	return points


## 그 점에 선 참가자. 앞(아래)에 선 쪽이 먼저다. 없으면 빈 문자열이다.
func actor_at(point: Vector2) -> String:
	var sorted := _sorted_actors()
	sorted.reverse()
	for actor: Dictionary in sorted:
		var foot: Vector2 = actor.get("foot", Vector2.ZERO)
		var half := HIT_SIZE * SCALE * 0.5
		var rect := Rect2(foot - Vector2(half.x, half.y * 2.0), Vector2(half.x * 2.0, half.y * 2.0 + 10.0))
		if rect.has_point(point):
			return Protocol.as_string(actor.get("id"))
	return ""


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var motion: InputEventMouseMotion = event
		var hovered := actor_at(motion.position)
		if not hovered.is_empty():
			actor_hovered.emit(hovered)
	elif event is InputEventMouseButton:
		var button: InputEventMouseButton = event
		if not button.pressed:
			return
		if button.button_index == MOUSE_BUTTON_RIGHT:
			back_requested.emit()
			accept_event()
		elif button.button_index == MOUSE_BUTTON_LEFT:
			var pressed := actor_at(button.position)
			if not pressed.is_empty():
				actor_pressed.emit(pressed)
				accept_event()


## 기록 창을 펼치거나 접는다(L). 접힌 동안만 바탕이 비친다. 펼치면 무대를 가리고 읽는다.
static func layout_log(panel: PanelContainer, open: bool) -> void:
	panel.self_modulate.a = 1.0 if open else 0.88
	if open:
		panel.set_anchors_preset(Control.PRESET_FULL_RECT)
		panel.offset_left = 8
		panel.offset_top = 48
		panel.offset_right = -8
		panel.offset_bottom = -8
		return
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = LOG_COLLAPSED.x
	panel.offset_top = LOG_COLLAPSED.y
	panel.offset_right = LOG_COLLAPSED.z
	panel.offset_bottom = LOG_COLLAPSED.w


## 이름표·떠오르는 숫자를 둘 높이(배율 1). 3D 외형 플레이어는 `Look3DSprites.HEIGHT`, 그 밖은 도형 크기
func _height_of(entity: Dictionary) -> float:
	var figure_player := EntityGroups.zone_of(entity) == EntityGroups.PLAYERS 		and EntitySprites.texture_of(EntitySprites.resolve(entity)) == null and entity.get("look") is Dictionary
	if EntitySprites.is_sheet(entity) or (_looks.enabled and figure_player):
		return Look3DSprites.HEIGHT
	return RoomPainter.actor_size(EntitySprites.shape_of(entity)).y
