class_name Look3DSprites
extends Node

## 방·전투 화면의 외형 인물을 구운 3D 그림으로 그린다(design 5.2, tasks 4.2·4.6).
##
## 그릴 모습(`LookLayers.figure`)마다 `Look3DBaker` 가 묶음을 굽는다. 다 구워지기 전이거나 3D 자산이 없으면
## 1단계 도형(`FigureCache`)으로 그린다. 전투 묶음을 굽는 동안에는 방 화면이 구워 둔 묶음으로 서 있는다(item 271). 그림은 2배로 구웠으므로 칸 144x192 가 화면 단위 72x96 이다.
## 서기·걷기·쉬기 장면은 시계로 고르고(엔티티마다 어긋나게), 전투 동작은 시작한 뒤 지난 시간으로 고른다.
##
## 장면 장이 바뀌거나 굽기가 끝나면 `changed` 를 보낸다. 화면은 그때 다시 그리면 된다.

signal changed()

## 굽기 그림 한 칸의 화면 크기(배율 1)
const SIZE := Vector2(Look3DStudio.CELL) * 0.5
## 발에서 머리(머리카락 포함) 위까지(배율 1). 키 1.75m 가 60, 머리 모양 여유 4. 이름표·숫자를 이 위에 둔다
const HEIGHT := 64.0
## 장면 한 바퀴·한 번의 초
const SECONDS := {"walk": 0.9, "idle": 1.6, "rest": 1.0, "attack": 0.55, "hit": 0.4, "death": 0.6}
## 장 바뀜을 살피는 간격(초)
const TICK := 0.075
## 이만큼 그리지 않으면 장 바뀜을 알리지 않는다(프레임)
const QUIET_FRAMES := 30

## 측정 비교용: 참이면 새로 만드는 그리기가 모두 도형으로 그린다(`tools/look_bench`)
static var force_shapes := false
## 측정용: 거짓이면 user:// 캐시를 쓰지 않는다(굽기 시간을 잰다)
static var use_cache := true

var baker := Look3DBaker.new()
var figures := FigureCache.new()
## 거짓이면 늘 도형으로 그린다(자산 없음, 측정 비교)
var enabled := true
var _clock := 0.0
var _tick := 0
var _drawn_frame := -QUIET_FRAMES
## 모습 열쇠 → `Look3DParts.resolve` 결과
var _specs: Dictionary = {}


func _ready() -> void:
	enabled = enabled and not force_shapes and Look3DAssets.available()
	baker.cache_enabled = use_cache
	add_child(figures)
	add_child(baker)
	baker.sheet_ready.connect(func(_key: String) -> void: changed.emit())
	# 도형만 그리면 장 바뀜이 없으므로 다시 그리라고 알리지 않는다
	set_process(enabled)
	if enabled:
		Look3DBakeCache.prune()


func _process(delta: float) -> void:
	_clock += delta
	var tick := int(_clock / TICK)
	if tick != _tick:
		_tick = tick
		if Engine.get_process_frames() - _drawn_frame < QUIET_FRAMES:
			changed.emit()


## 이 프레임에 그렸다고 알린다. 3D 외형 말고 미리 구운 그림(`NpcSheet`)만 그린 화면도 서기 장 바뀜을 받는다
func note_drawn() -> void:
	_drawn_frame = Engine.get_process_frames()


## 인물을 그린다. pose: {"set": 묶음, "row": 대각선 번호, "role": 역할, "time": 그 역할을 시작한 뒤 초(일회 동작),
## "phase": 0~1(반복 동작의 어긋남)}. 나머지는 `FigureCache.draw` 와 같다
func draw(
	canvas: CanvasItem, foot: Vector2, figure: Dictionary, pose: Dictionary, lift: float,
	modulate: Color, detail: bool, pixel_scale: float
) -> void:
	_drawn_frame = Engine.get_process_frames()
	var role := Protocol.as_string(pose.get("role"), "idle")
	var texture: Texture2D = null
	var column := -1
	var set_name := Protocol.as_string(pose.get("set"), Look3DBaker.ROOM)
	if enabled:
		var rows := baker.rows_of(set_name, _spec_of(figure))
		if rows.is_empty() and set_name == Look3DBaker.COMBAT:
			set_name = Look3DBaker.ROOM
			rows = Look3DBaker.baked_rows(set_name, _spec_of(figure))
		var row := row_index(set_name, Protocol.as_int(pose.get("row"), Look3DStudio.SOUTH_WEST))
		if row < rows.size():
			texture = rows[row]
			column = column_of(set_name, role, Protocol.as_float(pose.get("time")),
				_clock + Protocol.as_float(pose.get("phase")) * SECONDS.get(role, 1.0))
	if texture == null or column < 0:
		figures.draw(canvas, foot, figure, role == "rest", lift, modulate, detail, pixel_scale)
		return
	# 걷는 몸의 오르내림은 걷기 동작에 들어 있으므로 lift(도형의 흔들림)는 쓰지 않는다
	FigurePainter.draw_shadow(canvas, foot, modulate)
	var at := foot - Vector2(SIZE.x * 0.5, SIZE.y - Look3DStudio.FOOT * 0.5)
	# 양옆을 비운 장(쓰러짐)은 빈 칸까지 넓게 그린다
	var pad := Look3DBaker.pad_of(set_name, role)
	var cell := Vector2(Look3DBaker.cell_size(set_name))
	var region := Rect2(Vector2((column - pad) * cell.x, 0), Vector2(cell.x * (1 + 2 * pad), cell.y))
	var rect := Rect2(at - Vector2(SIZE.x * pad, 0), Vector2(SIZE.x * (1 + 2 * pad), SIZE.y))
	canvas.draw_texture_rect_region(texture, rect, region, modulate)


func is_ready() -> bool:
	return not enabled or baker.is_idle()


## 묶음에서 대각선 번호의 줄. 없는 방향은 가장 가까운 줄(전투는 남동·남서만)
static func row_index(set_name: String, diagonal: int) -> int:
	var rows := Protocol.as_array(Protocol.as_dict(Look3DBaker.LAYOUTS.get(set_name)).get("rows"))
	var at := rows.find(diagonal)
	if at >= 0:
		return at
	# 북서 → 남서, 북동 → 남동(등을 보이는 방향을 앞을 보이는 가까운 방향으로)
	return maxi(0, rows.find(3 - diagonal))


## 그 역할의 칸. 반복 역할은 clock 으로 돌고, 일회 역할은 시작 뒤 time 초로 정해 마지막 장에 멈춘다
static func column_of(set_name: String, role: String, time: float, clock: float) -> int:
	var cols := Look3DBaker.columns_of(set_name, role)
	if cols.x < 0:
		cols = Look3DBaker.columns_of(set_name, "idle")
		role = "idle"
	if cols.x < 0 or cols.y <= 0:
		return -1
	var seconds: float = SECONDS.get(role, 1.0)
	var stride := 1 + 2 * Look3DBaker.pad_of(set_name, role)
	if Look3DAssets.LOOPED_ANIMS.has(role):
		return cols.x + posmod(int(floor(clock / seconds * cols.y)), cols.y) * stride
	return cols.x + clampi(int(floor(time / seconds * cols.y)), 0, cols.y - 1) * stride


func _spec_of(figure: Dictionary) -> Dictionary:
	var key := figure.hash()
	if not _specs.has(key):
		if _specs.size() > 256:
			_specs.clear()
		_specs[key] = Look3DParts.resolve(figure)
	return _specs[key]


## 초상 한 장(`Look3DBaker.PORTRAIT`, 칸 288x384, 발은 아래에서 40px). 아직이면 null 이고 굽기를 건다
func portrait_of(figure: Dictionary) -> Texture2D:
	if not enabled:
		return null
	var rows := baker.rows_of(Look3DBaker.PORTRAIT, _spec_of(figure))
	return rows[0] if not rows.is_empty() else null
