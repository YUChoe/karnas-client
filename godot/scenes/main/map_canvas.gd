class_name MapCanvas
extends Control

## 지도 칸을 그리는 컨트롤. 미니맵과 큰 지도 창이 함께 쓴다.
##
## 칸은 NearbyMap 형태의 딕셔너리다. 지형색 바탕에 단색 지형 기호, 막힌 길은 그
## 변의 굵은 선, 통로는 왼쪽 아래 작은 마름모, 고정 시설은 오른쪽 위 배지다.
##
## 현재 위치는 어두운 띠로 감싼 금색 테두리와 플레이어 표시(어두운 고리를 두른
## 밝은 점)다. 어두운 띠가 있어 밝은 지형에서도 테두리가 묻히지 않는다. 표시는
## 지형 기호 자리인 가운데에 두고, 시설 배지가 있으면 배지와 겹치지 않게 왼쪽
## 아래로 비킨다. 글꼴이 아니라 도형으로 그리므로 글꼴 번들과 무관하다.
## `pulse` 가 켜져 있으면 테두리가 천천히 밝아졌다 어두워진다(깜빡임이 아니다).
##
## 북쪽이 y 증가 방향이므로 화면에서는 y 를 뒤집는다. 위쪽 행이 큰 y 다.
##
## `window_radius` 가 0 이상이면 초점 칸을 가운데 둔 (2r+1)² 격자를 늘 그린다.
## 받은 범위 밖 칸은 옅은 점, 방이 없는 칸은 아무것도 그리지 않는다. 미니맵이
## 이 방식이다. 음수면 받은 칸만 그리고 확대·축소·이동을 받는다(큰 지도).

const WALL_COLOR := Color(0.9, 0.36, 0.28)
## 테마의 강조 금색(theme.tres d4a94a)
const CURRENT_COLOR := Color(0.831, 0.663, 0.29)
## 맥박이 가장 밝을 때의 테두리 색
const PULSE_PEAK := Color(1.0, 0.95, 0.78)
## 맥박 한 주기(초). 느려야 깜빡임으로 읽히지 않는다
const PULSE_PERIOD := 2.4
## 현재 칸 테두리와 플레이어 표시를 감싸는 어두운 띠
const OUTLINE_COLOR := Color(0.07, 0.05, 0.03, 0.92)
const MARKER_COLOR := Color(1.0, 0.97, 0.88)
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
## 현재 칸 테두리의 맥박. 끄면 금색으로 고정한다
var pulse := false:
	set(value):
		pulse = value
		_pulse_time = 0.0
		set_process(value)
		queue_redraw()

var _cells: Dictionary = {}
var _empty: Dictionary = {}
var _dim: Dictionary = {}
var _focus := Vector2i.ZERO
var _has_focus := false
var _pan := Vector2.ZERO
var _dragging := false
var _pulse_time := 0.0


func _ready() -> void:
	# 툴팁은 `_get_tooltip` 이 칸마다 만든다. 빈 문자열이면 뜨지 않는다
	tooltip_text = "map"
	clip_contents = true
	set_process(pulse)


func _process(delta: float) -> void:
	if not _has_focus or not is_visible_in_tree():
		return
	_pulse_time = fmod(_pulse_time + delta, PULSE_PERIOD)
	queue_redraw()


## 맥박 밝기 0..1. 0 초에 0 에서 시작해 반 주기에 1 이 된다.
static func pulse_level(time: float, period: float = PULSE_PERIOD) -> float:
	return 0.5 - 0.5 * cos(TAU * time / period)


## 플레이어 표시의 중심. 시설 배지가 있으면 배지(오른쪽 위)를 피해 왼쪽 아래로 비킨다.
static func marker_center(rect: Rect2, has_facility: bool) -> Vector2:
	var c := rect.get_center()
	if has_facility:
		c += Vector2(-0.14, 0.14) * rect.size.x
	return c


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


## 지도를 화면 좌표로 옮긴다(게임패드 스틱, `MapPad`).
func pan_by(offset: Vector2) -> void:
	_pan += offset
	queue_redraw()


## 그 점의 칸 설명(툴팁과 같은 글). 패드에는 마우스 올림이 없다.
func detail_at(point: Vector2) -> String:
	return _get_tooltip(point)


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
		_draw_focus_frame()


## 현재 칸 테두리. 금색 선 양쪽에 어두운 띠를 둬 어떤 지형색 위에서도 대비가 난다.
func _draw_focus_frame() -> void:
	var rect := rect_of(_focus)
	var band := maxf(4.0, cell_size * 0.2)
	var edge := rect.grow(-band / 2.0 + 0.5)
	draw_rect(edge, OUTLINE_COLOR, false, band)
	var glow := CURRENT_COLOR
	if pulse:
		glow = CURRENT_COLOR.lerp(PULSE_PEAK, pulse_level(_pulse_time))
	draw_rect(edge, glow, false, band * 0.5)
	# 테두리가 막힌 길을 덮지 않게 그 칸의 벽을 다시 그린다
	var current: Dictionary = Protocol.as_dict(_cells.get(_focus))
	for value: Variant in Protocol.as_array(current.get("blocked_exits")):
		_draw_wall(rect, Protocol.as_string(value), 1.0)


## 플레이어 표시. 어두운 고리 안의 밝은 점이라 밝은 지형과 어두운 지형 모두에서 보인다.
func _draw_marker(rect: Rect2, has_facility: bool) -> void:
	var c := marker_center(rect, has_facility)
	var r := maxf(2.5, cell_size * 0.17)
	draw_circle(c, r + maxf(1.5, cell_size * 0.07), OUTLINE_COLOR)
	draw_circle(c, r, MARKER_COLOR)


func _draw_cell(at: Vector2i) -> void:
	var cell: Dictionary = Protocol.as_dict(_cells[at])
	var rect := rect_of(at)
	var inner := rect.grow(-maxf(1.0, cell_size * 0.05))
	var terrain := Terrain.normalize(cell.get("terrain"))
	var alpha := DIM_ALPHA if _dim.has(at) else 1.0

	var bg := Terrain.color_of(terrain)
	bg.a = alpha
	draw_rect(inner, bg)

	var facilities: Array = Protocol.as_array(cell.get("facilities"))
	# 현재 칸은 지형 기호 자리에 플레이어 표시를 둔다. 지형은 바탕색과 위치 줄이 알린다
	var glyph := Terrain.glyph_of(terrain)
	if _has_focus and at == _focus:
		_draw_marker(rect, not facilities.is_empty())
	elif not glyph.is_empty() and cell_size >= GLYPH_MIN_CELL:
		var ink := (bg.darkened(0.6) if bg.get_luminance() > 0.5
			else bg.lightened(0.6))
		ink.a = alpha
		_draw_text(inner, glyph, cell_size * 0.55, ink)

	for value: Variant in Protocol.as_array(cell.get("blocked_exits")):
		_draw_wall(rect, Protocol.as_string(value), alpha)

	if Protocol.as_bool(cell.get("has_passage")):
		_draw_passage(inner, alpha)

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
