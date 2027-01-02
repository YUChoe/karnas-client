extends TestCase

## 끝난 대화를 로그 "대화" 탭으로 옮길 때의 화자(`transcript_closed`).
## 앞 대화가 `is_active: false` 없이 새 `dialogue_id` 로 바로 바뀌어도 앞 줄은 앞 화자 이름으로 남는다.

const MODAL_SCENE := preload("res://scenes/dialogue/dialogue_modal.tscn")
const FIRST := "9c4e1a55-0000-4000-8000-000000000101"
const SECOND := "9c4e1a55-0000-4000-8000-000000000102"
const ALDRIC := {"en": "Aldric", "ko": "알드릭"}
const MARCUS := {"en": "Brother Marcus", "ko": "마르쿠스 수도사"}

var _translator: TranslatorService = null
var _state: GameStateStore = null
var _modal: DialogueModal = null
## transcript_closed 가 보낸 것. {"lines", "speaker"}
var _closed: Array[Dictionary] = []


func before_each() -> void:
	for node: Node in [_modal, _state, _translator]:
		if node != null:
			node.free()
	_translator = TranslatorService.new()
	_translator.load_translations()
	_translator.set_locale("ko")
	_state = GameStateStore.new()
	_modal = MODAL_SCENE.instantiate()
	_notify_ready(_modal)
	_modal.bind(_state, _translator, null)
	_closed = []
	_modal.transcript_closed.connect(func(lines: Array[Dictionary], speaker: Variant, _left: bool) -> void:
		_closed.append({"lines": lines, "speaker": speaker}))


func _notify_ready(node: Node) -> void:
	for child: Node in node.get_children():
		_notify_ready(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)


static func _dialogue(id: String, name: Dictionary, line: String, choices: Array = []) -> Dictionary:
	return {
		"dialogue_id": id,
		"speaker": {"id": "3914fbe8-0000-4000-8000-000000000101", "name": name},
		"lines": [{"en": line, "ko": line}],
		"choices": choices,
		"is_active": true,
		"input": null,
	}


func _closed_texts(index: int) -> Array[String]:
	var out: Array[String] = []
	var entry := _closed[index]
	var lines: Array[Dictionary] = entry.get("lines")
	for line: Dictionary in lines:
		out.append(DialogueModal.line_text(line, entry.get("speaker"), _translator))
	return out


func test_새_dialogue_id_가_바로_와도_앞_줄은_앞_화자다() -> void:
	_state.apply_dialogue(_dialogue(FIRST, ALDRIC, "No seam."))
	_state.apply_dialogue(_dialogue(SECOND, MARCUS, "Bring me ten."))
	assert_eq(_closed.size(), 1)
	assert_eq(_closed[0].get("speaker"), ALDRIC)
	assert_eq(_closed_texts(0), ["알드릭: \"No seam.\""] as Array[String])
	assert_eq(_modal.transcript().speaker, MARCUS, "지금 창은 새 화자")


func test_같은_dialogue_id_의_보통_대화는_전과_같다() -> void:
	_state.apply_dialogue(_dialogue(FIRST, ALDRIC, "Give it here.", [{"index": 2, "text": "Here."}]))
	_modal.choose(1)
	_state.apply_dialogue(_dialogue(FIRST, ALDRIC, "No seam."))
	assert_eq(_closed.size(), 0, "같은 대화는 이어진다")
	_state.apply_dialogue({"dialogue_id": FIRST, "is_active": false})
	assert_eq(_closed.size(), 1)
	assert_eq(_closed[0].get("speaker"), ALDRIC)
	assert_eq(_closed_texts(0), [
		"알드릭: \"Give it here.\"", "나: \"Here.\"", "알드릭: \"No seam.\"",
	] as Array[String])


func test_닫힌_뒤_새_대화를_닫으면_새_화자다() -> void:
	_state.apply_dialogue(_dialogue(FIRST, ALDRIC, "No seam."))
	_state.apply_dialogue({"dialogue_id": FIRST, "is_active": false})
	_state.apply_dialogue(_dialogue(SECOND, MARCUS, "Bring me ten."))
	_state.apply_dialogue({"dialogue_id": SECOND, "is_active": false})
	assert_eq(_closed.size(), 2)
	assert_eq(_closed[0].get("speaker"), ALDRIC)
	assert_eq(_closed[1].get("speaker"), MARCUS)
	assert_eq(_closed_texts(1), ["마르쿠스 수도사: \"Bring me ten.\""] as Array[String])
