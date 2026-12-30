class_name MapPad
extends Control

## 큰 지도 창의 게임패드(게임패드 design 2.6, 12절 4단계).
##
##   왼쪽 스틱·방향 패드: 지도 옮기기(방향 패드 위가 북)
##   LT / RT: 축소 / 확대
##   A: 가운데 칸의 상세(마우스 툴팁과 같은 글). 한 번 더 누르거나 지도를 옮기면 지운다
##   Y: 내 위치로
##   B·View: 닫기(`PadDialogs`)
## 가운데 십자와 상세 칸은 패드를 쓸 때만 그린다. 지도 창은 엔진 창이라 입력은 `PadDialogs` 가 넘겨준다.

## 스틱을 끝까지 밀었을 때 초당 옮기는 픽셀
const PAN_SPEED := 420.0
const GOLD := Color(0.95, 0.78, 0.32)
const BACK := Color(0.08, 0.06, 0.05, 0.9)
const FONT_SIZE := 13

var _window: Window = null
var _canvas: MapCanvas = null
var _detail := ""
## 이번에 지도를 열 때 패드를 쓰고 있었는가. 전투·대화가 시작되면 패드로 연 지도만 닫는다(`MainPad`)
var opened_by_pad := false


static func attach(window: Window, canvas: MapCanvas) -> MapPad:
	var pad := MapPad.new()
	pad.name = "MapPad"
	pad._window = window
	pad._canvas = canvas
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(pad)
	window.visibility_changed.connect(func() -> void:
		if window.visible:
			pad.opened_by_pad = PadInput.using_pad)
	return pad


## 지금 보이는 상세 글. 테스트와 캡처가 쓴다.
func detail() -> String:
	return _detail


## 패드 입력 하나. 맡았으면 참이다. 테스트가 직접 부른다.
func handle(event: InputEvent) -> bool:
	if event.is_action_pressed(PadInput.TRIGGER_LEFT):
		_canvas.zoom_by(1.0 / WorldMapWindow.ZOOM_STEP)
	elif event.is_action_pressed(PadInput.TRIGGER_RIGHT):
		_canvas.zoom_by(WorldMapWindow.ZOOM_STEP)
	elif event.is_action_pressed(PadInput.CONFIRM):
		_detail = "" if not _detail.is_empty() else _canvas.detail_at(_canvas.size / 2.0)
	elif event.is_action_pressed(KeyBindings.TOGGLE_INVENTORY):
		_canvas.recenter()
		_detail = ""
	else:
		return false
	queue_redraw()
	return true


func _process(delta: float) -> void:
	if _window == null or not _window.visible or not PadInput.using_pad:
		return
	# 지도 창의 [닫기]가 포커스를 가지면 A 가 그것을 누른다. 패드로는 B·View 로 닫는다
	if _window.gui_get_focus_owner() != null:
		_window.gui_release_focus()
	pan(PadInput.stick(), PadInput.cell_direction(), delta)
	queue_redraw()


## 한 프레임의 옮기기. 스틱(화면 좌표)과 방향 패드(칸 방향, 북 +y). 테스트가 직접 부른다.
func pan(stick: Vector2, cell: Vector2i, delta: float) -> void:
	var move := stick + Vector2(cell.x, -cell.y)
	if move == Vector2.ZERO:
		return
	_canvas.pan_by(-move.limit_length(1.0) * PAN_SPEED * delta)
	_detail = ""


func _draw() -> void:
	if not PadInput.using_pad:
		return
	var centre := size / 2.0
	draw_line(centre + Vector2(-10, 0), centre + Vector2(10, 0), GOLD, 2.0)
	draw_line(centre + Vector2(0, -10), centre + Vector2(0, 10), GOLD, 2.0)
	var font := get_theme_default_font()
	if _canvas.translator != null:
		var hint := PadGlyphs.text(_canvas.translator.t("ui.pad.hint.map"))
		var hint_w := font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, TextSize.of(FONT_SIZE)).x + 16
		_box(Rect2((size.x - hint_w) / 2.0, 6, hint_w, 22))
		draw_string(font, Vector2((size.x - hint_w) / 2.0 + 8, 22), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, TextSize.of(FONT_SIZE), Color.WHITE)
	if _detail.is_empty():
		return
	var lines := _detail.split("\n")
	var width := 0.0
	for line: String in lines:
		width = maxf(width, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, TextSize.of(FONT_SIZE)).x)
	var box := Rect2(8, size.y - 12 - lines.size() * 18.0, width + 16, lines.size() * 18.0 + 6)
	_box(box)
	for i: int in lines.size():
		draw_string(font, box.position + Vector2(8, 16 + i * 18.0), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1,
			TextSize.of(FONT_SIZE), Color.WHITE)


func _box(rect: Rect2) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = BACK
	style.border_color = GOLD
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	draw_style_box(style, rect)
