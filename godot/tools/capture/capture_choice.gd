extends RefCounted

## 의뢰 녹화(`capture_quest.gd`)가 대화의 선택지를 누르는 자리.
##
## 서버 순서의 선택지가 대화 창의 어느 줄인지 찾는다. 화면의 줄은 주제와 작별 때문에 서버 순서와 다르다.

const PAUSE := 0.4


## `at` 번째 선택지의 줄이 보이게 주제를 여닫고 굴린 뒤 누를 자리를 돌려준다.
static func reach(quest: Node, choices: Array, at: int) -> Dictionary:
	var modal: DialogueModal = quest.call("_shown", "DialogueModal")
	var spec := spot(modal._topics, choices, at)
	while spec.has("first"):
		await quest.call("_tap", spec)
		await quest.call("_pause", PAUSE)
		spec = spot(modal._topics, choices, at)
	if spec.has("choice"):
		var box: Control = quest.call("_shown", "ChoiceButtons")
		await quest.call("_reveal", box.get_child(Protocol.as_int(spec["choice"]) - 1))
	return spec


## `at` 번째(0부터) 선택지를 누를 자리(`CaptureMovie` 의 tap). 주제에 가려 있으면 먼저 누를 줄을 "first" 와 함께
## 돌려준다. 작별은 줄이 없어 [대화 끝내기]다.
static func spot(topics: DialogueTopics, choices: Array, at: int) -> Dictionary:
	var choice := Protocol.as_dict(choices[at])
	if DialogueTopics.is_farewell(choice):
		return {"node": "DialogueEnd"}
	var rows := topics.rows()
	var line := rows.find_custom(func(row: Dictionary) -> bool: return row.get("number") == at + 1)
	if line >= 0:
		return {"choice": line + 1}
	if not topics.opened.is_empty():
		return {"choice": rows.size(), "first": true}
	line = rows.find_custom(func(row: Dictionary) -> bool: return row.get("topic") == choice.get("topic"))
	return {"choice": line + 1, "first": true}
