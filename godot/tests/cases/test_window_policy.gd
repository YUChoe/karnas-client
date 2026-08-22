extends TestCase

## 창 크기 정책.
##
## 크기를 하나로 고정한다. 그 값이 프로젝트 설정의 뷰포트 크기와 어긋나면 기동
## 직후 창이 조정되며 깜빡인다. 둘을 테스트로 묶는다.


func test_고정_크기가_뷰포트와_같다() -> void:
	var width := int(ProjectSettings.get_setting(
		"display/window/size/viewport_width"))
	var height := int(ProjectSettings.get_setting(
		"display/window/size/viewport_height"))

	assert_eq(WindowPolicy.FIXED_SIZE, Vector2i(width, height))


## 창 크기 조절을 끈다. 최대화 버튼이 사라지고 전체 화면 경로가 없어진다
func test_창_크기_조절이_꺼져_있다() -> void:
	assert_false(bool(ProjectSettings.get_setting(
		"display/window/size/resizable")))


## 늘이기는 keep 이다. 창 크기가 달라져도 비율을 지키며 축소된다
func test_늘이기가_비율을_지킨다() -> void:
	assert_eq(str(ProjectSettings.get_setting("display/window/stretch/aspect")),
		"keep")
	assert_eq(str(ProjectSettings.get_setting("display/window/stretch/mode")),
		"canvas_items")


## 화면 영역이 스크롤 안에 있어야 한다. 내용이 창보다 커지면 스크롤로 닿는다.
## 없으면 창을 줄였을 때 아래쪽 기능이 화면 밖으로 나가 손댈 수 없다
func test_화면_영역이_스크롤_안에_있다() -> void:
	var text := FileAccess.get_file_as_string("res://scenes/boot/boot.tscn")
	assert_true(text.contains('type="ScrollContainer"'), "스크롤 없음")
	assert_true(
		text.contains('parent="Margin/VBox/ScreenScroll"'), "화면이 스크롤 밖")


## 늘어나는 화면이 되려면 남은 공간을 채워야 한다. 컨테이너 안에서는 크기 플래그가
## 높이를 정하고 offset 은 무시된다
func test_화면_뿌리가_남은_공간을_채운다() -> void:
	for path: String in [
			"res://scenes/login/login.tscn",
			"res://scenes/register/register.tscn",
			"res://scenes/main/main.tscn",
			"res://scenes/inventory/inventory.tscn",
			"res://scenes/combat/combat.tscn",
			"res://scenes/dialogue/dialogue.tscn",
			"res://scenes/status/status.tscn",
			"res://scenes/reading/reading.tscn",
			"res://scenes/admin/admin.tscn",
			"res://scenes/settings/settings.tscn"]:
		var text := FileAccess.get_file_as_string(path)
		assert_true(text.contains("size_flags_vertical = 3"),
			"크기 플래그 없음: %s" % path)
