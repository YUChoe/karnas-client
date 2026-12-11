extends TestCase

## 살펴보기 상세 줄의 내용 규칙(owner item 128).

var _translator: TranslatorService = null


func before_each() -> void:
	if _translator != null:
		_translator.free()
	_translator = TranslatorService.new()
	_translator.load_translations()
	_translator.set_locale("ko")


func test_다친_정도는_남은_HP_비율의_말이다() -> void:
	var cases := [[30, "ui.target.condition.unhurt"], [25, "ui.target.condition.light"],
		[15, "ui.target.condition.wounded"], [5, "ui.target.condition.badly"],
		[0, "ui.target.condition.badly"]]
	for pair: Array in cases:
		var entity := {"hp": pair[0], "max_hp": 30}
		assert_eq(TargetDetails.condition_key(entity), pair[1], str(pair))


func test_최대_HP_가_없으면_다친_정도가_없다() -> void:
	assert_eq(TargetDetails.condition_key({"kind": "object"}), "")
	assert_eq(TargetDetails.condition_key({"kind": "player", "max_hp": 0}), "")


func test_사물_성질은_읽기_열기_고정이다() -> void:
	var entity := {"kind": "object", "is_readable": true, "is_container": true, "is_fixed": true}
	assert_eq(TargetDetails.traits_text(entity, _translator), "읽을 수 있다. 열 수 있다. 옮길 수 없다.")
	assert_eq(TargetDetails.traits_text({"kind": "monster", "is_fixed": true}, _translator), "")


func test_스택은_이름에_붙는다() -> void:
	var entity := {"name": {"ko": "은화"}, "stack_count": 3}
	assert_eq(TargetDetails.name_text(entity, _translator), "은화 ×3")
	assert_eq(TargetDetails.name_text({"name": {"ko": "은화"}}, _translator), "은화")


func test_영어_문구도_있다() -> void:
	_translator.set_locale("en")
	assert_eq(_translator.t("ui.target.condition.light"), "Lightly wounded.")
	assert_eq(TargetDetails.description_text({"description": {"en": ""}}, _translator),
		"Nothing more to note.")
