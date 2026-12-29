extends SceneTree

## NPC 그림 굽기(item 174): `resources/looks/npc_looks.json` 의 NPC 마다 플레이어와 같은 3D 굽기(`Look3DBaker`)로 방·전투
## 서기 그림을 구워 `assets/npc_sheets/<열쇠>.png` 한 장에 담고, 열쇠 → 경로 표(`scripts/room/npc_sheet_paths.gd`)를 쓴다.
## 창이 있어야 그린다(헤드리스 아님). 보통은 `bash scripts/dev/bake-npc.sh [열쇠...]` 로 돌린다(임포트까지 한다).
##
##   godot --path godot --script res://tools/npc_bake/npc_bake.gd -- [열쇠...]
##
## 열쇠를 주면 그것만 다시 굽고, 안 주면 데이터의 모두를 굽는다. 3D 자산(`assets/look3d`)이 없으면 실패한다.

const TIMEOUT_FRAMES := 1800
const PoseBaker := preload("res://tools/npc_bake/pose_baker.gd")


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var errors := NpcLooks.errors()
	if not errors.is_empty():
		for line: String in errors:
			printerr("데이터 오류: %s" % line)
		quit(1)
		return
	var wanted: Array[String] = []
	var poses_only := false
	for arg: String in OS.get_cmdline_user_args():
		if arg == "--poses":
			poses_only = true
		else:
			wanted.append(arg)
	var keys := NpcLooks.keys()
	for key: String in wanted:
		if not keys.has(key):
			printerr("데이터에 없는 열쇠: %s" % key)
			quit(1)
			return
	if wanted.is_empty():
		wanted = keys
	var baker := Look3DBaker.new()
	baker.cache_enabled = false
	root.add_child(baker)
	for key: String in wanted:
		if not poses_only and not await _bake(baker, key):
			quit(1)
			return
		if not await _bake_poses(key):
			quit(1)
			return
	_write_paths(keys)
	print("경로 표 %d개: %s" % [keys.size(), NpcLooks.PATHS_FILE])
	quit(0)


## 자세 그림(`NpcLooks.poses_of`). 자세마다 한 장(`NpcLooks.pose_path_of`)
func _bake_poses(key: String) -> bool:
	var poses := NpcLooks.poses_of(key)
	if poses.is_empty():
		return true
	var spec := Look3DParts.resolve(NpcLooks.figure_of(key))
	var baker := PoseBaker.new()
	for value: Variant in poses:
		var pose := Protocol.as_string(value)
		var props := Protocol.as_array(Protocol.as_dict(poses[value]).get("props"))
		var image: Image = await baker.bake(root, spec, pose, props)
		if image == null:
			printerr("%s: %s 자세를 굽지 못했다" % [key, pose])
			return false
		var path := NpcLooks.pose_path_of(key, pose)
		if image.save_png(ProjectSettings.globalize_path(path)) != OK:
			printerr("%s: 저장 실패 %s" % [key, path])
			return false
		print("%s@%s → %s (%dx%d)" % [key, pose, path, image.get_width(), image.get_height()])
	return true


func _bake(baker: Look3DBaker, key: String) -> bool:
	var spec := Look3DParts.resolve(NpcLooks.figure_of(key))
	if spec.is_empty():
		printerr("%s: 3D 자산이 없다(assets/look3d)" % key)
		return false
	var sheet := Image.create(NpcSheet.sheet_size().x, NpcSheet.sheet_size().y, false, Image.FORMAT_RGBA8)
	for set_name: String in NpcSheet.SETS:
		var rows := baker.rows_of(set_name, spec)
		var frames := 0
		while rows.is_empty():
			await process_frame
			frames += 1
			if frames > TIMEOUT_FRAMES:
				printerr("%s: %s 굽기가 끝나지 않는다" % [key, set_name])
				return false
			rows = baker.rows_of(set_name, spec)
		# 다 그린 줄은 곧바로 읽는다. 기다리면 굽기가 그림을 읽어 가며 뷰포트를 버린다
		var cell := NpcSheet.cell_of(set_name)
		var first := Look3DBaker.columns_of(set_name, "idle").x
		for row: int in rows.size():
			var image := rows[row].get_image()
			image.convert(Image.FORMAT_RGBA8)
			for frame: int in NpcSheet.FRAMES:
				var from := Rect2i((first + frame) * cell.x, 0, cell.x, cell.y)
				var to := NpcSheet.region_of(set_name, row, frame).position
				sheet.blit_rect(image, from, Vector2i(to))
	var path := NpcLooks.path_of(key)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path).get_base_dir())
	var saved := sheet.save_png(ProjectSettings.globalize_path(path))
	if saved != OK:
		printerr("%s: 저장 실패 %s (%d)" % [key, path, saved])
		return false
	print("%s → %s (%dx%d)" % [key, path, sheet.get_width(), sheet.get_height()])
	return true


func _write_paths(keys: Array[String]) -> void:
	var lines: Array[String] = [
		"class_name NpcSheetPaths",
		"extends RefCounted",
		"",
		"## 자동 생성: `tools/npc_bake/npc_bake.gd` 가 `resources/looks/npc_looks.json` 을 읽어 쓴다. 손으로 고치지 않는다.",
		"## 그림 열쇠 → 미리 구운 그림(`NpcSheet` 짜임). `EntitySprites.PATHS` 가 이 표다.",
		"",
		"const PATHS: Dictionary = {",
	]
	for key: String in keys:
		lines.append("\t\"%s\": \"%s\"," % [key, NpcLooks.path_of(key)])
	lines.append("}")
	lines.append("")
	lines.append("## 그림 열쇠 → 자세 → 미리 구운 자세 그림(`NpcPoses` 짜임)")
	lines.append("const POSES: Dictionary = {")
	for key: String in keys:
		var poses := NpcLooks.poses_of(key)
		if poses.is_empty():
			continue
		var pairs: Array[String] = []
		for pose: Variant in poses:
			pairs.append("\"%s\": \"%s\"" % [pose, NpcLooks.pose_path_of(key, Protocol.as_string(pose))])
		lines.append("\t\"%s\": {%s}," % [key, ", ".join(pairs)])
	lines.append("}")
	lines.append("")
	var file := FileAccess.open(NpcLooks.PATHS_FILE, FileAccess.WRITE)
	if file == null:
		printerr("경로 표를 쓰지 못했다: %s" % NpcLooks.PATHS_FILE)
		return
	file.store_string("\n".join(lines))
	file.close()
