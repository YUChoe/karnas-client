class_name Minimap
extends VBoxContainer

## 좌표 기반 미니맵. 오른쪽 위 접이식 패널이며 기본은 펼침이다.
##
## 서버는 텍스트 미니맵을 보내지 않고 `nearby_rooms` 의 좌표와 지형만 보낸다.
## 렌더링은 클라이언트 몫이다. 해석은 NearbyMap, 그리기는 MapCanvas 가 한다.
##
## 격자는 늘 5x5(셀 24px)이고 현재 위치가 가운데다. 받은 범위가 지도 끝이나
## 구멍 때문에 줄어도 격자 크기와 중심이 흔들리지 않는다(결함 D2). 아이소 spec
## design 9.4 의 `WorldMapCorner` 와 같은 규격이라 그 자리로 옮겨도 그대로 쓴다.
##
## 지나온 방은 MapMemory 에 쌓고 계정별 로컬 파일에 저장한다. 지금 형식(원형
## 13칸)에서 받지 못한 모서리 칸도 기억에 있으면 옅게 그린다. `M` 키나 지도
## 버튼으로 큰 지도 창을 연다.

const CELL_SIZE := 24.0
const TOGGLE_OPEN := "▾ "
const TOGGLE_CLOSED := "▸ "

@onready var _toggle: Button = %ToggleButton
@onready var _world_button: Button = %WorldMapButton
@onready var _body: VBoxContainer = %MinimapBody
@onready var _time: Label = %TimeLabel
@onready var _position: Label = %PositionLabel
@onready var _canvas: MapCanvas = %MinimapCanvas
@onready var _world: WorldMapWindow = %WorldMapWindow

var _translator: TranslatorService = null
var _expanded := true
var _nearby := NearbyMap.new()
var _memory := MapMemory.new()
## 거짓이면 받은 방을 기억에 합치지 않는다. 던전 인스턴스 방이다(R9.9)
var _remember := true
## 비어 있으면 저장하지 않는다. 계정을 알기 전이다
var _memory_path := ""
var _scope := ""
var _account := ""
## 거짓이면 `M` 키를 받지 않는다(대화 모달이 열린 동안)
var keys_enabled := true


func _ready() -> void:
	_canvas.cell_size = CELL_SIZE
	_canvas.window_radius = NearbyMap.RADIUS
	_toggle.pressed.connect(func() -> void: set_expanded(not _expanded))
	_world_button.pressed.connect(open_world_map)


func bind(translator: TranslatorService) -> void:
	_translator = translator
	_canvas.translator = translator
	_world.bind(translator)
	apply_texts()


func apply_texts() -> void:
	if _translator == null:
		return
	_toggle.text = ((TOGGLE_OPEN if _expanded else TOGGLE_CLOSED)
		+ _translator.t("ui.room.minimap"))
	_world_button.text = _translator.t("ui.map.open_world")
	_world_button.tooltip_text = _translator.t("ui.map.open_world_hint")
	_world.apply_texts()


## 현재 칸 테두리의 맥박을 켜고 끈다.
func set_pulse(enabled: bool) -> void:
	_canvas.pulse = enabled


func is_expanded() -> bool:
	return _expanded


func set_expanded(value: bool) -> void:
	_expanded = value
	_body.visible = value
	apply_texts()


## 접속 프로파일. 개발 서버와 상용 서버의 기억을 나눈다.
func set_scope(scope: String) -> void:
	if scope == _scope:
		return
	_scope = scope
	_reload_memory()


## 플레이어 id. 바뀌면 그 계정의 기억을 읽는다. 빈 값이면 로그아웃이다.
func set_account(account: String) -> void:
	if account == _account:
		return
	_account = account
	_reload_memory()


func memory() -> MapMemory:
	return _memory


func show_room(
	room: Dictionary, nearby_rooms: Array, nearby_radius: Variant, time_of_day: String
) -> void:
	_nearby = NearbyMap.parse(nearby_rooms, room, nearby_radius)
	# 던전 인스턴스 방은 좌표가 제단 방으로 가려 온다. 기억에 쓰면 제단 방 칸을 덮는다.
	# 그 방에서는 미니맵·좌표·큰 지도를 숨긴다. 위치는 던전 표시줄이 보인다(R9.4)
	_remember = not DungeonView.is_instance_room(room)
	visible = _remember
	if not _remember:
		_world.hide()
	show_time(time_of_day)
	_position.text = position_text(_nearby, _translator)
	_merge_memory()
	_render()


func show_time(time_of_day: String) -> void:
	_time.text = _translator.t("ui.room.time.%s" % (
		time_of_day if not time_of_day.is_empty() else "day"))


func clear_room() -> void:
	_nearby = NearbyMap.new()
	_remember = true
	visible = true
	_time.text = ""
	_position.text = ""
	_render()


func open_world_map() -> void:
	_render_world()
	_world.open()


## 위치 줄. 지형을 모르면 이름을 빼고 좌표만 보인다. 좌표가 없으면 그렇다고 쓴다.
static func position_text(nearby: NearbyMap, translator: TranslatorService) -> String:
	if not nearby.has_position:
		return translator.t("ui.map.no_position")
	var coords := "(%d, %d)" % [nearby.center.x, nearby.center.y]
	var cell: Dictionary = Protocol.as_dict(nearby.cells.get(nearby.center))
	var terrain := Terrain.normalize(cell.get("terrain"))
	if terrain == Terrain.UNKNOWN:
		return coords
	return translator.t("ui.room.position", {
		"terrain": translator.t(Terrain.name_key(terrain)), "coords": coords,
	})


## 미니맵 격자에 그릴 칸. 받은 칸이 먼저이고, 받지 못한 칸은 기억에서 옅게 채운다.
##
## 결과: {"cells": Vector2i → 칸, "empty": 방 없음 확인, "dim": 기억에서 온 칸}
static func compose(nearby: NearbyMap, memory: MapMemory) -> Dictionary:
	var cells: Dictionary = {}
	var empty: Dictionary = {}
	var dim: Dictionary = {}
	if nearby.has_position:
		var r := NearbyMap.RADIUS
		for dy: int in range(-r, r + 1):
			for dx: int in range(-r, r + 1):
				var at := nearby.center + Vector2i(dx, dy)
				match nearby.state_at(at):
					NearbyMap.CellState.ROOM:
						cells[at] = nearby.cells[at]
					NearbyMap.CellState.EMPTY:
						empty[at] = true
					_:
						if memory.has(at):
							cells[at] = memory.get_cell(at)
							dim[at] = true
	return {"cells": cells, "empty": empty, "dim": dim}


func _render() -> void:
	var view := compose(_nearby, _memory)
	_canvas.set_data(Protocol.as_dict(view.get("cells")), _nearby.center,
		_nearby.has_position, Protocol.as_dict(view.get("empty")),
		Protocol.as_dict(view.get("dim")))
	if _world.visible:
		_render_world()


func _render_world() -> void:
	_world.show_memory(_memory, _nearby.center, _nearby.has_position)


func _reload_memory() -> void:
	if _scope.is_empty() or _account.is_empty():
		_memory_path = ""
		_memory = MapMemory.new()
	else:
		_memory_path = MapMemoryStore.path_for(_scope, _account)
		_memory = MapMemoryStore.load_memory(_memory_path)
		# 계정을 알기 전에 받은 방이 있으면 합친다
		_merge_memory()
	_render()


func _merge_memory() -> void:
	if _remember and _memory.merge(_nearby):
		_save_memory()


func _save_memory() -> void:
	if not _memory_path.is_empty():
		MapMemoryStore.save_memory(_memory_path, _memory)


## `M` 키로 큰 지도를 열고 닫는다. 입력 칸에 초점이 있으면 그 칸이 키를 먹으므로
## 여기까지 오지 않는다.
func _unhandled_key_input(event: InputEvent) -> void:
	if not keys_enabled or not is_visible_in_tree() or not (event is InputEventKey):
		return
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo or key_event.keycode != KEY_M:
		return
	if key_event.ctrl_pressed or key_event.alt_pressed or key_event.meta_pressed:
		return
	if _world.visible:
		_world.hide()
	else:
		open_world_map()
	get_viewport().set_input_as_handled()
