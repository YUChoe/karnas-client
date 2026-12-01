class_name MapCanvas
extends Control

## 지도 칸을 그리는 컨트롤. 미니맵과 큰 지도 창이 함께 쓴다.
##
## 칸은 NearbyMap 형태의 딕셔너리다. 지형색 바탕에 단색 지형 기호, 막힌 길은 그
## 변의 굵은 선, 통로는 왼쪽 아래 작은 마름모, 고정 시설은 오른쪽 위 배지다.
## 현재 위치는 금색 테두리다.
##
## 북쪽이 y 증가 방향이므로 화면에서는 y 를 뒤집는다. 위쪽 행이 큰 y 다.
##
## `window_radius` 가 0 이상이면 초점 칸을 가운데 둔 (2r+1)² 격자를 늘 그린다.
## 받은 범위 밖 칸은 옅은 점, 방이 없는 칸은 아무것도 그리지 않는다. 미니맵이
## 이 방식이다. 음수면 받은 칸만 그리고 확대·축소·이동을 받는다(큰 지도).

const WALL_COLOR := Color(0.9, 0.36, 0.28)
## 테마의 강조 금색(theme.tres d4a94a)
const CURRENT_COLOR := Color(0.831, 0.663, 0.29)
const UNSEEN_COLOR := Color(1, 1, 1, 0.16)
const PASSAGE_COLOR := Color(0.95, 0.92, 0.85)
const BADGE_BG := Color(0.1, 0.08, 0.06, 0.85)
const BACKGROUND := Color(0, 0, 0, 0.22)
## 지나지 않은 칸(큰 지도), 기억에서만 온 칸(미니맵)의 불투명도
const DIM_ALPHA := 0.45
const MIN_CELL := 6.0
const MAX_CELL := 64.0
## 이보다 작으면 기호를 그리지 않는다. 읽을 수 없다
const GLYPH_MIN_CELL := 12.0

var cell_size := 24.0
var window_radius := -1
var interactive := false
var translator: TranslatorService = null

var _cells: Dictionary = {}
var _empty: Dictionary = {}
var _dim: Dictionary = {}
var _focus := Vector2i.ZERO
var _has_focus := false
var _pan := Vector2.ZERO
var _dragging := false


func _ready() -> void:
	# 툴팁은 `_get_tooltip` 이 칸마다 만든다. 빈 문자열이면 뜨지 않는다
	tooltip_text = "map"
	clip_contents = true


## cells: Vector2i → 칸. empty: 방이 없다고 확인된 칸. dim: 옅게 그릴 칸.
func set_data(
	cells: Dictionary, focus: Vector2i, has_focus: bool,
	empty: Dictionary = {}, dim: Dictionary = {}
) -> void:
	_cells = cells
	_focus = focus
	_has_focus = has_focus
	_empty = empty
	_dim = dim
	queue_redraw()


func zoom_by(factor: float, pivot: Vector2 = Vector2(-1, -1)) -> void:
	var next := clampf(cell_size * factor, MIN_CELL, MAX_CELL)
	if is_equal_approx(next, cell_size):
		return
	# 가리킨 점의 세계 위치가 그대로 있게 원점을 옮긴다
	var anchor := pivot if pivot.x >= 0.0 else size / 2.0
	var origin := _origin()
	var moved := anchor - (anchor - origin) * (next / cell_size)
	_pan = moved - size / 2.0
	cell_size = next
	queue_redraw()


func recenter() -> void:
	_pan = Vector2.ZERO
	queue_redraw()


## 화면 좌표의 칸.
func cell_at(point: Vector2) -> Vector2i:
	var origin := _origin()
	return _focus + Vector2i(
		roundi((point.x - origin.x) / cell_size),
		-roundi((point.y - origin.y) / cell_size))


func rect_of(at: Vector2i) -> Rect2:
	var origin := _origin()
	var d := at - _focus
	return Rect2(
		origin.x + d.x * cell_size - cell_size / 2.0,
		origin.y - d.y * cell_size - cell_size / 2.0,
		cell_size, cell_size)


func _origin() -> Vector2:
	return size / 2.0 + (Vector2.ZERO if window_radius >= 0 else _pan)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BACKGROUND)
	var view := Rect2(Vector2.ZERO, size)

	if window_radius >= 0:
		# 위치를 모르면 격자를 그리지 않는다. (0,0) 으로 떨어뜨려 그리면 틀린 정보다
		if not _has_focus:
			return
		for dy: int in range(-window_radius, window_radius + 1):
			for dx: int in range(-window_radius, window_radius + 1):
				var at := _focus + Vector2i(dx, dy)
				if _cells.has(at):
					_draw_cell(at)
				elif not _empty.has(at):
					_draw_unseen(at)
	else:
		for at: Variant in _cells:
			var key: Vector2i = at
			if view.intersects(rect_of(key)):
				_draw_cell(key)

	if _has_focus:
		draw_rect(rect_of(_focus).grow(-1.0), CURRENT_COLOR, false, 2.0)
		# 현재 칸 테두리가 막힌 길을 덮지 않게 그 칸의 벽을 다시 그린다
		var current: Dictionary = Protocol.as_dict(_cells.get(_focus))
		for value: Variant in Protocol.as_array(current.get("blocked_exits")):
			_draw_wall(rect_of(_focus), Protocol.as_string(value), 1.0)


func _draw_cell(at: Vector2i) -> void:
	var cell: Dictionary = Protocol.as_dict(_cells[at])
	var rect := rect_of(at)
	var inner := rect.grow(-maxf(1.0, cell_size * 0.05))
	var terrain := Terrain.normalize(cell.get("terrain"))
	var alpha := DIM_ALPHA if _dim.has(at) else 1.0

	var bg := Terrain.color_of(terrain)
	bg.a = alpha
	draw_rect(inner, bg)

	var glyph := Terrain.glyph_of(terrain)
	if not glyph.is_empty() and cell_size >= GLYPH_MIN_CELL:
		var ink := (bg.darkened(0.6) if bg.get_luminance() > 0.5
			else bg.lightened(0.6))
		ink.a = alpha
		_draw_text(inner, glyph, cell_size * 0.55, ink)

	for value: Variant in Protocol.as_array(cell.get("blocked_exits")):
		_draw_wall(rect, Protocol.as_string(value), alpha)

	if Protocol.as_bool(cell.get("has_passage")):
		_draw_passage(inner, alpha)

	var facilities: Array = Protocol.as_array(cell.get("facilities"))
	if not facilities.is_empty():
		_draw_facility(inner, Protocol.as_string(facilities[0]), alpha)


func _draw_unseen(at: Vector2i) -> void:
	draw_circle(rect_of(at).get_center(), maxf(1.0, cell_size * 0.06), UNSEEN_COLOR)


func _draw_wall(rect: Rect2, direction: String, alpha: float) -> void:
	var width := maxf(2.0, cell_size * 0.12)
	var color := WALL_COLOR
	color.a = alpha
	var a := rect.position
	var b := rect.end
	match direction:
		"north":
			draw_line(a, Vector2(b.x, a.y), color, width)
		"south":
			draw_line(Vector2(a.x, b.y), b, color, width)
		"west":
			draw_line(a, Vector2(a.x, b.y), color, width)
		"east":
			draw_line(Vector2(b.x, a.y), b, color, width)


func _draw_passage(inner: Rect2, alpha: float) -> void:
	var r := maxf(2.0, cell_size * 0.13)
	var c := Vector2(inner.position.x + r + 1.0, inner.end.y - r - 1.0)
	var color := PASSAGE_COLOR
	color.a = alpha
	draw_colored_polygon(PackedVector2Array([
		c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0),
	]), color)


func _draw_facility(inner: Rect2, facility: String, alpha: float) -> void:
	var r := maxf(2.5, cell_size * 0.3)
	var c := Vector2(inner.end.x - r, inner.position.y + r)
	var color := Facility.color_of(facility)
	color.a = alpha
	if cell_size < GLYPH_MIN_CELL:
		draw_circle(c, r, color)
		return
	var badge := BADGE_BG
	badge.a *= alpha
	draw_circle(c, r, badge)
	_draw_text(Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0),
		Facility.glyph_of(facility), r * 1.7, color)


func _draw_text(rect: Rect2, text: String, font_px: float, color: Color) -> void:
	var font := get_theme_default_font()
	if font == null:
		font = ThemeDB.fallback_font
	var px := maxi(6, int(font_px))
	var ascent := font.get_ascent(px)
	var descent := font.get_descent(px)
	var baseline := rect.position.y + (rect.size.y - (ascent + descent)) / 2.0 + ascent
	draw_string(font, Vector2(rect.position.x, baseline), text,
		HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, px, color)


func _get_tooltip(at_position: Vector2) -> String:
	if translator == null:
		return ""
	var at := cell_at(at_position)
	if window_radius >= 0 and (absi(at.x - _focus.x) > window_radius
			or absi(at.y - _focus.y) > window_radius):
		return ""

	var coords := "(%d, %d)" % [at.x, at.y]
	if not _cells.has(at):
		if window_radius >= 0 and not _empty.has(at):
			return "%s %s" % [translator.t("ui.map.unseen"), coords]
		return ""

	var cell: Dictionary = Protocol.as_dict(_cells[at])
	var lines: Array[String] = [
		"%s %s" % [translator.t(Terrain.name_key(
			Protocol.as_string(cell.get("terrain")))), coords],
	]
	for value: Variant in Protocol.as_array(cell.get("facilities")):
		lines.append(translator.t(Facility.name_key(Protocol.as_string(value))))
	if Protocol.as_bool(cell.get("has_passage")):
		lines.append(translator.t("ui.map.passage"))
	var blocked: Array[String] = []
	for value: Variant in Protocol.as_array(cell.get("blocked_exits")):
		blocked.append(translator.t("ui.direction.%s" % Protocol.as_string(value)))
	if not blocked.is_empty():
		lines.append(translator.t("ui.map.blocked", {"directions": ", ".join(blocked)}))
	return "\n".join(lines)


func _gui_input(event: InputEvent) -> void:
	if not interactive:
		return
	var button := event as InputEventMouseButton
	if button != null:
		match button.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				if button.pressed:
					zoom_by(1.15, button.position)
				accept_event()
			MOUSE_BUTTON_WHEEL_DOWN:
				if button.pressed:
					zoom_by(1.0 / 1.15, button.position)
				accept_event()
			MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE:
				_dragging = button.pressed
				accept_event()
		return

	var motion := event as InputEventMouseMotion
	if motion != null and _dragging:
		_pan += motion.relative
		queue_redraw()
		accept_event()
		return

	# 터치패드·터치 화면의 확대와 이동
	var magnify := event as InputEventMagnifyGesture
	if magnify != null:
		zoom_by(magnify.factor, magnify.position)
		accept_event()
		return
	var pan_gesture := event as InputEventPanGesture
	if pan_gesture != null:
		_pan -= pan_gesture.delta * cell_size
		queue_redraw()
		accept_event()
