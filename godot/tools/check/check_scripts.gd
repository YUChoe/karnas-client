extends SceneTree

## 프로세스 하나로 모든 .gd 의 파스·타입 검사를 한다.
##
## `godot --headless --path godot --script res://tools/check/check_scripts.gd` 로 돌린다.
## 파일마다 `--check-only` 프로세스를 띄우는 것(scripts/godot-check.sh 의 옛 검사)은
## 파일마다 의존하는 스크립트를 다시 컴파일하느라 느리다. 여기서는 한 번만 컴파일한다.
##
## 판정은 `reload(true)` 의 결과다. 불러오기만 하면 오류가 있어도 Resource 가 돌아와
## 오류를 놓친다. 엔진이 내는 `SCRIPT ERROR`(파일과 줄)는 그대로 stderr 에 나간다.
##
## 출력 규칙(godot-check.sh 가 읽는다):
##   `CHECK_FILE <res 경로>`   검사한 파일마다 한 줄
##   `CHECK_FAIL <res 경로>`   오류가 있는 파일마다 한 줄
##   `CHECK_AUTOLOAD <res 경로>:<줄> <이름>`   autoload 식별자를 직접 쓴 곳(아래)
##   `CHECK_DONE <검사한 수> <실패한 수>`   끝까지 갔다는 표지. 없으면 도중에 죽은 것이다
##
## `addons/` 와 점으로 시작하는 폴더는 건너뛴다(godot-check.sh 와 같다).
## `--check-root=res://경로` 를 주면 그 아래만 본다(동등성 시험용).

## autoload 식별자를 직접 쓰는 것은 이 프로젝트의 규칙 위반이다(주입받는다). 옛 검사
## (`--check-only`)는 autoload 를 모르는 식별자로 보고 거절했는데, 한 프로세스로 돌리면
## autoload 가 이미 등록돼 있어 통과한다. 같은 판정을 하도록 여기서 직접 찾는다.
const DEFAULT_ROOT := "res://"

var _autoload_patterns: Dictionary = {}
var _string_literal := RegEx.new()


func _initialize() -> void:
	var root := DEFAULT_ROOT
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--check-root="):
			root = arg.trim_prefix("--check-root=")

	_string_literal.compile("\"(?:[^\"\\\\]|\\\\.)*\"|'(?:[^'\\\\]|\\\\.)*'")
	_load_autoload_patterns()
	var paths: Array[String] = []
	_collect(root, paths)
	paths.sort()

	var failed: Array[String] = []
	for path: String in paths:
		print("CHECK_FILE ", path)
		var autoload_clean := _autoload_clean(path)
		if not _is_clean(path) or not autoload_clean:
			failed.append(path)
			print("CHECK_FAIL ", path)

	print("CHECK_DONE %d %d" % [paths.size(), failed.size()])
	quit(1 if not failed.is_empty() or paths.is_empty() else 0)


func _load_autoload_patterns() -> void:
	for info: Dictionary in ProjectSettings.get_property_list():
		var key: String = info.get("name", "")
		if not key.begins_with("autoload/"):
			continue
		var autoload_name := key.trim_prefix("autoload/")
		var pattern := RegEx.new()
		pattern.compile("\\b%s\\b" % autoload_name)
		_autoload_patterns[autoload_name] = pattern


## 주석과 문자열을 뺀 줄에서 autoload 이름이 보이면 거짓
func _autoload_clean(path: String) -> bool:
	var clean := true
	var lines := FileAccess.get_file_as_string(path).split("\n")
	for index: int in lines.size():
		var code := _string_literal.sub(lines[index], "\"\"", true)
		var hash_at := code.find("#")
		if hash_at >= 0:
			code = code.substr(0, hash_at)
		for autoload_name: String in _autoload_patterns:
			var pattern: RegEx = _autoload_patterns[autoload_name]
			if pattern.search(code) != null:
				print("CHECK_AUTOLOAD %s:%d %s" % [path, index + 1, autoload_name])
				clean = false
	return clean


func _is_clean(path: String) -> bool:
	# 돌고 있는 이 스크립트를 reload 하면 실행 중인 코드가 바뀌어 멈춘다. 사본으로 컴파일한다
	var own: Script = get_script()
	if path == own.resource_path:
		var copy := GDScript.new()
		copy.source_code = FileAccess.get_file_as_string(path)
		return copy.reload() == OK
	var loaded: Resource = ResourceLoader.load(path, "GDScript", ResourceLoader.CACHE_MODE_REPLACE)
	if not (loaded is GDScript):
		return false
	var script: GDScript = loaded
	if script.reload(true) != OK:
		return false
	return script.can_instantiate() or script.is_abstract() or script.get_instance_base_type() == &""


func _collect(dir_path: String, out: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for sub: String in dir.get_directories():
		if sub == "addons" or sub.begins_with("."):
			continue
		_collect(dir_path.path_join(sub), out)
	for file_name: String in dir.get_files():
		if file_name.ends_with(".gd"):
			out.append(dir_path.path_join(file_name))
