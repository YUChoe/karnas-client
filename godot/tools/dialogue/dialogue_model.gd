class_name DialogueModel
extends RefCounted

## 대화 문서의 자료 구조와 검사.
##
## 분기 구조와 번역 키는 서버 저장소의 Lua 로, 문장은 클라이언트 저장소의
## dialogue.json 으로 나뉘어 나간다. 손으로 쓰면 두 곳이 어긋나므로 이 문서 하나를
## 기준으로 양쪽을 함께 만든다.
##
## 문서 모양:
## {
##     "npc_id": "uuid",
##     "slug": "royal_guard",
##     "name": "Royal Guard",
##     "order": ["intro", "c1"],
##     "branches": {
##         "intro": {
##             "text": [{"en": "...", "ko": "..."}],
##             "choices": [{"en": "...", "ko": "...", "target": "c1", "bye": false}]
##         }
##     }
## }

## 대화의 시작 분기. Lua 의 get_dialogue 가 이것을 돌려준다.
const ENTRY := "intro"

## 종료 선택지의 번역 키. 서버가 이 키로 대화 종료를 판별한다.
## src/mud_engine/game/dialogue.py 의 FAREWELL_KEY 와 같아야 한다.
const FAREWELL_KEY := "npc.dialogue.farewell"

## 슬러그와 분기 이름에 허용하는 모양
const NAME_PATTERN := "^[a-z][a-z0-9_]*$"

## 지원하는 언어
const LOCALES: Array[String] = ["en", "ko"]


static func empty_document(npc_id: String, slug: String, name: String) -> Dictionary:
	return {
		"npc_id": npc_id,
		"slug": slug,
		"name": name,
		"order": [ENTRY],
		"branches": {ENTRY: empty_branch()},
	}


static func empty_branch() -> Dictionary:
	return {"text": [], "choices": []}


static func empty_line() -> Dictionary:
	return {"en": "", "ko": ""}


static func empty_choice() -> Dictionary:
	return {"en": "", "ko": "", "target": "", "bye": false}


static func text_key(slug: String, branch: String, index: int) -> String:
	return "npc.%s.%s.text.%d" % [slug, branch, index]


static func choice_key(slug: String, branch: String, index: int) -> String:
	return "npc.%s.%s.choice.%d" % [slug, branch, index]


## 문서가 내놓는 모든 번역 키와 두 언어 문장을 모은다.
##
## 종료 선택지는 공용 키를 쓰므로 여기 담지 않는다. 여러 NPC 가 나눠 쓰는 문장을
## 한 NPC 의 생성이 덮어쓰면 안 된다.
static func translations(document: Dictionary) -> Dictionary:
	var slug: String = document.get("slug", "")
	var branches: Dictionary = document.get("branches", {})
	var out: Dictionary = {}

	for branch: String in branch_order(document):
		var body: Dictionary = branches[branch]
		var texts: Array = body.get("text", [])
		for i: int in range(texts.size()):
			var line: Dictionary = texts[i]
			out[text_key(slug, branch, i + 1)] = _locales(line)

		var choices: Array = body.get("choices", [])
		for i: int in range(choices.size()):
			var choice: Dictionary = choices[i]
			if bool(choice.get("bye", false)):
				continue
			out[choice_key(slug, branch, i + 1)] = _locales(choice)

	return out


## 저장된 순서대로 분기 이름을 돌려준다.
##
## Dictionary 의 순서를 믿지 않는다. 분기 순서는 도구가 보여 주는 차례이고
## 생성 결과의 차례이기도 하므로 문서가 따로 들고 있어야 한다.
static func branch_order(document: Dictionary) -> Array[String]:
	var branches: Dictionary = document.get("branches", {})
	var order: Array = document.get("order", [])
	var out: Array[String] = []

	for name: String in order:
		if branches.has(name) and not out.has(name):
			out.append(name)
	for name: String in branches:
		if not out.has(name):
			out.append(name)
	return out


## 문서를 검사한다. {"errors": [...], "warnings": [...]} 를 돌려준다.
##
## 오류는 생성을 막고 경고는 막지 않는다. 시작 분기로 돌아오는 순환은 흔한
## 구성이므로 경고로만 둔다.
static func validate(document: Dictionary) -> Dictionary:
	var errors: Array[String] = []
	var warnings: Array[String] = []

	var slug: String = document.get("slug", "")
	var npc_id: String = document.get("npc_id", "")
	var branches: Dictionary = document.get("branches", {})

	if not _is_name(slug):
		errors.append("슬러그가 소문자·숫자·밑줄이어야 합니다: '%s'" % slug)
	if npc_id.strip_edges().is_empty():
		errors.append("NPC ID 가 비었습니다")
	if not branches.has(ENTRY):
		errors.append("시작 분기 '%s' 가 없습니다" % ENTRY)

	for branch: String in branch_order(document):
		_check_branch(document, branch, errors, warnings)

	_check_reachable(document, errors, warnings)
	return {"errors": errors, "warnings": warnings}


static func _check_branch(document: Dictionary, branch: String,
		errors: Array[String], warnings: Array[String]) -> void:
	var branches: Dictionary = document.get("branches", {})
	var body: Dictionary = branches[branch]

	if not _is_name(branch):
		errors.append("분기 이름이 소문자·숫자·밑줄이어야 합니다: '%s'" % branch)

	var texts: Array = body.get("text", [])
	if texts.is_empty():
		errors.append("%s: 대사가 없습니다" % branch)
	for i: int in range(texts.size()):
		var line: Dictionary = texts[i]
		_check_locales(line, "%s 대사 %d" % [branch, i + 1], errors)

	var choices: Array = body.get("choices", [])
	if choices.is_empty() and branch != ENTRY:
		warnings.append("%s: 선택지가 없어 대화가 끝납니다" % branch)

	for i: int in range(choices.size()):
		var choice: Dictionary = choices[i]
		var label := "%s 선택지 %d" % [branch, i + 1]
		if bool(choice.get("bye", false)):
			continue
		_check_locales(choice, label, errors)
		var target: String = choice.get("target", "")
		if target.is_empty():
			errors.append("%s: 이어지는 분기를 정하지 않았습니다" % label)
		elif not branches.has(target):
			errors.append("%s: 없는 분기 '%s' 로 갑니다" % [label, target])


static func _check_locales(entry: Dictionary, label: String,
		errors: Array[String]) -> void:
	for locale: String in LOCALES:
		var value: String = entry.get(locale, "")
		if value.strip_edges().is_empty():
			errors.append("%s: %s 문장이 비었습니다" % [label, locale])


## 시작 분기에서 닿지 못하는 분기와 되돌아오는 순환을 찾는다.
static func _check_reachable(document: Dictionary, errors: Array[String],
		warnings: Array[String]) -> void:
	var branches: Dictionary = document.get("branches", {})
	if not branches.has(ENTRY):
		return

	var seen: Dictionary = {}
	var queue: Array[String] = [ENTRY]
	while not queue.is_empty():
		var branch: String = queue.pop_front()
		if seen.has(branch):
			continue
		seen[branch] = true
		for target: String in _targets(branches, branch):
			if seen.has(target):
				warnings.append("%s 에서 %s 로 돌아옵니다" % [branch, target])
			else:
				queue.append(target)

	for branch: String in branch_order(document):
		if not seen.has(branch):
			errors.append("%s: 시작 분기에서 닿을 수 없습니다" % branch)


static func _targets(branches: Dictionary, branch: String) -> Array[String]:
	var body: Dictionary = branches[branch]
	var choices: Array = body.get("choices", [])
	var out: Array[String] = []
	for choice: Dictionary in choices:
		if bool(choice.get("bye", false)):
			continue
		var target: String = choice.get("target", "")
		if branches.has(target):
			out.append(target)
	return out


static func _locales(entry: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for locale: String in LOCALES:
		out[locale] = entry.get(locale, "")
	return out


static func _is_name(value: String) -> bool:
	var re := RegEx.new()
	var err := re.compile(NAME_PATTERN)
	if err != OK:
		return false
	return re.search(value) != null
