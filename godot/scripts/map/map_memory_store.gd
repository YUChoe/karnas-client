class_name MapMemoryStore
extends RefCounted

## 지도 기억의 로컬 파일 저장.
##
## 경로: `user://map_memory/<접속 프로파일>/<플레이어 id>.json`. 기기별, 계정별이다.
## 프로파일을 나누는 것은 개발 서버(DB 사본)와 상용 서버의 플레이어 id 가 같을 수
## 있어서다. 개발 중 돌아다닌 기억이 상용 기억에 섞이지 않게 한다.
##
## 서버 저장으로 옮길 때는 이 클래스만 바꾼다. 형식은 MapMemory 가 정한다.

const ROOT := "user://map_memory"


static func path_for(scope: String, account: String, root: String = ROOT) -> String:
	var folder := _safe(scope, "default")
	return root.path_join(folder).path_join(_safe(account, "unknown") + ".json")


## 파일이 없거나 읽을 수 없으면 빈 기억이다. 망가진 파일 때문에 게임이 멈추지 않게 한다.
static func load_memory(path: String) -> MapMemory:
	if not FileAccess.file_exists(path):
		return MapMemory.new()

	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_warning("지도 기억을 열 수 없습니다: %s" % path)
		return MapMemory.new()
	var text := file.get_as_text()
	file.close()

	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		push_warning("지도 기억 형식이 맞지 않습니다: %s" % path)
		return MapMemory.new()
	return MapMemory.from_dict(Protocol.as_dict(parsed))


static func save_memory(path: String, memory: MapMemory) -> bool:
	var folder := path.get_base_dir()
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		push_warning("지도 기억 폴더를 만들 수 없습니다: %s" % folder)
		return false

	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_warning("지도 기억을 저장할 수 없습니다: %s" % path)
		return false
	file.store_string(JSON.stringify(memory.to_dict()))
	file.close()
	return true


static func _safe(name: String, fallback: String) -> String:
	var cleaned := name.strip_edges().validate_filename()
	return cleaned if not cleaned.is_empty() else fallback
