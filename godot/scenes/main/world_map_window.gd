class_name WorldMapWindow
extends AcceptDialog

## 큰 지도 창. 지도 기억 전체를 넓게 본다.
##
## 휠·핀치로 확대와 축소, 끌어서 이동한다. 지난 방은 진하게, 둘러보기만 한 방은
## 옅게 그린다. 열어 둔 채 이동하면 현재 위치를 따라 다시 그린다.
##
## 서버의 전체 지도는 받지 않는다. 플레이어가 본 범위만 보인다(어드민 맵과 다른 정책).

const DEFAULT_SIZE := Vector2i(720, 520)
const ZOOM_STEP := 1.25

@onready var _canvas: MapCanvas = %WorldCanvas
@onready var _zoom_in: Button = %ZoomInButton
@onready var _zoom_out: Button = %ZoomOutButton
@onready var _center: Button = %CenterButton
@onready var _summary: Label = %MapSummary
@onready var _legend: Label = %MapLegend

## 게임패드 조작(4단계). PadDialogs 가 입력을 넘긴다
var pad: MapPad = null
var _translator: TranslatorService = null
var _room_count := 0
var _visited_count := 0


func _ready() -> void:
	TextSize.apply(%MapLegend as Label, 12)
	_canvas.interactive = true
	_zoom_in.pressed.connect(func() -> void: _canvas.zoom_by(ZOOM_STEP))
	_zoom_out.pressed.connect(func() -> void: _canvas.zoom_by(1.0 / ZOOM_STEP))
	_center.pressed.connect(_canvas.recenter)
	pad = MapPad.attach(self, _canvas)


func bind(translator: TranslatorService) -> void:
	_translator = translator
	_canvas.translator = translator
	apply_texts()


func apply_texts() -> void:
	if _translator == null:
		return
	title = _translator.t("ui.map.world_title")
	ok_button_text = _translator.t("ui.map.close")
	_center.text = _translator.t("ui.map.center")
	_zoom_in.tooltip_text = _translator.t("ui.map.zoom_in")
	_zoom_out.tooltip_text = _translator.t("ui.map.zoom_out")
	_legend.text = _translator.t("ui.map.legend")
	_render_summary()


func show_memory(memory: MapMemory, focus: Vector2i, has_focus: bool) -> void:
	var dim: Dictionary = {}
	_visited_count = 0
	for at: Variant in memory.cells():
		var key: Vector2i = at
		if memory.is_visited(key):
			_visited_count += 1
		else:
			dim[key] = true
	_room_count = memory.size()
	_canvas.set_data(memory.cells(), focus, has_focus, {}, dim)
	_render_summary()


func open() -> void:
	popup_centered(DEFAULT_SIZE)
	_canvas.recenter()


func _render_summary() -> void:
	if _translator == null:
		return
	_summary.text = _translator.t("ui.map.summary", {
		"rooms": _room_count, "visited": _visited_count,
	})
