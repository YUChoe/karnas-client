extends TestCase

## 웹 빌드는 OS 글꼴로 대체(fallback)하지 못한다. 문구와 코드가 쓰는 글자는 테마 글꼴 묶음에
## 있어야 한다. 새 글자를 넣고 `scripts/build-fonts.py` 를 다시 돌리지 않으면 웹에서만 네모가
## 나온다(상점 가격의 €, item 105). 그 스크립트와 같은 규칙으로 글자를 모은다.

const THEME_PATH := "res://resources/theme/theme.tres"
const SKIP_DIRS: Array[String] = ["addons", ".godot"]
const EXTENSIONS: Array[String] = ["json", "gd", "tscn"]
## 이모지 시퀀스의 보이지 않는 문자. 글리프가 없어도 된다(build-fonts.py 의 EMOJI_JOINERS)
const JOINERS: Array[int] = [0x200D, 0xFE0E, 0xFE0F]


func test_쓰는_글자는_모두_테마_글꼴에_있다() -> void:
	var theme: Theme = load(THEME_PATH)
	var font := theme.default_font
	var missing: Array[String] = []
	for cp: int in _used_codepoints("res://"):
		if not JOINERS.has(cp) and not font.has_char(cp):
			missing.append("U+%04X" % cp)
	assert_eq(missing, [] as Array[String], "build-fonts.py 를 다시 돌린다")


func test_상점_가격의_유로_기호가_글꼴에_있다() -> void:
	var theme: Theme = load(THEME_PATH)
	assert_true(theme.default_font.has_char("€".unicode_at(0)))
	# 검사가 늘 참이 아님을 본다. 태국 문자는 서브셋에 없다
	assert_false(theme.default_font.has_char(0x0E01))


func _used_codepoints(root: String) -> Array[int]:
	var found := {}
	_collect(root, found)
	var result: Array[int] = []
	result.assign(found.keys())
	result.sort()
	return result


func _collect(dir_path: String, found: Dictionary) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for sub: String in dir.get_directories():
		if not SKIP_DIRS.has(sub):
			_collect(dir_path.path_join(sub), found)
	for file_name: String in dir.get_files():
		if EXTENSIONS.has(file_name.get_extension()):
			_scan(dir_path.path_join(file_name), found)


func _scan(path: String, found: Dictionary) -> void:
	var is_script := path.get_extension() == "gd"
	for line: String in FileAccess.get_file_as_string(path).split("\n"):
		if is_script and line.strip_edges().begins_with("#"):
			continue
		for i: int in line.length():
			var cp := line.unicode_at(i)
			if cp > 0x7E:
				found[cp] = true
