extends TestCase

## 방 안 거리 규칙(자동 접근, 눈치챔)의 서버 문구 키. 서버가 `OUT_OF_RANGE` 거절,
## `approach(ended)`, 선공 `event` 에 싣는다. 키가 없으면 키 문자열이 그대로 보인다.

const KEYS: Array[String] = [
	"range.unreachable", "range.no_room", "range.too_far",
	"range.too_far.attack", "range.too_far.talk",
	"approach.lost", "approach.blocked", "approach.timeout",
	"combat.start.aggro",
]
const RAT := {"en": "Small Rat", "ko": "작은 쥐"}
const NELL := {"en": "Nell", "ko": "넬"}

var _translator: TranslatorService = null


func before_each() -> void:
	_translator = TranslatorService.new()
	_translator.load_translations()


func test_키가_모두_두_언어로_있다() -> void:
	for key: String in KEYS:
		for locale: String in ["en", "ko"]:
			_translator.set_locale(locale)
			var text := _translator.t(key, {"target": RAT, "name": RAT})
			assert_true(text != key and not text.is_empty(), "%s (%s)" % [key, locale])


func test_거절_문구가_대상_이름을_넣는다() -> void:
	var params := {"target": RAT, "distance": 3, "radius": 1}
	assert_eq(_translator.t("range.unreachable", params), "There is no way to reach Small Rat.")
	assert_eq(_translator.t("range.no_room", params), "There is no room beside Small Rat.")
	assert_eq(_translator.t("range.too_far.attack", params), "Small Rat is too far away to attack.")
	_translator.set_locale("ko")
	assert_eq(_translator.t("range.unreachable", params), "작은 쥐에게 갈 길이 없습니다.")
	assert_eq(_translator.t("range.too_far.attack", params), "작은 쥐를 공격하기에는 너무 멉니다.")
	assert_eq(_translator.t("range.too_far.talk", {"target": NELL}), "넬에게 말을 걸기에는 너무 멉니다.")


func test_접근_끝_문구가_조사를_고른다() -> void:
	_translator.set_locale("ko")
	assert_eq(_translator.t("approach.lost", {"target": RAT}), "작은 쥐를 놓쳤습니다.")
	assert_eq(_translator.t("approach.lost", {"target": NELL}), "넬을 놓쳤습니다.")
	assert_eq(_translator.t("approach.timeout", {"target": RAT}), "작은 쥐에게 다가가지 못했습니다.")


func test_선공_줄이_몬스터_이름을_넣는다() -> void:
	assert_eq(_translator.t("combat.start.aggro", {"name": RAT}), "Small Rat spots you and attacks!")
	_translator.set_locale("ko")
	assert_eq(_translator.t("combat.start.aggro", {"name": RAT}), "작은 쥐가 당신을 알아채고 덤벼듭니다!")
	assert_eq(_translator.t("combat.start.aggro", {"name": NELL}), "넬이 당신을 알아채고 덤벼듭니다!")


func test_선공_줄은_전투_기록에_들어간다() -> void:
	var event := {
		"type": "event", "category": "combat",
		"message": {"key": "combat.start.aggro", "params": {"name": RAT}},
	}
	assert_true(CombatScreen.accepts_event(event, true))
