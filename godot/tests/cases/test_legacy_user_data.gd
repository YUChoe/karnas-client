extends TestCase

## 옛 이름 사용자 데이터 폴더에서 가져오기. 임시 폴더 둘로 옛 폴더와 새 폴더를 흉내 낸다.

const ROOT := "user://test_legacy_user_data"
const SOURCE := ROOT + "/old"
const TARGET := ROOT + "/new"


func before_each() -> void:
	_remove_tree(ROOT)


func test_옛_폴더의_설정과_자격과_지도를_복사한다() -> void:
	_write(SOURCE.path_join("client.cfg"), "[ui]\nlocale=\"ko\"\n")
	_write(SOURCE.path_join("install.key"), "key")
	_write(SOURCE.path_join("credentials.dat"), "secret")
	_write(SOURCE.path_join("map_memory/dev/7.json"), "{}")
	_write(SOURCE.path_join("logs/godot.log"), "log")

	assert_eq(LegacyUserData.copy_legacy(_abs(SOURCE), _abs(TARGET)), 4)
	assert_eq(FileAccess.get_file_as_string(TARGET.path_join("client.cfg")),
		"[ui]\nlocale=\"ko\"\n")
	assert_true(FileAccess.file_exists(TARGET.path_join("install.key")))
	assert_true(FileAccess.file_exists(TARGET.path_join("credentials.dat")))
	assert_true(FileAccess.file_exists(TARGET.path_join("map_memory/dev/7.json")))
	assert_false(FileAccess.file_exists(TARGET.path_join("logs/godot.log")), "로그는 옮기지 않는다")
	assert_true(FileAccess.file_exists(SOURCE.path_join("client.cfg")), "옛 폴더는 남긴다")
	_remove_tree(ROOT)


func test_새_폴더에_설정이_있으면_건드리지_않는다() -> void:
	_write(SOURCE.path_join("client.cfg"), "old")
	_write(SOURCE.path_join("install.key"), "old")
	_write(TARGET.path_join("client.cfg"), "new")

	assert_eq(LegacyUserData.copy_legacy(_abs(SOURCE), _abs(TARGET)), 0)
	assert_eq(FileAccess.get_file_as_string(TARGET.path_join("client.cfg")), "new")
	assert_false(FileAccess.file_exists(TARGET.path_join("install.key")))
	_remove_tree(ROOT)


func test_옛_폴더가_없으면_아무것도_하지_않는다() -> void:
	assert_eq(LegacyUserData.copy_legacy(_abs(SOURCE), _abs(TARGET)), 0)
	assert_false(DirAccess.dir_exists_absolute(_abs(TARGET)))


func test_한_번_옮긴_뒤에는_다시_옮기지_않는다() -> void:
	_write(SOURCE.path_join("client.cfg"), "old")
	assert_eq(LegacyUserData.copy_legacy(_abs(SOURCE), _abs(TARGET)), 1)
	_write(SOURCE.path_join("client.cfg"), "changed")
	assert_eq(LegacyUserData.copy_legacy(_abs(SOURCE), _abs(TARGET)), 0)
	assert_eq(FileAccess.get_file_as_string(TARGET.path_join("client.cfg")), "old")
	_remove_tree(ROOT)


func _abs(path: String) -> String:
	return ProjectSettings.globalize_path(path)


func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _remove_tree(root: String) -> void:
	var dir := DirAccess.open(root)
	if dir == null:
		return
	for sub: String in dir.get_directories():
		_remove_tree(root.path_join(sub))
	for file_name: String in dir.get_files():
		DirAccess.remove_absolute(root.path_join(file_name))
	DirAccess.remove_absolute(root)
