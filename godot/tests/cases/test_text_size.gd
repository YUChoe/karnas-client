extends TestCase

## 글자 크기는 테마의 기본 하나에서 나온다(`TextSize`). 기본을 바꾸면 본문·제목·작은 글자·줄 높이가
## 함께 따라가고, 가장 작은 글자와 누르는 줄은 바닥 아래로 내려가지 않는다.

const SCENE_DIR := "res://scenes"

var _base := 0


func _with_base(size: int, check: Callable) -> void:
	var theme := ThemeDB.get_project_theme()
	_base = theme.default_font_size
	theme.default_font_size = size
	check.call()
	theme.default_font_size = _base


func test_기본이_15_면_적힌_값_그대로다() -> void:
	_with_base(15, func() -> void:
		for drawn: int in [11, 12, 13, 14, 15, 18, 22, 26, 30, 38]:
			assert_eq(TextSize.of(drawn), drawn)
		for height: float in [30.0, 32.0, 40.0, 44.0]:
			assert_eq(TextSize.row(height), height))


func test_기본을_줄이면_함께_줄고_바닥에서_멈춘다() -> void:
	for size: int in [14, 13, 12]:
		_with_base(size, func() -> void:
			assert_eq(TextSize.of(15), size)
			assert_true(TextSize.of(30) < 30, "제목 %d" % size)
			assert_eq(TextSize.of(11), TextSize.FLOOR, "작은 글자 %d" % size)
			assert_true(TextSize.of(26) > TextSize.of(15), "제목이 본문보다 크다 %d" % size)
			assert_true(TextSize.row(30.0) >= TextSize.MIN_TOUCH, "누르는 줄 %d" % size))


## 장면 파일에 크기를 따로 적으면 기본을 바꿔도 따라가지 않는다
func test_장면_파일에는_글자_크기를_적지_않는다() -> void:
	for path: String in _scenes(SCENE_DIR):
		assert_false(FileAccess.get_file_as_string(path).contains("theme_override_font_sizes"), path)


## 단추와 입력창은 글자가 작아져도 누르는 높이가 남는다
func test_단추와_입력창의_높이() -> void:
	var theme := ThemeDB.get_project_theme()
	var line := theme.default_font.get_height(theme.default_font_size)
	for pair: Array in [["normal", "Button"], ["normal", "LineEdit"]]:
		var kind: String = pair[1]
		var state: String = pair[0]
		var height := line + theme.get_stylebox(state, kind).get_minimum_size().y
		assert_true(height >= TextSize.MIN_TOUCH, "%s 높이 %.0f" % [kind, height])


func _scenes(dir: String) -> Array[String]:
	var found: Array[String] = []
	for name: String in DirAccess.get_files_at(dir):
		if name.ends_with(".tscn"):
			found.append(dir.path_join(name))
	for name: String in DirAccess.get_directories_at(dir):
		found.append_array(_scenes(dir.path_join(name)))
	return found
