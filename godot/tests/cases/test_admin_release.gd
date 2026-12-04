extends TestCase

## 배포 빌드에 어드민 패널을 싣지 않는다(owner 결정 item 86).
##
## 배포 프리셋은 어드민 디렉터리를 내보내지 않는다. 그 밖의 코드가 어드민 파일을
## preload 하거나 클래스 이름으로 참조하면 배포 빌드가 파싱에서 깨지므로 그것도 막는다.
## 실제 산출물은 `scripts/check-release-pck.py` 가 본다.

const PRESETS_PATH := "res://export_presets.cfg"
const ADMIN_DIRS: Array[String] = ["res://scenes/admin", "res://scripts/admin"]
const ADMIN_FILTERS: Array[String] = ["scenes/admin/*", "scripts/admin/*"]
## 어드민 패널을 경로로 불러오는 유일한 진입점
const ENTRY_PATH := "res://scenes/boot/admin_entry.gd"


func test_배포_프리셋은_어드민_디렉터리를_빼고_관리자용_프리셋만_싣는다() -> void:
	var presets := _presets()
	assert_true(presets.has("Windows Desktop"))
	assert_true(presets.has("Windows Desktop Dev"))
	assert_true(presets.has("Web"))
	assert_true(presets.has("Windows Desktop Admin"))

	for name: String in presets:
		var preset: Dictionary = presets[name]
		var features := str(preset.get("custom_features", "")).split(",", false)
		var excludes := str(preset.get("exclude_filter", "")).split(",", false)
		var is_admin := features.has(AdminEntry.FEATURE)
		assert_eq(is_admin, name == "Windows Desktop Admin", name)
		for filter: String in ADMIN_FILTERS:
			assert_eq(excludes.has(filter), not is_admin, "%s %s" % [name, filter])


func test_어드민_밖의_코드는_어드민_파일을_직접_참조하지_않는다() -> void:
	var patterns: Array[RegEx] = []
	for dir: String in ADMIN_DIRS:
		patterns.append(RegEx.create_from_string(dir + "/"))
		for path: String in _collect(dir, ".gd"):
			var name := _class_name_of(path)
			if not name.is_empty():
				patterns.append(RegEx.create_from_string("\\b%s\\b" % name))

	# 주석에서 이름을 말하는 것은 참조가 아니다
	var comment := RegEx.create_from_string("#[^\\n]*")
	var outside := _collect("res://scripts", ".gd") + _collect("res://scenes", ".gd")
	outside.append_array(_collect("res://scenes", ".tscn"))
	for path: String in outside:
		if _in_admin_dir(path) or path == ENTRY_PATH:
			continue
		var text := FileAccess.get_file_as_string(path)
		if path.ends_with(".gd"):
			text = comment.sub(text, "", true)
		for pattern: RegEx in patterns:
			assert_true(pattern.search(text) == null,
				"%s 가 %s 를 참조한다" % [path, pattern.get_pattern()])


func test_편집기_실행에서는_어드민_패널을_싣는다() -> void:
	# 러너는 편집기 바이너리로 돈다. 배포 빌드의 거짓 쪽은 산출물 검사가 본다
	assert_true(AdminEntry.included())
	assert_true(ResourceLoader.exists(AdminEntry.SCENE_PATH))


func _presets() -> Dictionary:
	var cfg := ConfigFile.new()
	assert_eq(cfg.load(PRESETS_PATH), OK)
	var out := {}
	for section: String in cfg.get_sections():
		if section.ends_with(".options"):
			continue
		var values := {}
		for key: String in cfg.get_section_keys(section):
			values[key] = cfg.get_value(section, key)
		out[str(values.get("name", section))] = values
	return out


func _class_name_of(path: String) -> String:
	var found := RegEx.create_from_string("(?m)^class_name\\s+(\\w+)") \
		.search(FileAccess.get_file_as_string(path))
	return "" if found == null else found.get_string(1)


func _in_admin_dir(path: String) -> bool:
	for dir: String in ADMIN_DIRS:
		if path.begins_with(dir + "/"):
			return true
	return false


func _collect(root: String, suffix: String) -> Array[String]:
	var out: Array[String] = []
	var dir := DirAccess.open(root)
	if dir == null:
		return out
	for name: String in dir.get_files():
		if name.ends_with(suffix):
			out.append(root.path_join(name))
	for name: String in dir.get_directories():
		out.append_array(_collect(root.path_join(name), suffix))
	return out
