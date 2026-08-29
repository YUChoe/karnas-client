class_name DialogueLua
extends RefCounted

## 대화 문서에서 서버가 읽는 Lua 스크립트를 만든다.
##
## 서버의 on_choice 는 선택 번호만 받고 지금 어느 분기에 있는지는 모른다. 그래서
## 손으로 쓴 기존 스크립트들은 선택 번호 하나를 통째로 한 분기에 묶어 썼고, 같은
## 번호를 다른 분기에서 다시 쓸 수 없었다.
##
## ctx.dialogue.choice_entity 가 그 순간 보여 준 선택지를 담고 있으므로 고른 항목의
## 번역 키를 알 수 있다. 키는 분기마다 다르다. 그래서 키를 그대로 경로표의 열쇠로
## 쓴다. 문자열을 자를 필요도, 진행 상태를 저장할 필요도 없다.

## 손으로 고친 것과 구별하기 위한 표식
const MARKER := "-- generated-by: dialogue-tool"


static func generate(document: Dictionary) -> String:
	var name: String = document.get("name", "")
	var npc_id: String = document.get("npc_id", "")
	var slug: String = document.get("slug", "")

	var out: PackedStringArray = PackedStringArray()
	out.append("-- %s 대화 스크립트" % name)
	out.append("-- NPC ID: %s" % npc_id)
	out.append(MARKER)
	out.append("-- 대화 도구가 만든 파일이다. 손으로 고치지 말 것.")
	out.append("-- 고치려면 도구에서 문서를 열어 다시 생성한다.")
	out.append("")
	out.append(_branches(document, slug))
	out.append("")
	out.append(_routes(document, slug))
	out.append("")
	out.append(_functions())
	return "\n".join(out)


static func _branches(document: Dictionary, slug: String) -> String:
	var branches: Dictionary = document.get("branches", {})
	var out: PackedStringArray = PackedStringArray()
	out.append("local BRANCHES = {")

	for branch: String in DialogueModel.branch_order(document):
		var body: Dictionary = branches[branch]
		out.append("    [%s] = {" % _quote(branch))
		out.append("        text = {")
		var texts: Array = body.get("text", [])
		for i: int in range(texts.size()):
			out.append("            {key = %s, params = {}}," % _quote(
				DialogueModel.text_key(slug, branch, i + 1)))
		out.append("        },")

		out.append("        choices = {")
		var choices: Array = body.get("choices", [])
		for i: int in range(choices.size()):
			var choice: Dictionary = choices[i]
			var key: String = DialogueModel.FAREWELL_KEY
			if not bool(choice.get("bye", false)):
				key = DialogueModel.choice_key(slug, branch, i + 1)
			out.append("            [%d] = {key = %s, params = {}},"
				% [i + 1, _quote(key)])
		out.append("        },")
		out.append("    },")

	out.append("}")
	return "\n".join(out)


## 고른 선택지의 번역 키에서 다음 분기로 가는 표.
##
## 종료 선택지는 담지 않는다. 서버가 공용 키를 보고 먼저 대화를 끝내므로
## on_choice 까지 오지 않는다.
static func _routes(document: Dictionary, slug: String) -> String:
	var branches: Dictionary = document.get("branches", {})
	var out: PackedStringArray = PackedStringArray()
	out.append("-- 고른 선택지의 번역 키 -> 이어지는 분기")
	out.append("local ROUTES = {")

	for branch: String in DialogueModel.branch_order(document):
		var body: Dictionary = branches[branch]
		var choices: Array = body.get("choices", [])
		for i: int in range(choices.size()):
			var choice: Dictionary = choices[i]
			if bool(choice.get("bye", false)):
				continue
			var target: String = choice.get("target", "")
			if target.is_empty():
				continue
			out.append("    [%s] = %s," % [
				_quote(DialogueModel.choice_key(slug, branch, i + 1)),
				_quote(target),
			])

	out.append("}")
	return "\n".join(out)


static func _functions() -> String:
	var lines: PackedStringArray = PackedStringArray()
	lines.append("function get_dialogue(ctx)")
	lines.append("    return BRANCHES[%s]" % _quote(DialogueModel.ENTRY))
	lines.append("end")
	lines.append("")
	lines.append("function on_choice(choice_number, ctx)")
	lines.append("    local shown = ctx.dialogue.choice_entity")
	lines.append("    if shown == nil then")
	lines.append("        return nil")
	lines.append("    end")
	lines.append("")
	lines.append("    local chosen = shown[choice_number]")
	lines.append("    if chosen == nil or chosen.key == nil then")
	lines.append("        return nil")
	lines.append("    end")
	lines.append("")
	lines.append("    local target = ROUTES[chosen.key]")
	lines.append("    if target == nil then")
	lines.append("        return nil")
	lines.append("    end")
	lines.append("")
	lines.append("    return BRANCHES[target]")
	lines.append("end")
	return "\n".join(lines)


## Lua 문자열 리터럴. 키와 분기 이름만 담기지만 따옴표와 역슬래시는 막는다.
static func _quote(value: String) -> String:
	var escaped := value.replace("\\", "\\\\").replace('"', '\\"')
	return '"%s"' % escaped
