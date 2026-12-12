class_name Look3DBakeCache
extends RefCounted

## 굽기 그림의 `user://` 캐시(tasks 4.2.3). 다음 접속부터 같은 외형은 굽지 않는다.
##
## 폴더는 자산 판(`Look3DAssets.rev`)과 굽기 규격(`VERSION`, 묶음 표, 칸 크기)마다 다르다. 그래서 자산이나
## 굽기 방식이 바뀌면 옛 그림을 쓰지 않고, 옛 폴더는 `prune` 이 지운다. 파일 하나가 묶음 하나(줄 그림들)이고
## RGBA8 원본을 zstd 로 줄여 둔다(PNG 보다 쓰기·읽기가 빠르다).

const ROOT := "user://look3d/"
const VERSION := 1
const MAGIC := 0x4c4b3344
## 이만큼 넘으면 오래된 파일부터 지운다
const LIMIT := 200


static func folder() -> String:
	var layout := "%s|%s|%s" % [Look3DBaker.LAYOUTS, Look3DStudio.CELL, Look3DStudio.HEIGHT_PX]
	return ROOT + ("%s-%d-%s" % [Look3DAssets.rev(), VERSION, String.num_uint64(layout.hash(), 16)]).validate_filename() + "/"


static func path_of(key: String) -> String:
	return folder() + key.md5_text() + ".bin"


## 줄 그림들. 없거나 줄 수가 다르거나 깨졌으면 빈 배열
static func load_rows(key: String, rows: int) -> Array[Image]:
	var out: Array[Image] = []
	var path := path_of(key)
	if not FileAccess.file_exists(path):
		return out
	var file := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if file == null or file.get_32() != MAGIC or int(file.get_32()) != rows:
		return out
	for i: int in rows:
		var width := int(file.get_32())
		var height := int(file.get_32())
		var length := int(file.get_32())
		if width <= 0 or height <= 0 or length != width * height * 4:
			out.clear()
			return out
		var data := file.get_buffer(length)
		if data.size() != length:
			out.clear()
			return out
		out.append(Image.create_from_data(width, height, false, Image.FORMAT_RGBA8, data))
	return out


static func save_rows(key: String, images: Array[Image]) -> bool:
	DirAccess.make_dir_recursive_absolute(folder())
	var file := FileAccess.open_compressed(path_of(key), FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if file == null:
		return false
	file.store_32(MAGIC)
	file.store_32(images.size())
	for source: Image in images:
		var image := source
		if image.get_format() != Image.FORMAT_RGBA8:
			image = source.duplicate() as Image
			image.convert(Image.FORMAT_RGBA8)
		file.store_32(image.get_width())
		file.store_32(image.get_height())
		var data := image.get_data()
		file.store_32(data.size())
		file.store_buffer(data)
	file.close()
	return true


## 지금 폴더가 아닌 옛 폴더를 지우고, 지금 폴더는 `LIMIT` 개까지 남긴다(오래된 것부터 지움)
static func prune() -> void:
	if not DirAccess.dir_exists_absolute(ROOT):
		return
	var current := folder().trim_prefix(ROOT).trim_suffix("/")
	for dir: String in DirAccess.get_directories_at(ROOT):
		if dir != current:
			_remove_dir(ROOT + dir)
	var files: Array[Dictionary] = []
	if not DirAccess.dir_exists_absolute(folder()):
		return
	for name: String in DirAccess.get_files_at(folder()):
		files.append({"path": folder() + name, "time": FileAccess.get_modified_time(folder() + name)})
	if files.size() <= LIMIT:
		return
	files.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["time"]) < int(b["time"]))
	for i: int in files.size() - LIMIT:
		DirAccess.remove_absolute(Protocol.as_string(files[i]["path"]))


static func _remove_dir(path: String) -> void:
	for name: String in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path + "/" + name)
	DirAccess.remove_absolute(path)
