class_name LookBench
extends Control

## 외형 1단계 도형 그리기 측정 장면(spec.client.char-appearance, 2단계 시범 보고서 3.2 의 곁가지).
##
## 실제 `RoomView`·`CombatStage` 에 외형이 있는 플레이어 N 명을 세운다. 방에서는 0.4초마다 셋 중 한 명꼴로
## 한 칸씩 걷는다(`entity_move`). 화면은 매 프레임 다시 그리도록 맞추고, 2초 데운 뒤 `초` 동안 프레임 시간을 모은다.
## 인자: `lookbench=<room|combat>,<N>[,<초>][,preset][,still][,shapes][,nocache]`. preset 은 정해 둔 외형 여섯을
## 돌려 쓰고, still 은 걷지 않는다(캡처 비교). 3D 자산이 있으면 굽기 그림으로 그리고 굽기가 다 끝난 뒤 잰다.
## shapes 는 3D 를 끄고 1단계 도형으로, nocache 는 user:// 굽기 캐시를 쓰지 않는다(굽기 시간 측정).
## 전투에서는 0.8초마다 한 명꼴로 공격·맞음 동작을 건다.
## 결과는 표준 출력 `LOOK_BENCH {json}` 한 줄과 `out=<파일>`(줄 덧붙임), 웹은 `/result` 로 POST 한다.
##
## `tools/*` 는 내보내기에서 빠지므로 평소 빌드에는 없다. 편집기 실행 파일로는
## `godot --path godot res://tools/look_bench/look_bench.tscn -- lookbench=room,20,10` 처럼 띄운다.
## 내보낸 빌드로 잴 때는 `README.md` 의 순서를 따른다.

const WARM := 2.0
const ROOM_ID := "bench-room"
const PRESETS: Array[Dictionary] = [
	{"body": "body_1", "torso": "torso_tunic", "legs": "legs_trousers", "feet": "feet_shoes", "hair": "hair_short"},
	{"body": "body_2", "torso": "torso_vest", "arms": "arms_rolled", "hands": "hands_wraps", "legs": "legs_long_skirt",
		"feet": "feet_boots", "hair": "hair_braid", "torso_c": "cl_rust", "legs_c": "cl_navy", "hair_c": "hc_copper"},
	{"body": "body_1", "torso": "torso_jerkin", "legs": "legs_reinforced", "feet": "feet_boots", "hair": "hair_buzz",
		"beard": "beard_full", "skin": "skin_8"},
	{"body": "body_2", "torso": "torso_robe", "legs": "legs_robe", "feet": "feet_wraps", "hair": "hair_twin_buns",
		"torso_c": "cl_forest", "legs_c": "cl_forest", "skin": "skin_10", "hair_c": "hc_white"},
	{"body": "body_1", "torso": "torso_torn", "arms": "arms_bare", "legs": "legs_shorts", "feet": "feet_bare",
		"hair": "hair_none", "beard": "beard_stubble"},
	{"body": "body_2", "torso": "torso_padded", "legs": "legs_pleated_skirt", "feet": "feet_shoes", "hair": "hair_mane",
		"torso_c": "cl_ochre", "legs_c": "cl_wine", "hair_c": "hc_black", "skin": "skin_3"},
]

var _scene := "room"
var _count := 4
var _seconds := 10.0
var _preset := -1
var _still := false
var _shot := ""
var _out := ""
var _started := 0
var _ready_ms := -1.0
var _engine_ms := 0.0
var _page_ms := 0.0
var _phase := 0
var _elapsed := 0.0
var _move_left := 0.4
var _deltas: PackedFloat64Array = []
var _rng := RandomNumberGenerator.new()
var _state: GameStateStore = null
var _view: Control = null
var _cells: Dictionary = {}
var _cache_files_start := 0


static func _cache_files() -> int:
	var folder := Look3DBakeCache.folder()
	return DirAccess.get_files_at(folder).size() if DirAccess.dir_exists_absolute(folder) else 0


static func request() -> String:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("lookbench="):
			return arg.trim_prefix("lookbench=")
	if OS.has_feature("web"):
		var search := str(JavaScriptBridge.eval("window.location.search", true))
		var at := search.find("lookbench=")
		if at >= 0:
			return search.substr(at + 10).split("&")[0].uri_decode()
	return ""


func _ready() -> void:
	_started = Time.get_ticks_usec()
	_cache_files_start = _cache_files()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var parts := request().split(",")
	_scene = parts[0] if not parts[0].is_empty() else "room"
	_count = int(parts[1]) if parts.size() > 1 else 4
	_seconds = float(parts[2]) if parts.size() > 2 else 10.0
	_preset = 0 if parts.has("preset") else -1
	# still: 걷지 않는다(캡처 비교용)
	_still = parts.has("still")
	Look3DSprites.force_shapes = parts.has("shapes")
	Look3DSprites.use_cache = not parts.has("nocache")
	# assets: 도형으로 그리되 3D 자산(메시·텍스처·뼈대)을 모두 읽어 둔다(자산 상주 메모리 측정)
	if parts.has("assets"):
		Look3DSprites.force_shapes = true
		_load_all_assets()
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("shot="):
			_shot = arg.trim_prefix("shot=")
		elif arg.begins_with("out="):
			_out = arg.trim_prefix("out=")
	if not OS.has_feature("web"):
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_rng.seed = 135
	var translator := TranslatorService.new()
	add_child(translator)
	translator.load_translations()
	translator.set_locale("ko")
	_state = GameStateStore.new()
	add_child(_state)
	if _scene == "combat":
		_build_combat()
	else:
		_build_room(translator)


func _build_room(translator: TranslatorService) -> void:
	var view := RoomView.new()
	add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.bind(_state, translator)
	_view = view
	_state.apply_welcome({"features": ["room_cells"], "move_tick_ms": 300})
	_state.apply_player_state({"player": {"id": "me", "display_name": "하얀서리", "look": _look()}})
	var entities: Array = []
	_cells[Vector2i(4, 4)] = "me"
	for i: int in _count - 1:
		var cell := _free_cell()
		var id := "p%d" % i
		_cells[cell] = id
		entities.append({"id": id, "kind": "player", "name": {"en": "P%d" % i, "ko": "손님%d" % i},
			"cell": [cell.x, cell.y], "look": _look(), "sprite": "default/player"})
	_state.apply_room_info({"room": {"id": ROOM_ID, "x": 0, "y": 7, "room_type": "gate", "layout": {
		"version": 1, "size": [9, 9], "floor": "gate", "walls": {"style": "stone", "front": "low"},
		"exits": {"north": [4, 8], "east": [8, 4], "south": [4, 0]}, "blocked": [[0, 4]], "entry": [4, 4],
		"props": [{"id": "torch_l", "sprite": "prop/torch", "cell": [3, 0], "blocks": false}] + _pose_props()}},
		"self_cell": [4, 4], "time_of_day": "day", "entities": entities + _pose_npcs()})
	view.show_room()


## poses: 자세 NPC 넷과 그 가구(posture-text). 웹 빌드에서 서버 없이 자세 그림을 볼 때 쓴다
func _pose_props() -> Array:
	if not request().split(",").has("poses"):
		return []
	return [{"id": "cot_1", "sprite": "prop/cot_s", "cell": [2, 6], "blocks": false},
		{"id": "straw_mat_1", "sprite": "prop/straw_mat_e", "cell": [6, 6], "blocks": false},
		{"id": "long_bench_1", "sprite": "prop/long_bench_e", "cell": [2, 7], "blocks": true}]


func _pose_npcs() -> Array:
	if not request().split(",").has("poses"):
		return []
	var out: Array = []
	for row: Array in [["k", "monster/template_fort_soldier", "sit", [2, 6], ""],
			["w", "monster/template_fort_soldier", "lie", [6, 6], ""],
			["m1", "monster/template_mercenary", "sit", [3, 7], "long_bench_1"],
			["m2", "monster/template_mercenary", "hone", [5, 3], ""]]:
		var npc := {"id": row[0], "kind": "monster", "disposition": "friendly", "name": {"en": row[0], "ko": row[0]},
			"sprite": row[1], "pose": row[2], "cell": row[3]}
		if not str(row[4]).is_empty():
			npc["seat"] = row[4]
		out.append(npc)
	return out


func _build_combat() -> void:
	var stage := CombatStage.new()
	add_child(stage)
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view = stage
	var actors: Array[Dictionary] = []
	for i: int in 2:
		actors.append({"id": "rat%d" % i, "name": "작은 쥐", "enemy": true, "alive": true, "entity": {
			"id": "rat%d" % i, "kind": "monster", "disposition": "hostile", "sprite_template": "monster/template_small_rat"}})
	for i: int in _count:
		actors.append({"id": "p%d" % i, "name": "손님%d" % i, "enemy": false, "alive": i != 3, "is_me": i == 0,
			"entity": {"id": "p%d" % i, "kind": "player", "look": _look()}})
	stage.show_actors(actors, "p0")


func _look() -> Dictionary:
	if _preset >= 0:
		_preset += 1
		return PRESETS[(_preset - 1) % PRESETS.size()]
	return Looks.random_look(_rng)


func _free_cell() -> Vector2i:
	while true:
		var cell := Vector2i(_rng.randi_range(1, 7), _rng.randi_range(1, 7))
		if not _cells.has(cell) and cell != Vector2i(6, 6):
			return cell
	return Vector2i.ZERO


func _process(delta: float) -> void:
	if _view == null:
		return
	_view.queue_redraw()
	if _scene == "room" and not _still:
		_walk(delta)
	elif _scene == "combat" and not _still:
		_act(delta)
	match _phase:
		0:
			if not _looks_ready():
				return
			_ready_ms = (Time.get_ticks_usec() - _started) / 1000.0
			_engine_ms = Time.get_ticks_msec()
			if OS.has_feature("web"):
				_page_ms = float(str(JavaScriptBridge.eval("performance.now()", true)))
			_phase = 1
		1:
			_elapsed += delta
			if _elapsed >= WARM:
				_phase = 2
				_elapsed = 0.0
		2:
			_deltas.append(delta * 1000.0)
			_elapsed += delta
			if _elapsed >= _seconds:
				_phase = 3
				_finish()


func _looks_ready() -> bool:
	for node: Node in _view.get_children():
		if node is Look3DSprites and not (node as Look3DSprites).is_ready():
			return false
	return true


func _load_all_assets() -> void:
	for name: Variant in Protocol.as_dict(Look3DAssets.manifest().get("materials")):
		var info := Look3DAssets.material(String(name))
		for key: String in ["tex", "mask"]:
			if info.has(key):
				Look3DAssets.load_resource(Look3DAssets.ROOT + Protocol.as_string(info[key]))
	for value: Variant in Protocol.as_dict(Look3DAssets.manifest().get("parts")):
		for body: String in Look3DAssets.BODIES:
			for file: String in Look3DAssets.files_of(String(value), body):
				Look3DAssets.pieces(file)
	Look3DAssets.rig()


func _bake_stats() -> Dictionary:
	for node: Node in _view.get_children():
		if node is Look3DSprites:
			var looks := node as Look3DSprites
			return {"looks3d": looks.enabled, "bake_ms": snappedf(looks.baker.bake_ms, 0.1),
				"bakes": looks.baker.bake_count, "cache_hits": looks.baker.cache_hits}
	return {}


func _act(delta: float) -> void:
	_move_left -= delta
	if _move_left > 0.0:
		return
	_move_left = 0.8
	var stage := _view as CombatStage
	var actor := "p%d" % _rng.randi_range(0, _count - 1)
	stage.note_event("combat.attack_swing", {"actor_id": actor, "target_id": "rat0"})
	stage.note_event("combat.hit", {"actor_id": "rat0", "target_id": "p%d" % _rng.randi_range(0, _count - 1)})


func _walk(delta: float) -> void:
	_move_left -= delta
	if _move_left > 0.0:
		return
	_move_left = 0.4
	var moves: Array = []
	var steps: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for cell: Vector2i in _cells.keys():
		var id: String = _cells[cell]
		if id == "me" or _rng.randf() > 0.33:
			continue
		var to: Vector2i = cell + steps[_rng.randi_range(0, 3)]
		if to.x < 1 or to.y < 1 or to.x > 7 or to.y > 7 or _cells.has(to) or to == Vector2i(6, 6):
			continue
		_cells.erase(cell)
		_cells[to] = id
		moves.append({"entity_id": id, "from": [cell.x, cell.y], "to": [to.x, to.y]})
	if not moves.is_empty():
		_state.apply_entity_move({"room_id": ROOM_ID, "moves": moves, "tick_ms": 600})


func _finish() -> void:
	var sorted := _deltas.duplicate()
	sorted.sort()
	var total := 0.0
	for value: float in _deltas:
		total += value
	var frames := _deltas.size()
	var result := {
		"platform": "web" if OS.has_feature("web") else OS.get_name(), "scene": _scene, "n": _count,
		"frames": frames, "fps": snappedf(frames / maxf(total / 1000.0, 0.001), 0.1),
		"ms_avg": snappedf(total / maxi(frames, 1), 0.01), "ms_p50": snappedf(sorted[frames / 2], 0.01),
		"ms_p95": snappedf(sorted[int(frames * 0.95)], 0.01), "ms_max": snappedf(sorted[frames - 1], 0.01),
		"ready_ms": snappedf(_ready_ms, 0.1), "engine_ms": snappedf(_engine_ms, 0.1), "page_ms": snappedf(_page_ms, 0.1),
		"video_mb": snappedf(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, 0.1),
		"texture_mb": snappedf(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0, 0.1),
		"buffer_mb": snappedf(Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0, 0.1),
		"static_mb": snappedf(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, 0.1),
		"static_max_mb": snappedf(Performance.get_monitor(Performance.MEMORY_STATIC_MAX) / 1048576.0, 0.1),
		"draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"label": OS.get_environment("LOOK_BENCH_LABEL"),
	}
	result.merge(_bake_stats())
	# 웹 굽기 캐시 확인: user:// 가 IndexedDB 에 남는가, 시작할 때와 끝날 때 캐시 파일 수
	result["userfs_persistent"] = OS.is_userfs_persistent()
	result["cache_files_start"] = _cache_files_start
	result["cache_files_end"] = _cache_files()
	var text := JSON.stringify(result)
	print("LOOK_BENCH " + text)
	if not _shot.is_empty():
		get_viewport().get_texture().get_image().save_png(_shot)
	if not _out.is_empty():
		var file := FileAccess.open(_out, FileAccess.READ_WRITE if FileAccess.file_exists(_out) else FileAccess.WRITE)
		file.seek_end()
		file.store_line(text)
		file.close()
	if OS.has_feature("web"):
		JavaScriptBridge.eval("fetch('/result', {method: 'POST', body: %s})" % JSON.stringify(text), true)
	else:
		get_tree().quit()
