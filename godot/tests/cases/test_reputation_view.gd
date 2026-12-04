extends TestCase

## 개인 평판 표시. 화면은 세력 이름과 단계 이름만 보인다(owner item 81).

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


func test_단계_이름은_위키_평판_design_2절과_같다() -> void:
	_translator.set_locale("ko")
	var names: Array[String] = []
	for standing: String in STANDINGS:
		names.append(_translator.t(ReputationView.stage_key(standing)))
	assert_eq(names, ["증오", "적대", "비우호", "중립", "우호", "존경", "숭배"] as Array[String])


func test_단계_알림은_단계_이름과_방향을_보인다() -> void:
	var params := {"faction_id": "ash_knights", "faction_name": {"en": "Ash Knights", "ko": "잿빛 기사단"},
		"from": "neutral", "to": "friendly"}
	_translator.set_locale("ko")
	assert_eq(_translator.render({"key": "reputation.standing.up", "params": params}),
		"잿빛 기사단 쪽이 당신을 중립에서 우호(으)로 보기 시작한다. 평판이 올랐다.")
	_translator.set_locale("en")
	assert_contains(_translator.render({"key": "reputation.standing.down", "params": params}),
		"as Friendly rather than Neutral. Your standing has fallen.")


func test_다른_키의_from_to_는_단계_이름으로_바꾸지_않는다() -> void:
	_translator.set_locale("ko")
	var text := _translator.t("eol.absorb.success",
		{"stat": "strength", "from": 1, "to": 2, "spent": 2, "held": 4})
	assert_contains(text, "1에서 2(으)로")


func test_세력_이름은_번역하고_모르는_세력은_서버_이름이나_id_로_떨어진다() -> void:
	_translator.set_locale("ko")
	assert_eq(ReputationView.faction_name(_translator, "ash_knights"), "잿빛 기사단")
	_translator.set_locale("en")
	assert_eq(ReputationView.faction_name(_translator, "animals", "동물"), "Animals", "번역이 이긴다")
	assert_eq(ReputationView.faction_name(_translator, "elves", {"en": "Elves", "ko": "엘프"}), "Elves")
	assert_eq(ReputationView.faction_name(_translator, "elves"), "elves")
