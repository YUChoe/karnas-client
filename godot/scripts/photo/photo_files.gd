extends RefCounted

## 포토 폴더의 장면·목록·배치·그림 파일. 폴더는 띄우는 쪽이 환경 변수로 준다. 없으면 모두 비어 있다.
##
##   scenes/<장면>.json           기록한 장면. `_` 로 시작하는 것은 목록과 콘텐츠 묶음이다
##   layouts/<장면>/<배치>.json   손으로 고친 배치. 장면을 다시 기록해도 남는다
##   shots/                      찍은 그림

const FOLDER_ENV := "KARNAS_PHOTO_DIR"
const SHOOT_ENV := "KARNAS_PHOTO_SHOOT"


static func folder() -> String:
	return OS.get_environment(FOLDER_ENV).replace("\\", "/").trim_suffix("/")


static func read(path: String) -> Dictionary:
	if folder().is_empty() or not FileAccess.file_exists(path):
		return {}
	return Protocol.as_dict(JSON.parse_string(FileAccess.get_file_as_string(path)))


static func scene_path(scene: String) -> String:
	return "%s/scenes/%s.json" % [folder(), scene]


static func layout_path(scene: String, layout: String) -> String:
	return "%s/layouts/%s/%s.json" % [folder(), scene, layout]


## 장면 이름 → 제목. 장면 파일의 `order` 순서다
static func scenes() -> Dictionary:
	var found: Array[Dictionary] = []
	for file: String in _json_names(folder() + "/scenes"):
		if not file.begins_with("_"):
			var doc := read(scene_path(file))
			found.append({"name": file, "title": Protocol.as_string(doc.get("title"), file),
				"order": Protocol.as_int(doc.get("order"), 999)})
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return Protocol.as_int(a["order"]) < Protocol.as_int(b["order"]))
	var out: Dictionary = {}
	for entry: Dictionary in found:
		out[entry["name"]] = entry["title"]
	return out


static func layouts(scene: String) -> PackedStringArray:
	return _json_names("%s/layouts/%s" % [folder(), scene])


static func catalog() -> Dictionary:
	return read(scene_path("_catalog"))


static func crops() -> Dictionary:
	return read(scene_path("_crops"))


## 콘텐츠 묶음의 조각 메시지들
static func content(bundle: String, version: String) -> Array:
	return Protocol.as_array(read(scene_path("_content/%s-%s" % [bundle, version.left(12)])).get("chunks"))


static func save_layout(scene: String, layout: String, doc: Dictionary) -> bool:
	var path := layout_path(scene, layout)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	return file != null and file.store_string(JSON.stringify(doc, "  ") + "\n")


## 지우지 않고 휴지통으로 보낸다
static func remove_layout(scene: String, layout: String) -> bool:
	return OS.move_to_trash(layout_path(scene, layout)) == OK


static func shots_folder() -> String:
	return folder() + "/shots"


static func _json_names(path: String) -> PackedStringArray:
	var out := PackedStringArray()
	if folder().is_empty() or not DirAccess.dir_exists_absolute(path):
		return out
	for file: String in DirAccess.get_files_at(path):
		if file.ends_with(".json"):
			out.append(file.trim_suffix(".json"))
	out.sort()
	return out
