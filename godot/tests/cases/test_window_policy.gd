extends TestCase

## 창 크기 정책.
##
## 창모드만 지원한다. 레이아웃을 넓은 범위에서 검증하지 않았으므로 크기 범위를
## 좁혀 두는 편이 낫다. 그 범위를 테스트로 고정한다.


func test_최대_크기가_요구값이다() -> void:
	assert_eq(WindowPolicy.MAX_SIZE, Vector2i(1920, 760))


func test_최소가_최대보다_작다() -> void:
	assert_true(WindowPolicy.MIN_SIZE.x < WindowPolicy.MAX_SIZE.x)
	assert_true(WindowPolicy.MIN_SIZE.y < WindowPolicy.MAX_SIZE.y)


## 기본 뷰포트가 범위 안에 있어야 한다. 밖에 있으면 첫 실행에 창이 곧바로
## 조정되어 깜빡인다
func test_기본_뷰포트가_범위_안이다() -> void:
	var width := int(ProjectSettings.get_setting(
		"display/window/size/viewport_width"))
	var height := int(ProjectSettings.get_setting(
		"display/window/size/viewport_height"))

	assert_true(width >= WindowPolicy.MIN_SIZE.x, "너비 %d" % width)
	assert_true(width <= WindowPolicy.MAX_SIZE.x, "너비 %d" % width)
	assert_true(height >= WindowPolicy.MIN_SIZE.y, "높이 %d" % height)
	assert_true(height <= WindowPolicy.MAX_SIZE.y, "높이 %d" % height)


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
