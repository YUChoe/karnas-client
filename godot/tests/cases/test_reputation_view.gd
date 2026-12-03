extends TestCase

## 개인 평판 표시(평판 design 4.3, 9.1). 단계 표는 서버가 보내는 구간만 쓴다.

const STANDINGS: Array[String] = [
	"hated", "hostile", "unfriendly", "neutral", "friendly", "honoured", "exalted",
]

var _translator: TranslatorService = null


func before_each() -> void:
	if _translator != null:
		_translator.free()
	_translator = TranslatorService.new()
	_translator.load_translations()


func _entry(value: float, low: float, high: float) -> Dictionary:
	return {"faction_id": "animals", "value": value, "stage_min": low, "stage_max": high}


func test_막대는_단계_구간_안의_위치다() -> void:
	assert_eq(ReputationView.ratio(_entry(-25.0, -40.0, -10.0)), 0.5)
	assert_eq(ReputationView.ratio(_entry(-40.0, -40.0, -10.0)), 0.0)
	assert_eq(ReputationView.ratio(_entry(-10.0, -40.0, -10.0)), 1.0)


func test_막대는_0_과_1_사이로_자른다() -> void:
	assert_eq(ReputationView.ratio(_entry(-50.0, -40.0, -10.0)), 0.0)
	assert_eq(ReputationView.ratio(_entry(5.0, -40.0, -10.0)), 1.0)
	assert_eq(ReputationView.ratio(_entry(3.0, 10.0, 10.0)), 0.0, "빈 구간")


func test_평판이_없는_옛_서버는_빈_목록이다() -> void:
	assert_eq(ReputationView.entries({}).size(), 0)
	assert_eq(ReputationView.entries({"reputation": [_entry(0.0, -10.0, 10.0), "x"]}).size(), 1)


func test_단계_이름은_두_언어에_있다() -> void:
	for locale: String in ["en", "ko"]:
		_translator.set_locale(locale)
		for standing: String in STANDINGS:
			var key := ReputationView.stage_key(standing)
			assert_ne(_translator.t(key), key, "%s %s" % [locale, standing])
	assert_eq(ReputationView.stage_key(null), "")


func test_값은_소수_셋째_자리로_보인다() -> void:
	# `{value}` 는 -30.001 을 -30 으로 보여 단계와 어긋난다
	assert_eq(_translator.t("ui.status.reputation_value", {"value": -30.001}), "-30.001")
	assert_eq(_translator.t("ui.status.reputation_value", {"value": 50.0}), "50.000")


func test_평판_알림과_대화_거절은_두_언어에_있다() -> void:
	var name := {"en": "Animals", "ko": "동물"}
	for locale: String in ["en", "ko"]:
		_translator.set_locale(locale)
		for key: String in ["reputation.standing.up", "reputation.standing.down",
				"reputation.kill.changed"]:
			var text := _translator.render({"key": key, "params": {
				"faction_id": "animals", "faction_name": name, "from": "neutral", "to": "unfriendly"}})
			assert_contains(text, str(name[locale]), "%s %s" % [locale, key])
		for key: String in ["interaction.talk.standing", "interaction.talk.language"]:
			assert_ne(_translator.t(key), key, "%s %s" % [locale, key])
