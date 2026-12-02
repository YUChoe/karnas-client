class_name ContentCache
extends RefCounted

## 받은 콘텐츠 묶음의 로컬 사본.
##
## `user://content/<묶음>.json` 에 서버가 해시한 정규화 바이트를 그대로 두고,
## `manifest.json` 에 묶음마다 버전(SHA-256)과 형식 번호를 적는다. 쓸 때는 임시
## 파일에 쓴 뒤 이름을 바꿔 교체한다. 쓰다 끊겨도 옛 사본이나 임시 파일만 남는다.
##
## 기동 때 사본의 SHA-256 을 다시 재 기록된 버전과 같을 때만 쓴다. 다르면 사본을
## 지운다. 다음 접속에서 다시 받는다.
##
## `OS.is_userfs_persistent()` 가 거짓이면(웹에서 IndexedDB 를 못 쓸 때) 파일을 쓰지
## 않고 이번 실행 동안 메모리에만 둔다.

const DEFAULT_DIR := "user://content"
const MANIFEST_FILE := "manifest.json"
const TEMP_SUFFIX := ".tmp"

var directory := DEFAULT_DIR
var persistent := true

## 묶음 이름 → {version, format, entries}
var _bundles: Dictionary = {}


func _init(dir_path: String = DEFAULT_DIR, is_persistent: bool = OS.is_userfs_persistent()) -> void:
	directory = dir_path
	persistent = is_persistent


func has_bundle(bundle_name: String) -> bool:
	return _bundles.has(bundle_name)


func version_of(bundle_name: String) -> String:
	return Protocol.as_string(Protocol.as_dict(_bundles.get(bundle_name)).get("version"))


func entries_of(bundle_name: String) -> Dictionary:
	return Protocol.as_dict(Protocol.as_dict(_bundles.get(bundle_name)).get("entries"))


func bundle_names() -> Array:
	return _bundles.keys()


## 디스크 사본을 읽어 검증한다. 통과한 묶음 이름 목록을 돌려준다.
##
## 버전이 맞지 않거나 해석할 수 없는 사본은 지우고 기록에서도 뺀다.
func load_all() -> Array[String]:
	_bundles = {}
	var loaded: Array[String] = []
	if not persistent:
		return loaded

	var records := _read_manifest()
	var changed := false
	for key: Variant in records.keys():
		var bundle_name := str(key)
		var record := Protocol.as_dict(records[key])
		var version := Protocol.as_string(record.get("version"))
		var format := Protocol.as_int(record.get("format"), -1)
		var reason := _check_record(bundle_name, version, format)
		var result: Dictionary = {}
		if reason.is_empty():
			var bytes := FileAccess.get_file_as_bytes(_bundle_path(bundle_name))
			result = ContentBundle.verify_bytes(bundle_name, version, bytes)
			reason = Protocol.as_string(result.get("error"))
		if not reason.is_empty():
			push_warning("콘텐츠 캐시 %s 를 버립니다: %s (기록 %s)" % [
				bundle_name, reason, version.substr(0, 12)])
			_remove_file(_bundle_path(bundle_name))
			records.erase(key)
			changed = true
			continue
		_bundles[bundle_name] = {
			"version": version, "format": format, "entries": result.get("entries"),
		}
		loaded.append(bundle_name)

	if changed:
		_write_manifest(records)
	return loaded


## 검증을 마친 사본을 저장한다. 디스크에 쓰지 못해도 메모리 사본은 남는다.
func store(bundle_name: String, version: String, format: int,
		bytes: PackedByteArray, entries: Dictionary) -> bool:
	if not ContentBundle.is_known(bundle_name):
		push_warning("모르는 묶음은 저장하지 않습니다: %s" % bundle_name)
		return false
	_bundles[bundle_name] = {"version": version, "format": format, "entries": entries}
	if not persistent:
		return true

	if not _ensure_dir():
		return false
	if not _write_atomic(_bundle_path(bundle_name), bytes):
		return false
	var records := _read_manifest()
	records[bundle_name] = {"version": version, "format": format}
	return _write_manifest(records)


## 기록과 사본을 모두 지운다. 테스트와 수동 정리에 쓴다.
func clear() -> void:
	_bundles = {}
	if not persistent:
		return
	for bundle_name: String in ContentBundle.KEY_RULES:
		_remove_file(_bundle_path(bundle_name))
		_remove_file(_bundle_path(bundle_name) + TEMP_SUFFIX)
	_remove_file(directory.path_join(MANIFEST_FILE))
	# 비어 있을 때만 지워진다
	DirAccess.remove_absolute(directory)


func _check_record(bundle_name: String, version: String, format: int) -> String:
	if not ContentBundle.is_known(bundle_name):
		return "unknown_bundle"
	if format != ContentBundle.FORMAT:
		return "unknown_format"
	if version.length() != 64:
		return "bad_version"
	if not FileAccess.file_exists(_bundle_path(bundle_name)):
		return "missing_file"
	return ""


func _bundle_path(bundle_name: String) -> String:
	return directory.path_join(bundle_name + ".json")


func _read_manifest() -> Dictionary:
	var path := directory.path_join(MANIFEST_FILE)
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var root := Protocol.as_dict(parsed)
	return Protocol.as_dict(root.get("bundles")).duplicate(true)


func _write_manifest(records: Dictionary) -> bool:
	if not _ensure_dir():
		return false
	# 다시 읽은 기록의 숫자는 float 이다. 형식 번호를 정수로 적는다
	for key: Variant in records:
		var record := Protocol.as_dict(records[key])
		record["format"] = Protocol.as_int(record.get("format"), -1)
	var text := JSON.stringify({"bundles": records}, "  ", true)
	return _write_atomic(directory.path_join(MANIFEST_FILE), text.to_utf8_buffer())


func _ensure_dir() -> bool:
	if DirAccess.dir_exists_absolute(directory):
		return true
	var status := DirAccess.make_dir_recursive_absolute(directory)
	if status != OK:
		push_warning("콘텐츠 캐시 디렉터리를 만들 수 없습니다: %s (%d)" % [directory, status])
		return false
	return true


## 임시 파일에 쓴 뒤 이름을 바꾼다. 실패하면 임시 파일을 지운다.
func _write_atomic(path: String, bytes: PackedByteArray) -> bool:
	var temp := path + TEMP_SUFFIX
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		push_warning("콘텐츠 캐시를 쓸 수 없습니다: %s (%d)" % [temp, FileAccess.get_open_error()])
		return false
	file.store_buffer(bytes)
	file.close()

	var status := DirAccess.rename_absolute(temp, path)
	if status != OK and FileAccess.file_exists(path):
		# 대상이 있으면 이름 바꾸기를 거절하는 플랫폼이 있다. 지우고 한 번 더
		_remove_file(path)
		status = DirAccess.rename_absolute(temp, path)
	if status != OK:
		push_warning("콘텐츠 캐시 교체 실패: %s (%d)" % [path, status])
		_remove_file(temp)
		return false
	return true


func _remove_file(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
