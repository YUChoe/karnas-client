extends TestCase

## 대화 도구의 문서 검사와 Lua 생성을 고정한다.
##
## 이 도구가 있는 이유는 분기 구조와 문장이 두 저장소로 갈라져 어긋나는 것을 막는
## 것이다. 검사가 느슨하면 도구를 쓰고도 어긋난다.


func _document() -> Dictionary:
	return {
		"npc_id": "b8f2d3a4-5c6e-7f8a-9b0c-1d2e3f4a5b6c",
		"slug": "royal_guard",
		"name": "Royal Guard",
		"order": ["intro", "duty"],
		"branches": {
			"intro": {
				"text": [{"en": "Halt.", "ko": "멈추시오."}],
				"choices": [
					{"en": "Why?", "ko": "어째서요?", "target": "duty",
						"bye": false},
					{"en": "Farewell.", "ko": "물러가겠습니다.", "target": "",
						"bye": true},
				],
			},
			"duty": {
				"text": [{"en": "Orders.", "ko": "명령이오."}],
				"choices": [
					{"en": "I see.", "ko": "알겠습니다.", "target": "intro",
						"bye": false},
				],
			},
		},
	}


func test_온전한_문서는_오류가_없다() -> void:
	var result := DialogueModel.validate(_document())
	var errors: Array = result["errors"]
	assert_true(errors.is_empty(), str(errors))


func test_시작_분기로_돌아오는_것은_경고일_뿐이다() -> void:
	# 대화가 처음으로 돌아오는 것은 흔한 구성이므로 생성을 막지 않는다
	var result := DialogueModel.validate(_document())
	var warnings: Array = result["warnings"]
	assert_true(warnings.size() > 0, "순환을 알리지 않았다")


func test_없는_분기로_가면_오류다() -> void:
	var document := _document()
	var branches: Dictionary = document["branches"]
	var intro: Dictionary = branches["intro"]
	var choices: Array = intro["choices"]
	var first: Dictionary = choices[0]
	first["target"] = "없는분기"

	# 없는 곳으로 보내면 원래 가던 분기까지 고아가 되므로 오류는 둘이다
	var result := DialogueModel.validate(document)
	var errors: Array = result["errors"]
	var reported: String = errors[0]
	assert_contains(reported, "없는 분기", str(errors))


func test_닿지_못하는_분기는_오류다() -> void:
	var document := _document()
	var branches: Dictionary = document["branches"]
	branches["orphan"] = {
		"text": [{"en": "Lost.", "ko": "외딴 곳."}],
		"choices": [],
	}
	var order: Array = document["order"]
	order.append("orphan")

	var result := DialogueModel.validate(document)
	var errors: Array = result["errors"]
	assert_eq(errors.size(), 1, str(errors))


func test_한_언어가_비면_오류다() -> void:
	var document := _document()
	var branches: Dictionary = document["branches"]
	var duty: Dictionary = branches["duty"]
	var texts: Array = duty["text"]
	var line: Dictionary = texts[0]
	line["ko"] = ""

	var result := DialogueModel.validate(document)
	var errors: Array = result["errors"]
	assert_eq(errors.size(), 1, str(errors))


func test_대사가_없으면_오류다() -> void:
	var document := _document()
	var branches: Dictionary = document["branches"]
	var duty: Dictionary = branches["duty"]
	duty["text"] = []

	var result := DialogueModel.validate(document)
	var errors: Array = result["errors"]
	assert_eq(errors.size(), 1, str(errors))


func test_번역_키가_규칙을_따른다() -> void:
	var entries := DialogueModel.translations(_document())
	assert_true(entries.has("npc.royal_guard.intro.text.1"), str(entries.keys()))
	assert_true(entries.has("npc.royal_guard.intro.choice.1"),
		str(entries.keys()))
	assert_true(entries.has("npc.royal_guard.duty.choice.1"),
		str(entries.keys()))


func test_종료_선택지는_공용_키라_문장을_만들지_않는다() -> void:
	# 여러 NPC 가 나눠 쓰는 키를 한 NPC 의 생성이 덮으면 안 된다
	var entries := DialogueModel.translations(_document())
	assert_false(entries.has("npc.royal_guard.intro.choice.2"),
		"종료 선택지의 문장을 만들었다")
	assert_false(entries.has(DialogueModel.FAREWELL_KEY),
		"공용 종료 키를 덮어썼다")


func test_두_언어_문장이_모두_담긴다() -> void:
	var entries := DialogueModel.translations(_document())
	var line: Dictionary = entries["npc.royal_guard.intro.text.1"]
	assert_eq(line["en"], "Halt.")
	assert_eq(line["ko"], "멈추시오.")


func test_생성한_Lua_에_표식이_있다() -> void:
	# 손으로 쓴 기존 19개와 구별해야 한다
	var lua := DialogueLua.generate(_document())
	assert_true(lua.contains(DialogueLua.MARKER), lua.substr(0, 200))


func test_생성한_Lua_가_두_함수를_내놓는다() -> void:
	var lua := DialogueLua.generate(_document())
	assert_true(lua.contains("function get_dialogue(ctx)"), "get_dialogue 없음")
	assert_true(lua.contains("function on_choice(choice_number, ctx)"),
		"on_choice 없음")


func test_경로표가_선택지_키에서_분기로_간다() -> void:
	# 같은 번호를 여러 분기에서 쓸 수 있는 것이 이 방식의 이유다
	var lua := DialogueLua.generate(_document())
	assert_true(lua.contains('["npc.royal_guard.intro.choice.1"] = "duty"'), lua)
	assert_true(lua.contains('["npc.royal_guard.duty.choice.1"] = "intro"'), lua)


func test_종료_선택지는_경로표에_없다() -> void:
	# 서버가 공용 키를 보고 먼저 끝내므로 on_choice 까지 오지 않는다
	var lua := DialogueLua.generate(_document())
	assert_false(lua.contains('] = ""'), "빈 분기로 가는 경로가 있다")
	assert_true(lua.contains('[2] = {key = "npc.dialogue.farewell"'), lua)


func test_시작_분기를_돌려준다() -> void:
	var lua := DialogueLua.generate(_document())
	assert_true(lua.contains('return BRANCHES["intro"]'), lua)
