extends TestCase

## 품질 기준을 테스트로 고정한다.
##
## 한 번 점검하고 끝내면 새로 추가되는 코드가 다시 어긋난다. 파일 길이, 자유 문자
## 입력이 놓인 자리, 영국 영어 철자를 러너가 매번 확인한다.

## 스크립트 하나의 길이 상한
const MAX_LINES := 500

## 자유 문자 입력이 허용된 게임 화면.
##
## 계약이 정한 자리는 채팅 메시지, 로그인과 회원가입의 계정 항목, `changename`
## 의 새 이름, 대화의 `dialogue_input`(서버가 `input` 을 요청할 때만), 경매장의 이름 검색어와
## 2단계 인증 코드(`market_search.q`, `market_unlock.code`), 어드민 패널의
## 폼 값이다. 어드민은 편집 도구이므로 별도로 다룬다.
const GAME_INPUT_SCENES: Array[String] = [
	"res://scenes/dialogue/dialogue_modal.tscn",
	"res://scenes/login/login.tscn",
	"res://scenes/main/chat_bar.tscn",
	"res://scenes/market/market.tscn",
	"res://scenes/register/register.tscn",
	"res://scenes/status/status.tscn",
]

## 미국 철자. 영국 철자를 써야 한다.
const AMERICAN_WORDS := {
	"color": "colour",
	"colors": "colours",
	"behavior": "behaviour",
	"behaviors": "behaviours",
	"honor": "honour",
	"favor": "favour",
	"favorite": "favourite",
	"neighbor": "neighbour",
	"armor": "armour",
	"armors": "armours",
	"center": "centre",
	"centers": "centres",
	"meter": "metre",
	"theater": "theatre",
	"defense": "defence",
	"offense": "offence",
	"license": "licence",
	"organize": "organise",
	"organized": "organised",
	"recognize": "recognise",
	"realize": "realise",
	"customize": "customise",
	"apologize": "apologise",
	"traveler": "traveller",
	"travelers": "travellers",
	"canceled": "cancelled",
	"canceling": "cancelling",
	"jewelry": "jewellery",
}


# 12.2 구조

func test_스크립트가_500행을_넘지_않는다() -> void:
	for path: String in _scripts():
		var text := FileAccess.get_file_as_string(path)
		var lines := text.split("\n").size()
		assert_true(lines <= MAX_LINES, "%s %d행" % [path, lines])


func test_스크립트가_하나라도_있다() -> void:
	# 경로가 틀리면 위 검사가 조용히 통과한다
	assert_true(_scripts().size() > 30, "%d개" % _scripts().size())


# 12.1 입력 제약

func test_게임_화면의_자유_입력은_정해진_자리에만_있다() -> void:
	var found: Array[String] = []
	for path: String in _scenes():
		if _has_text_input(path):
			found.append(path)
	found.sort()

	var expected := GAME_INPUT_SCENES.duplicate()
	expected.sort()
	assert_eq(found, expected)


func test_명령어_입력창이_없다() -> void:
	# 명령어 입력을 뜻하는 노드 이름이 없어야 한다
	for path: String in _scenes():
		var text := FileAccess.get_file_as_string(path)
		for needle: String in ["CommandEdit", "CommandInput", "CommandLine"]:
			assert_false(text.contains(needle), "%s %s" % [path, needle])


func test_어드민_밖에서_uuid_를_직접_입력하지_않는다() -> void:
	# 플레이어 조회는 어드민 도구다. 게임 화면에는 uuid 입력이 없다
	for path: String in GAME_INPUT_SCENES:
		var text := FileAccess.get_file_as_string(path)
		assert_false(text.contains("uuid"), path)


# 12.4 영국 영어

func test_UI_영어_문구가_영국_철자를_쓴다() -> void:
	var data := _ui_strings()
	assert_true(data.size() > 100, "%d개" % data.size())

	for key: Variant in data:
		var entry: Dictionary = Protocol.as_dict(data[key])
		var english := Protocol.as_string(entry.get("en"))
		for word: String in _words(english):
			assert_false(AMERICAN_WORDS.has(word),
				"%s: %s → %s" % [Protocol.as_string(key), word,
					Protocol.as_string(AMERICAN_WORDS.get(word))])


func test_모든_UI_키에_두_언어가_있다() -> void:
	for key: Variant in _ui_strings():
		var entry: Dictionary = Protocol.as_dict(_ui_strings()[key])
		for locale: String in TranslatorService.SUPPORTED_LOCALES:
			assert_true(entry.has(locale),
				"%s 에 %s 없음" % [Protocol.as_string(key), locale])


func test_모든_번역_파일의_키에_두_언어가_있다() -> void:
	# 대사 번역은 Lua 스크립트에서 기계로 옮겼다. 한쪽 언어 누락을 여기서 잡는다
	var total := 0
	for path: String in _translation_files():
		var data := _translation(path)
		total += data.size()
		for key: Variant in data:
			var entry: Dictionary = Protocol.as_dict(data[key])
			for locale: String in TranslatorService.SUPPORTED_LOCALES:
				assert_true(entry.has(locale),
					"%s: %s 에 %s 없음" % [path, Protocol.as_string(key), locale])
	assert_true(total > 500, "%d개" % total)


func test_번역_자리표시자가_두_언어에서_같다() -> void:
	# `{item}` 이 한쪽에만 있으면 그 언어에서 값이 사라진다
	for path: String in _translation_files():
		var data := _translation(path)
		for key: Variant in data:
			var entry: Dictionary = Protocol.as_dict(data[key])
			var expected := _placeholders(Protocol.as_string(entry.get("en")))
			for locale: String in TranslatorService.SUPPORTED_LOCALES:
				var actual := _placeholders(
					Protocol.as_string(entry.get(locale)))
				assert_eq(actual, expected,
					"%s: %s (%s)" % [path, Protocol.as_string(key), locale])


## `{name}` 자리표시자 이름을 정렬해 돌려준다. 한국어 조사 표기(`{name|을}`)는 뗀다.
func _placeholders(text: String) -> Array[String]:
	var out: Array[String] = []
	var parts := text.split("{")
	for index: int in range(1, parts.size()):
		var part: String = parts[index]
		var close := part.find("}")
		if close >= 0:
			out.append(part.substr(0, close).get_slice("|", 0))
	out.sort()
	return out


func _translation_files() -> Array[String]:
	return _collect(TranslatorService.TRANSLATION_DIR, ".json")


func _translation(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(
		FileAccess.get_file_as_string(path))
	return Protocol.as_dict(parsed)


func _ui_strings() -> Dictionary:
	var text := FileAccess.get_file_as_string(
		"res://resources/translations/ui.json")
	var parsed: Variant = JSON.parse_string(text)
	return Protocol.as_dict(parsed)


## 영문자만 남겨 소문자 단어로 쪼갠다.
##
## `{name}` 자리표시자는 뺀다. 이름이 서버 필드명을 그대로 따르므로 철자 규칙의
## 대상이 아니다. `{defense}` 는 `Combatant.defense` 를 가리킨다.
func _words(text: String) -> Array[String]:
	var out: Array[String] = []
	var current := ""
	var in_placeholder := false
	for index: int in range(text.length()):
		var ch := text[index]
		if ch == "{":
			in_placeholder = true
			continue
		if ch == "}":
			in_placeholder = false
			continue
		if in_placeholder:
			continue
		if (ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z"):
			current += ch
			continue
		if not current.is_empty():
			out.append(current.to_lower())
			current = ""
	if not current.is_empty():
		out.append(current.to_lower())
	return out


func _has_text_input(path: String) -> bool:
	var text := FileAccess.get_file_as_string(path)
	return text.contains('type="LineEdit"') or text.contains('type="TextEdit"')


func _scripts() -> Array[String]:
	# 도구도 우리가 쓴 코드이므로 길이 상한을 함께 받는다. _scenes() 에는 넣지
	# 않는다. 그쪽은 게임 화면의 자유 입력 규칙을 보는데 편집 도구는 예외다.
	return (_collect("res://scripts", ".gd") + _collect("res://scenes", ".gd")
		+ _collect("res://tools", ".gd"))


func _scenes() -> Array[String]:
	return _collect("res://scenes", ".tscn")


func _collect(root: String, suffix: String) -> Array[String]:
	var out: Array[String] = []
	var dir := DirAccess.open(root)
	if dir == null:
		return out

	for name: String in dir.get_files():
		if name.ends_with(suffix):
			out.append(root.path_join(name))
	for name: String in dir.get_directories():
		out.append_array(_collect(root.path_join(name), suffix))
	return out
