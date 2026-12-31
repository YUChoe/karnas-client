extends SceneTree

## NPC 그림 굽기(item 174): `resources/looks/npc_looks.json` 의 NPC 마다 플레이어와 같은 3D 굽기(`Look3DBaker`)로 방·전투
## 서기 그림을 구워 `assets/npc_sheets/<열쇠>.png` 한 장에 담고, 열쇠 → 경로 표(`scripts/room/npc_sheet_paths.gd`)를 쓴다.
## 창이 있어야 그린다(헤드리스 아님). 보통은 `bash scripts/dev/bake-npc.sh [열쇠...]` 로 돌린다(임포트까지 한다).
##
##   godot --path godot --script res://tools/npc_bake/npc_bake.gd -- [열쇠...]
##
## 얼굴 초상(`assets/npc_sheets/<열쇠>@face.webp`)도 함께 굽는다. `--faces` 를 주면 얼굴만 굽는다.
##
## 열쇠를 주면 그것만 다시 굽고, 안 주면 데이터의 모두를 굽는다. 3D 자산(`assets/look3d`)이 없으면 실패한다.

const TIMEOUT_FRAMES := 1800
const PoseBaker := preload("res://tools/npc_bake/pose_baker.gd")
## 얼굴은 손실 압축으로 임포트한다(무손실의 4분의 1 크기). 나머지 설정은 임포트가 채운다
const FACE_IMPORT := "[remap]\n\nimporter=\"texture\"\n\n[params]\n\ncompress/mode=1\ncompress/lossy_quality=0.85\n"
const FIGURES_PATH := "res://resources/looks/figure_props.json"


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
	var faces_only := false
	for arg: String in OS.get_cmdline_user_args():
		if arg == "--poses":
			poses_only = true
		elif arg == "--faces":
			faces_only = true
		elif arg == "--figures":
			quit(0 if await _bake_figures() else 1)
			return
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
		if not poses_only and not await _bake_face(baker, key):
			quit(1)
			return
		if faces_only:
			continue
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


## 다 그려진 묶음의 줄들. 끝나지 않으면 빈 목록
func _rows(baker: Look3DBaker, set_name: String, spec: Dictionary, key: String) -> Array[Texture2D]:
	var rows := baker.rows_of(set_name, spec)
	var frames := 0
	while rows.is_empty():
		await process_frame
		frames += 1
		if frames > TIMEOUT_FRAMES:
			printerr("%s: %s 굽기가 끝나지 않는다" % [key, set_name])
			break
		rows = baker.rows_of(set_name, spec)
	return rows


## 얼굴 초상(`Faces`). 플레이어의 얼굴과 같은 규격이다
func _bake_face(baker: Look3DBaker, key: String) -> bool:
	var spec := Look3DParts.resolve(NpcLooks.figure_of(key))
	if spec.is_empty():
		printerr("%s: 3D 자산이 없다(assets/look3d)" % key)
		return false
	var rows := await _rows(baker, Look3DBaker.FACE, spec, key)
	if rows.is_empty():
		return false
	var path := ProjectSettings.globalize_path(NpcLooks.face_path_of(key))
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if rows[0].get_image().save_webp(path) != OK:
		printerr("%s: 얼굴 저장 실패 %s" % [key, path])
		return false
	if not FileAccess.file_exists(path + ".import"):
		var file := FileAccess.open(path + ".import", FileAccess.WRITE)
		file.store_string(FACE_IMPORT)
		file.close()
	print("%s 얼굴 → %s" % [key, path.get_file()])
	return true


func _bake(baker: Look3DBaker, key: String) -> bool:
	var spec := Look3DParts.resolve(NpcLooks.figure_of(key))
	if spec.is_empty():
		printerr("%s: 3D 자산이 없다(assets/look3d)" % key)
		return false
	var sheet := Image.create(NpcSheet.sheet_size().x, NpcSheet.sheet_size().y, false, Image.FORMAT_RGBA8)
	for set_name: String in NpcSheet.SETS:
		var rows := await _rows(baker, set_name, spec, key)
		if rows.is_empty():
			return false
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


## 배경 사람 사물 그림(`resources/looks/figure_props.json`): 외형을 자세로 구워 바탕 그림 위에 얹고
## `assets/figures/<이름>_<방향>.png` 를 쓴다. 칸 가운데는 사물 그림 아래 가운데에서 `KenneyArt.FOOT_ABOVE_BOTTOM` 위이고,
## 화면 1px 은 그림 `1 / (DRAW_SCALE x scale)` px 다(`KenneyArt.draw_rect`)
func _bake_figures() -> bool:
	var data := Protocol.as_dict(JSON.parse_string(FileAccess.get_file_as_string(FIGURES_PATH)))
	var props := Protocol.as_dict(data.get("props"))
	var baker := PoseBaker.new()
	for name: Variant in props:
		var entry := Protocol.as_dict(props[name])
		var role := Protocol.as_dict(Protocol.as_dict(NpcLooks.data().get("roles")).get(Protocol.as_string(entry.get("role"))))
		var look: Dictionary = Protocol.as_dict(role.get("look")).duplicate()
		look.merge(Protocol.as_dict(entry.get("look")), true)
		var gear := Protocol.as_dict(entry.get("gear", role.get("gear")))
		var spec := Look3DParts.resolve(LookLayers.figure(Looks.normalize(look), gear))
		var pose := Protocol.as_string(entry.get("pose"))
		var sheet: Image = await baker.bake(root, spec, pose, Protocol.as_array(entry.get("props")))
		if sheet == null:
			printerr("%s: 굽지 못했다" % name)
			return false
		var ref := Protocol.as_string(entry.get("ref"))
		var dirs := Protocol.as_dict(entry.get("dirs"))
		for dir: Variant in dirs:
			var image := _figure_on_base(sheet, pose, entry, Protocol.as_dict(dirs[dir]), Protocol.as_string(dir))
			var path := "res://assets/" + ref + "_" + Protocol.as_string(KenneyArt.FILE_DIR.get(dir)) + ".png"
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path).get_base_dir())
			if image.save_png(ProjectSettings.globalize_path(path)) != OK:
				printerr("%s: 저장 실패 %s" % [name, path])
				return false
			print("%s_%s → %s" % [name, dir, path])
	for facing: String in ["s", "e"]:
		var planks: Image = await baker.bake_planks(root, facing)
		var plank_path := "res://assets/figures/plankScreen_%s.png" % KenneyArt.FILE_DIR[facing]
		if planks.save_png(ProjectSettings.globalize_path(plank_path)) != OK:
			printerr("판자 가림막 저장 실패 %s" % plank_path)
			return false
		print("plank_screen_%s → %s" % [facing, plank_path])
	return true


func _figure_on_base(sheet: Image, pose: String, entry: Dictionary, place: Dictionary, dir: String) -> Image:
	var scale := Protocol.as_float(entry.get("scale"), 1.0)
	var per_px := 1.0 / (KenneyArt.DRAW_SCALE * scale)
	var base_ref := Protocol.as_string(entry.get("base"))
	var image: Image = null
	if not base_ref.is_empty():
		var base := KenneyArt.texture_of(base_ref, dir)
		image = base.get_image() if base != null else null
	if image == null:
		image = Image.create(192, 384, false, Image.FORMAT_RGBA8)
	image.convert(Image.FORMAT_RGBA8)
	if image.is_compressed():
		image.decompress()
	var frame := sheet.get_region(Rect2i(NpcPoses.region_of(pose, Protocol.as_int(place.get("row")), 0)))
	var size := Vector2(Look3DSprites.SIZE.x * NpcPoses.wide_of(pose), Look3DSprites.SIZE.y)
	frame.resize(roundi(size.x * per_px), roundi(size.y * per_px), Image.INTERPOLATE_LANCZOS)
	var offset_list := Protocol.as_array(place.get("offset"))
	var offset := Vector2(Protocol.as_float(offset_list[0]), Protocol.as_float(offset_list[1])) if offset_list.size() == 2 else Vector2.ZERO
	var raise := Protocol.as_float(NpcPoses.spec_of(pose).get("raise"))
	var lift := Protocol.as_float(place.get("lift"))
	# 화면에서 몸 그림의 왼쪽 위 = 칸 가운데 + offset - (폭/2, 높이 - FOOT/2 - raise + lift) (`NpcPoses.draw`)
	var screen := offset - Vector2(size.x * 0.5, size.y - Look3DStudio.FOOT * 0.5 - raise + lift)
	var foot := Vector2(image.get_width() * 0.5, image.get_height() - KenneyArt.FOOT_ABOVE_BOTTOM / KenneyArt.DRAW_SCALE)
	var at := Vector2i((foot + screen * per_px).round())
	image.blend_rect(frame, Rect2i(Vector2i.ZERO, frame.get_size()), at)
	return image
