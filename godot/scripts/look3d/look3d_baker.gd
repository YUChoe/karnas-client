class_name Look3DBaker
extends Node

## 외형 굽기(design 5.2, tasks 4.2). 외형이 처음 보일 때 (방향 x 장면) 그림을 한 번 그려 텍스처로 둔다.
##
## - 장면 묶음(`LAYOUTS`): 방은 대각선 4방향 x(걷기 6, 서기 2, 쉬기 1), 전투는 남동·남서 x(서기 2, 공격 4,
##   맞음 2, 쓰러짐 2). 전투 동작은 전투 화면에서만 굽는다
## - 여러 프레임에 나눈다: 프레임마다 인물을 `BUILD_BUDGET_MS` 만큼만 짓고, 다 지으면 한 프레임에 한 방향(줄)씩
##   그린다. 줄마다 뷰포트가 하나이고 세계(World3D)는 함께 쓰므로 인물은 장면 수만큼만 짓고 돌려 세운다
## - GPU 에서 읽어 오지 않는다: 다 그린 뷰포트는 멈춰 두고 그 텍스처를 그대로 그린다
## - 외형 열쇠별로 `user://` 에 캐시한다(`Look3DBakeCache`). 캐시에 쓰려고 읽어 오는 일은 굽기가 없는 프레임에
##   한 묶음씩 하고, 읽은 뒤에는 뷰포트를 버리고 그 그림을 텍스처로 쓴다. 다음 접속부터는 굽지 않는다

signal sheet_ready(key: String)

const ROOM := "room"
const COMBAT := "combat"
## 묶음 → 줄(대각선 번호, `Look3DStudio.DIAGONALS`)과 칸([역할, 장 수, 장 양옆 빈 칸 수(없으면 0)]).
## 쓰러짐은 누운 몸이 칸 너비를 넘으므로 장마다 양옆을 한 칸씩 비우고 세 칸 너비로 그린다
const LAYOUTS := {
	ROOM: {"rows": [0, 1, 2, 3], "cols": [["walk", 6], ["idle", 2], ["rest", 1]]},
	COMBAT: {"rows": [0, 1], "cols": [["idle", 2], ["attack", 4], ["hit", 2], ["death", 2, 1]]},
}
## 한 프레임에 인물을 짓는 데 쓸 시간(ms). 적어도 하나는 짓는다
const BUILD_BUDGET_MS := 6.0
## 메모리에 둘 묶음 수. 넘으면 오래 쓰지 않은 것부터 버린다
const LIMIT := 40

## 묶음 열쇠 → {set, spec, rows: Array[Texture2D], ready, used, viewports}
var _sheets: Dictionary = {}
var _queue: Array[String] = []
var _job: Dictionary = {}
var _save_queue: Array[String] = []
var cache_enabled := true
## 측정: 구운 묶음 수와 굽기에 쓴 시간(ms, 짓기·그리기 프레임 합), 캐시에서 읽은 수
var bake_count := 0
var bake_ms := 0.0
var cache_hits := 0


## 묶음 열쇠. spec 은 `Look3DParts.resolve` 결과
static func key_of(set_name: String, spec: Dictionary) -> String:
	return "%s#%s" % [set_name, Protocol.as_string(spec.get("key"))]


## 다 구운 줄 텍스처들(`LAYOUTS` 의 줄 순서). 아직이면 빈 배열이고 굽기를 건다
func rows_of(set_name: String, spec: Dictionary) -> Array[Texture2D]:
	var out: Array[Texture2D] = []
	if spec.is_empty() or not LAYOUTS.has(set_name):
		return out
	var key := key_of(set_name, spec)
	var sheet: Dictionary = _sheets.get(key, {})
	if sheet.is_empty():
		sheet = {"set": set_name, "spec": spec, "rows": [], "ready": false, "used": 0, "viewports": []}
		_sheets[key] = sheet
		_queue.append(key)
	sheet["used"] = Engine.get_process_frames()
	if Protocol.as_bool(sheet.get("ready")):
		out.assign(sheet["rows"])
	return out


func is_idle() -> bool:
	return _job.is_empty() and _queue.is_empty() and _save_queue.is_empty()


func size() -> int:
	return _sheets.size()


## 묶음에서 역할의 첫 장(가운데 칸)과 장 수. 장 사이 간격은 1 + 2 x `pad_of`
static func columns_of(set_name: String, role: String) -> Vector2i:
	var start := 0
	for value: Variant in Protocol.as_array(Protocol.as_dict(LAYOUTS.get(set_name)).get("cols")):
		var col: Array = value
		var pad := _pad(col)
		if col[0] == role:
			return Vector2i(start + pad, int(col[1]))
		start += int(col[1]) * (1 + 2 * pad)
	return Vector2i(-1, 0)


## 역할의 장 양옆 빈 칸 수
static func pad_of(set_name: String, role: String) -> int:
	for value: Variant in Protocol.as_array(Protocol.as_dict(LAYOUTS.get(set_name)).get("cols")):
		var col: Array = value
		if col[0] == role:
			return _pad(col)
	return 0


static func column_count(set_name: String) -> int:
	var total := 0
	for value: Variant in Protocol.as_array(Protocol.as_dict(LAYOUTS.get(set_name)).get("cols")):
		var col: Array = value
		total += int(col[1]) * (1 + 2 * _pad(col))
	return total


static func _pad(col: Array) -> int:
	return int(col[2]) if col.size() > 2 else 0


## 역할의 i 번째 장을 동작의 어느 순간(0~1)으로 굽는가. 반복 동작은 고르게, 쓰러짐은 끝으로 모인다
static func sample_t(role: String, index: int, count: int) -> float:
	if Look3DAssets.LOOPED_ANIMS.has(role):
		return float(index) / float(count)
	if role == "death":
		return float(index + 1) / float(count)
	return (index + 0.5) / float(count)


func _process(_delta: float) -> void:
	if not _job.is_empty():
		_step()
	elif not _save_queue.is_empty():
		_save(_save_queue.pop_front())
	elif not _queue.is_empty():
		_start(_queue.pop_front())


func _start(key: String) -> void:
	var sheet: Dictionary = _sheets.get(key, {})
	if sheet.is_empty():
		return
	var set_name := Protocol.as_string(sheet.get("set"))
	var rows := Protocol.as_array(Protocol.as_dict(LAYOUTS[set_name]).get("rows"))
	if cache_enabled:
		var images := Look3DBakeCache.load_rows(key, rows.size())
		if not images.is_empty():
			var textures: Array[Texture2D] = []
			for image: Image in images:
				textures.append(ImageTexture.create_from_image(image))
			_finish(key, textures)
			cache_hits += 1
			return
	var cols := column_count(set_name)
	var viewports: Array[SubViewport] = []
	var world: World3D = null
	for row: int in rows.size():
		var viewport := Look3DStudio.make_viewport(1, cols, world)
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(viewport)
		if world == null:
			world = viewport.find_world_3d()
		viewports.append(viewport)
	sheet["viewports"] = viewports
	# [역할, 동작 순간, 칸]
	var cells: Array[Array] = []
	for value: Variant in Protocol.as_array(Protocol.as_dict(LAYOUTS[set_name]).get("cols")):
		var col: Array = value
		var first := columns_of(set_name, String(col[0])).x
		for i: int in int(col[1]):
			cells.append([col[0], sample_t(String(col[0]), i, int(col[1])), first + i * (1 + 2 * _pad(col))])
	_job = {"key": key, "cells": cells, "chars": [], "row": -1, "rows": rows, "usec": 0}


## 굽기 한 걸음: 인물 짓기(시간 한도) 또는 한 줄 그리기
func _step() -> void:
	var started := Time.get_ticks_usec()
	var key := Protocol.as_string(_job.get("key"))
	var sheet: Dictionary = _sheets.get(key, {})
	var viewports: Array = sheet.get("viewports", [])
	if sheet.is_empty() or viewports.is_empty():
		_job = {}
		return
	var chars: Array = _job["chars"]
	var cells: Array = _job["cells"]
	var first: SubViewport = viewports[0]
	if chars.size() < cells.size():
		while chars.size() < cells.size():
			var cell: Array = cells[chars.size()]
			var character := Look3DCharacter.build(sheet["spec"])
			if character == null:
				_drop(key)
				_job = {}
				return
			first.add_child(character)
			character.position = Look3DStudio.cell_position(first, 0, int(cell[2]))
			character.pose(String(cell[0]), float(cell[1]))
			chars.append(character)
			if (Time.get_ticks_usec() - started) / 1000.0 >= BUILD_BUDGET_MS:
				break
	else:
		var row := int(_job["row"]) + 1
		var rows: Array = _job["rows"]
		if row >= rows.size():
			for character: Node in chars:
				character.queue_free()
			var textures: Array[Texture2D] = []
			for viewport: SubViewport in viewports:
				textures.append(viewport.get_texture())
			_job["usec"] = int(_job["usec"]) + Time.get_ticks_usec() - started
			bake_ms += int(_job["usec"]) / 1000.0
			bake_count += 1
			_job = {}
			_finish(key, textures)
			if cache_enabled:
				_save_queue.append(key)
			return
		var yaw := Look3DStudio.yaw_of(Look3DStudio.DIAGONALS[int(rows[row])])
		for character: Node3D in chars:
			character.rotation.y = yaw
		var viewport: SubViewport = viewports[row]
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		_job["row"] = row
	_job["usec"] = int(_job["usec"]) + Time.get_ticks_usec() - started


func _finish(key: String, textures: Array[Texture2D]) -> void:
	var sheet: Dictionary = _sheets.get(key, {})
	if sheet.is_empty():
		return
	sheet["rows"] = textures
	sheet["ready"] = true
	_evict()
	sheet_ready.emit(key)


## 캐시에 쓰고, 읽어 온 그림으로 바꿔 뷰포트를 버린다(굽기가 없는 프레임에 한 묶음)
func _save(key: String) -> void:
	var sheet: Dictionary = _sheets.get(key, {})
	var viewports: Array = sheet.get("viewports", [])
	if viewports.is_empty():
		return
	var images: Array[Image] = []
	var textures: Array[Texture2D] = []
	for viewport: SubViewport in viewports:
		var image := viewport.get_texture().get_image()
		if image == null:
			return
		images.append(image)
		textures.append(ImageTexture.create_from_image(image))
	Look3DBakeCache.save_rows(key, images)
	sheet["rows"] = textures
	for viewport: SubViewport in viewports:
		viewport.queue_free()
	sheet["viewports"] = []


func _evict() -> void:
	while _sheets.size() > LIMIT:
		var oldest := ""
		var oldest_frame := 1 << 62
		for key: Variant in _sheets:
			var sheet: Dictionary = _sheets[key]
			if not Protocol.as_bool(sheet.get("ready")) or (not _job.is_empty() and _job.get("key") == key):
				continue
			if int(sheet.get("used")) < oldest_frame:
				oldest_frame = int(sheet.get("used"))
				oldest = String(key)
		if oldest.is_empty():
			return
		_drop(oldest)


func _drop(key: String) -> void:
	var sheet: Dictionary = _sheets.get(key, {})
	for viewport: Variant in Protocol.as_array(sheet.get("viewports")):
		var node: Node = viewport
		node.queue_free()
	_sheets.erase(key)
	_queue.erase(key)
	_save_queue.erase(key)
