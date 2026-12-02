class_name LegacyUserData
extends RefCounted

## 옛 이름의 사용자 데이터 폴더에서 설정을 가져온다.
##
## 데스크톱의 `user://` 는 프로젝트 이름(`application/config/name`)을 딴
## `%APPDATA%\Godot\app_userdata\<이름>` 이다. 이름을 'Echoes of the Fallen Age' 에서
## 'The Karnas Chronicles' 로 바꾸면서(item 59, 2026-12-02) 폴더도 바뀌었다. 기존
## 사용자가 접속 설정, 자동 로그인, 지도 기억을 잃지 않도록 첫 실행 때 복사한다.
##
## 새 폴더에 `client.cfg` 가 없고 옛 폴더에 있을 때만 돈다. 이 호출 직후
## `ClientConfig.load_or_create` 가 새 폴더에 `client.cfg` 를 만들므로 다시 돌지 않는다.
## `client.cfg` 를 마지막에 복사해, 중간에 끊기면 다음 실행에서 처음부터 다시 한다.
## 옛 폴더는 지우지 않는다. 로그(`logs/`)는 옮기지 않는다. 실패는 경고만 남기고
## 게임은 계속한다.
##
## 웹은 대상이 아니다. 웹의 `user://` 는 프로젝트 이름과 무관한 IndexedDB 의
## `/userfs` 라 이름을 바꿔도 경로가 같다.

const LEGACY_DIR_NAME := "Echoes of the Fallen Age"
## 이 파일이 새 폴더에 있으면 이미 옮겼거나 새로 설치한 것이다
const MARKER := "client.cfg"
## 옮길 항목. 폴더는 통째로 복사한다. 표지 파일이 마지막이어야 한다
const ENTRIES: Array[String] = [
	"install.key", "credentials.dat", "map_memory", MARKER,
]


## 옛 폴더에서 가져온 항목 수를 돌려준다.
static func migrate() -> int:
	if OS.has_feature("web"):
		return 0
	var target := OS.get_user_data_dir()
	return copy_legacy(target.get_base_dir().path_join(LEGACY_DIR_NAME), target)


## 경로를 받는 본체. 테스트가 임시 폴더로 부른다.
static func copy_legacy(source: String, target: String) -> int:
	if source == target:
		return 0
	if not FileAccess.file_exists(source.path_join(MARKER)):
		return 0
	if FileAccess.file_exists(target.path_join(MARKER)):
		return 0

	var copied := 0
	for entry: String in ENTRIES:
		var from := source.path_join(entry)
		var to := target.path_join(entry)
		var ok := false
		if DirAccess.dir_exists_absolute(from):
			ok = _copy_dir(from, to)
		elif FileAccess.file_exists(from):
			ok = _copy_file(from, to)
		if ok:
			copied += 1
	print("옛 데이터 폴더에서 %d개 항목을 가져왔습니다: %s" % [copied, source])
	return copied


static func _copy_file(from: String, to: String) -> bool:
	var made := DirAccess.make_dir_recursive_absolute(to.get_base_dir())
	if made != OK and made != ERR_ALREADY_EXISTS:
		push_warning("폴더를 만들 수 없습니다(%s): %s" % [error_string(made), to.get_base_dir()])
		return false
	var err := DirAccess.copy_absolute(from, to)
	if err != OK:
		push_warning("옛 데이터를 복사할 수 없습니다(%s): %s" % [error_string(err), from])
		return false
	return true


static func _copy_dir(from: String, to: String) -> bool:
	var dir := DirAccess.open(from)
	if dir == null:
		push_warning("옛 데이터 폴더를 열 수 없습니다: %s" % from)
		return false
	var ok := true
	for file_name: String in dir.get_files():
		ok = _copy_file(from.path_join(file_name), to.path_join(file_name)) and ok
	for sub: String in dir.get_directories():
		ok = _copy_dir(from.path_join(sub), to.path_join(sub)) and ok
	return ok
