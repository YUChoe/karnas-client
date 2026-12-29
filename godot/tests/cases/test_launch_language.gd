extends TestCase

## 화면 언어는 영어이고 실행 옵션으로만 바뀐다. 저장된 값은 읽지도 쓰지도 않는다.

const CONFIG := "user://test_launch_language.cfg"
## 옵션이 없을 때의 엔진 locale(`internationalization/locale/test`)
const ENGINE := "en"


func _from(args: Array, engine: String = ENGINE, search: String = "") -> String:
	return ClientConfig.locale_from(PackedStringArray(args), engine, search)


func test_옵션이_없으면_영어다() -> void:
	assert_eq(_from([]), "en")
	assert_eq(_from(["--profile=dev"]), "en")


## 이 값이 없으면 한국어 Windows 의 엔진 locale(ko_KR)과 `--language ko` 를 가를 수 없다
func test_엔진_locale_은_운영체제와_상관없이_영어로_고정한다() -> void:
	assert_eq(str(ProjectSettings.get_setting("internationalization/locale/test")), ENGINE)


func test_등호로_준_언어를_쓴다() -> void:
	assert_eq(_from(["--language=ko"]), "ko")
	assert_eq(_from(["--profile=dev", "--language=ko"]), "ko")
	assert_eq(_from(["--language=en"]), "en")


## 엔진이 가져간 모양은 인자에 없고 엔진 locale 로만 남는다. `--` 뒤에서는 인자로 남는다
func test_띄어_쓴_언어를_쓴다() -> void:
	assert_eq(_from([], "ko"), "ko")
	assert_eq(_from(["--language", "ko"]), "ko")


func test_모르는_언어는_영어다() -> void:
	assert_eq(_from(["--language=fr"]), "en")
	assert_eq(_from(["--language="]), "en")
	assert_eq(_from(["--language"]), "en")
	assert_eq(_from(["--language", "fr"]), "en")
	assert_eq(_from([], "fr"), "en")


func test_웹_주소의_값을_쓴다() -> void:
	assert_eq(_from([], ENGINE, "?language=ko"), "ko")
	assert_eq(_from([], ENGINE, "?a=1&language=ko&b=2"), "ko")
	assert_eq(_from([], ENGINE, "?language=en"), "en")
	for search: String in ["", "?", "?language=fr", "?language=", "?language", "?mylanguage=ko", "?a=language=ko"]:
		assert_eq(_from([], ENGINE, search), "en", search)


func test_저장된_한국어는_읽지도_남기지도_않는다() -> void:
	var file := ConfigFile.new()
	file.set_value("ui", "locale", "ko")
	file.set_value("ui", "minimap_pulse", false)
	assert_eq(file.save(CONFIG), OK)

	var config := ClientConfig.load_or_create(CONFIG)
	assert_eq(config.locale, "en")
	assert_false(config.minimap_pulse, "다른 설정은 그대로 읽는다")

	config.locale = "ko"
	config.save()
	var saved := ConfigFile.new()
	assert_eq(saved.load(CONFIG), OK)
	assert_false(saved.has_section_key("ui", "locale"))
	assert_true(saved.has_section_key("ui", "minimap_pulse"))
	assert_eq(DirAccess.remove_absolute(ProjectSettings.globalize_path(CONFIG)), OK)
