extends Node

## 장면 하나를 게임 화면으로 여는 무대. 게임의 첫 장면(`boot.tscn`)을 그대로 만들고 연결만 장면 파일을 넣는
## 것으로 바꾼다. 배치를 고치면 기록한 방에 합쳐 같은 길(디스패처)로 다시 넣는다.

const BOOT := "res://scenes/boot/boot.tscn"
const FILES := preload("res://scripts/photo/photo_files.gd")
const LAYOUT := preload("res://scripts/photo/photo_layout.gd")
const WINDOWS := preload("res://scenes/photo/photo_windows.gd")
const PHOTO_CONNECTION := preload("res://scripts/photo/photo_connection.gd")
## 외형 굽기가 끝난 뒤 이만큼 조용하면 다 그린 것으로 본다(초)
const QUIET := 0.6
## 차례 알림과 떠오르는 숫자가 다 나타날 시간(초)
const MOMENT := 0.2
## 화면 방향(`Look3DStudio.DIAGONALS`) → 그 방향의 걸음
const FACING_STEPS: Array[Vector2] = [Vector2(48, 24), Vector2(-48, 24), Vector2(-48, -24), Vector2(48, -24)]

var locale := "en"
## 열린 장면이 있고 기록한 메시지를 다 넣었는가
var ready_scene := false

var _boot: Node = null
var _main: MainScreen = null
var _windows: WINDOWS = null
var _room: RoomView = null
var _store: GameStateStore = null
var _base: Dictionary = {}
var _player: Dictionary = {}
var _facings: Dictionary = {}
var _hidden: Array = []


## 장면을 처음부터 연다. 기록한 메시지를 다 넣을 때까지 기다린다.
func open(doc: Dictionary) -> void:
	await close()
	# 앞 장면의 상태와 연결된 신호를 남기지 않게 상태 저장소와 번역도 새로 만든다
	_store = GameStateStore.new()
	_renew("GameState", _store)
	_renew("Translator", TranslatorService.new())
	TranslationServer.set_locale(locale)

	_boot = (load(BOOT) as PackedScene).instantiate()
	_boot.get_node("Title").free()
	var node := _boot.get_node("Connection")
	node.set_script(PHOTO_CONNECTION)
	var connection := node as PHOTO_CONNECTION
	connection.frames = Protocol.as_array(doc.get("frames"))
	connection.content = FILES.content
	connection.sender = _boot.get_node("ActionSender") as ActionSender
	connection.entered = func() -> bool: return Protocol.as_bool(_boot.get("_in_game"))
	_windows = WINDOWS.new(_boot, _store)
	_windows.allowed = Protocol.as_array(doc.get("windows"))
	connection.open_window = _windows.open_for
	connection.before_combat = _draw_room
	add_child(_boot)
	_main = _boot.get("_main")
	_room = _main.get_node("%RoomView") as RoomView
	await connection.replayed
	while _walks().is_active() and _room.is_visible_in_tree():
		await get_tree().process_frame
	_capture_base()
	ready_scene = true


func _draw_room() -> void:
	(_main.get_node("%RoomWipe") as RoomWipe).finish()
	await settle()
	await RenderingServer.frame_post_draw


func _renew(node_name: String, node: Node) -> void:
	get_node("/root/" + node_name).free()
	node.name = node_name
	get_tree().root.add_child(node)


func close() -> void:
	ready_scene = false
	_hidden = []
	if _boot != null:
		_boot.queue_free()
		_boot = null
		await get_tree().process_frame


## 기록한 메시지를 다 넣은 뒤의 방. 배치는 늘 여기에 합친다.
func _capture_base() -> void:
	# 잠깐 떴다가 스스로 사라지는 알림은 기다리지 않고 거둔다
	(_main.get_node("MainArea/DungeonNotice") as Control).hide()
	_windows.capture()
	_player = _store.player.duplicate(true)
	var me: Variant = _store.self_cell
	_base = {
		"type": Protocol.ROOM_INFO, "room": _store.room.duplicate(true),
		"self_cell": [me.x, me.y] if me is Vector2i else null,
		"time_of_day": _store.time_of_day, "entities": _store.entities.values().duplicate(true),
		"nearby_rooms": _store.nearby_rooms.duplicate(true), "nearby_radius": _store.nearby_radius,
	}
	# `player_state` 의 칸은 받을 때의 것이라 그 뒤에 걸은 자리로 바꾼다
	_player["cell"] = _base["self_cell"]
	_facings = {}
	for id: String in _room.actor_ids():
		var facing := _walks().facing_of(id)
		if facing != Vector2.ZERO:
			_facings[id] = Look3DStudio.diagonal_of(facing)
	# 돌아본 쪽도 위에 담았다. 그 뒤로는 고른 쪽을 바꾸지 않게 멈춘다
	var watch: RoomFacing = _room.get("_facing")
	watch.frozen = true


func apply(layout: Dictionary) -> void:
	var dispatcher: Dispatcher = _boot.get("_dispatcher")
	dispatcher.handle_frame(JSON.stringify(LAYOUT.room_info(_base, layout, my_id())))
	dispatcher.handle_frame(JSON.stringify(
		{"type": Protocol.PLAYER_STATE, "player": LAYOUT.player(_player, layout, locale)}))
	# 같은 방을 다시 받으면 보던 쪽이 남는다. 고른 쪽을 거둔 인물이 옛 쪽을 보지 않게 지운다
	_walks().clear()
	for id: String in _room.actor_ids():
		_face(id, facing_of(layout, id))
	_walks().advance(1.0)
	_room.refresh_entities()

	var view := Protocol.as_dict(layout["view"])
	var log_view := _main.get_node("%EventLog") as EventLog
	log_view.select_filter(Protocol.as_string(view.get("log"), "all"))
	var selected := Protocol.as_string(view.get("select"))
	if not selected.is_empty():
		_room.entity_selected.emit(selected)
	_show_parts(Protocol.as_array(layout["hide"]))
	_windows.apply(layout, my_id(), func(message: Dictionary) -> void: dispatcher.handle_frame(JSON.stringify(message)))


## 그린 뒤 찍기 직전에 부른다. 시간에 따라 바뀌는 것을 찍을 순간에 맞춘다
func show_moment(layout: Dictionary) -> void:
	_windows.show_moment(layout)
	await get_tree().create_timer(MOMENT).timeout


func windows() -> WINDOWS:
	return _windows


## 창이나 전투 화면이 방을 가리는가
func covers_room() -> bool:
	return _windows.covers_room()


func set_locale(value: String) -> void:
	locale = value
	TranslationServer.set_locale(value)
	(get_node("/root/Translator") as TranslatorService).set_locale(value)


func my_id() -> String:
	return Protocol.as_string(_player.get("id"))


## 고른 방향. 고치지 않았으면 기록한 방향, 걸은 적이 없으면 -1(기본 방향)
func facing_of(layout: Dictionary, id: String) -> int:
	var edit := Protocol.as_dict(Protocol.as_dict(layout["edit"]).get(id))
	return Protocol.as_int(edit.get("facing"), Protocol.as_int(_facings.get(id), -1))


func _face(id: String, facing: int) -> void:
	var cell: Variant = cell_of(id)
	if facing >= 0 and cell is Vector2i:
		_walks().start(id, IsoGrid.cell_to_local(cell) - FACING_STEPS[facing], cell, 0.0)


func _walks() -> WalkAnimator:
	var walks: WalkAnimator = _room.get("_walks")
	return walks


## 지금 화면의 엔티티(배치를 합친 것). 나도 넣는다.
func entities() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var me := EntityGroups.self_entity(_store.player)
	if not me.is_empty():
		var at: Variant = _store.self_cell
		me["cell"] = [at.x, at.y] if at is Vector2i else null
		if _store.player.has(LAYOUT.SHOWN_NAME):
			me[LAYOUT.SHOWN_NAME] = _store.player[LAYOUT.SHOWN_NAME]
		out.append(me)
	for value: Variant in _store.entities.values():
		out.append(Protocol.as_dict(value))
	return out


func entity(id: String) -> Dictionary:
	for found: Dictionary in entities():
		if found.get("id") == id:
			return found
	return {}


func cell_of(id: String) -> Variant:
	return IsoGrid.parse_cell(entity(id).get("cell"))


func props() -> Array:
	return Protocol.as_array(Protocol.as_dict(_store.room.get("layout")).get("props"))


func prop(id: String) -> Dictionary:
	for value: Variant in props():
		if Protocol.as_dict(value).get("id") == id:
			return value
	return {}


func prop_cell(id: String) -> Variant:
	return IsoGrid.parse_cell(prop(id).get("cell"))


## 그 칸에 선 사람이나 몬스터의 id. 없으면 빈 문자열
func creature_at(cell: Vector2i) -> String:
	for found: Dictionary in entities():
		if found.get("kind") != ActionRules.KIND_OBJECT and IsoGrid.parse_cell(found.get("cell")) == cell:
			return Protocol.as_string(found.get("id"))
	return ""


## 내 자리에서 가장 가까운 빈 칸
func free_cell() -> Vector2i:
	var taken: Dictionary = {}
	for found: Dictionary in entities():
		taken[IsoGrid.parse_cell(found.get("cell"))] = true
	var me: Vector2i = _store.self_cell if _store.self_cell is Vector2i else Vector2i(4, 4)
	var best := me
	var best_distance := INF
	for y: int in IsoGrid.SIZE:
		for x: int in IsoGrid.SIZE:
			var cell := Vector2i(x, y)
			var distance := me.distance_squared_to(cell)
			if distance < best_distance and not taken.has(cell) and not is_blocked(cell):
				best = cell
				best_distance = distance
	return best


func is_blocked(cell: Vector2i) -> bool:
	var layout: RoomLayout = _room.get("_layout")
	return layout == null or layout.is_blocked(cell)


## 화면 좌표의 칸. 격자 밖이면 null
func cell_at(point: Vector2) -> Variant:
	var xform: Transform2D = _room.call("_view_transform")
	var cell := IsoGrid.local_to_cell(xform.affine_inverse() * (point - _room.global_position))
	return cell if IsoGrid.in_bounds(cell) and _room.get_global_rect().has_point(point) else null


## 방 화면의 점에 있는 엔티티 id. 보이는 것을 먼저 고르고, 없으면 어둠에 묻힌 것도 고른다.
## 어두운 칸에 놓은 것을 다시 옮길 수 있어야 한다
func entity_near(point: Vector2) -> String:
	var id := _room.entity_at(point)
	return id if not id.is_empty() else _room.entity_at(point, true)


## 화면 좌표에 있는 것. {id, prop: 장식이면 참}. 없으면 빈 사전
func hit(point: Vector2) -> Dictionary:
	if not _room.get_global_rect().has_point(point) or covers_room():
		return {}
	var id := entity_near(point - _room.global_position)
	if not id.is_empty():
		return {"id": id, "prop": false}
	var xform: Transform2D = _room.call("_view_transform")
	var local := xform.affine_inverse() * (point - _room.global_position)
	var best: Dictionary = {}
	var best_depth := -1
	for value: Variant in props():
		var prop := Protocol.as_dict(value).duplicate()
		prop["cell"] = IsoGrid.parse_cell(prop.get("cell"))
		if prop["cell"] is Vector2i and PropBounds.of_prop(prop).has_point(local):
			var cell: Vector2i = prop["cell"]
			if IsoGrid.depth(cell) > best_depth:
				best_depth = IsoGrid.depth(cell)
				best = {"id": prop.get("id"), "prop": true}
	return best


## 칸 마름모의 화면 좌표
func diamond(cell: Vector2i) -> PackedVector2Array:
	var xform: Transform2D = _room.call("_view_transform")
	return xform.translated(_room.global_position) * IsoGrid.diamond(cell)


## 그릴 것이 다 준비될 때까지 기다린다.
func settle() -> void:
	var quiet := 0.0
	while quiet < QUIET:
		await get_tree().process_frame
		quiet = quiet + get_process_delta_time() if _drawn() else 0.0


## 몸과 얼굴 초상을 다 구웠는가. 얼굴(`Faces`)은 무대 밖에 하나만 있어 따로 본다
func _drawn() -> bool:
	return Faces.shared(get_tree()).baker.is_idle() and _baked(_boot)


func _baked(node: Node) -> bool:
	if node is Look3DSprites and not (node as Look3DSprites).is_ready():
		return false
	for child: Node in node.get_children():
		if not _baked(child):
			return false
	return true


func _show_parts(hide: Array) -> void:
	for part: String in LAYOUT.HIDES:
		if hide.has(part) or _hidden.has(part):
			for node: CanvasItem in _parts(part):
				node.visible = not hide.has(part)
	_hidden = hide.duplicate()


func _parts(part: String) -> Array[CanvasItem]:
	var out: Array[CanvasItem] = []
	var paths: Array[String] = []
	match part:
		LAYOUT.HIDE_HUD:
			paths = ["Hud", "HudSeparator"]
		LAYOUT.HIDE_MAP:
			paths = ["MainArea/MapCorner"]
		LAYOUT.HIDE_LIST:
			paths = ["MainArea/ListHandle"]
		LAYOUT.HIDE_LOG:
			# 대화 창이 로그를 덮는 동안 로그의 줄을 대신 보이는 소식 줄도 함께 숨긴다
			paths = ["LogSeparator", "EventLog", "MainArea/DialogueModal/DialogueNews"]
		LAYOUT.HIDE_BUTTONS:
			paths = ["SocialBar", "ChatBar"]
	for path: String in paths:
		out.append(_main.get_node(path) as CanvasItem)
	return out
