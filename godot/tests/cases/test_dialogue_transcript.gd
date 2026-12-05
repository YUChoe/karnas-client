extends TestCase

## 대화 기록 상태 모델(UI/UX tasks 3.3): 같은 `dialogue_id` 누적, 새 id 에서 비움,
## 거절 시 open 복귀, 닫힘 이관.

const FIRST := "9c4e1a55-0000-0000-0000-000000000007"
const SECOND := "9c4e1a55-0000-0000-0000-000000000008"

var _transcript: DialogueTranscript = null


func before_each() -> void:
	_transcript = DialogueTranscript.new()


static func dialogue(id: String, line: String, choices: Array = []) -> Dictionary:
	return {
		"dialogue_id": id,
		"speaker": {"id": "2be3c315-0000-0000-0000-000000000008",
			"name": {"en": "Smuggler", "ko": "밀수꾼"}},
		"lines": [{"en": line, "ko": line}],
		"choices": choices,
		"is_active": true,
	}


static func two_choices() -> Array:
	return [
		{"index": 3, "text": {"en": "Show me.", "ko": "보여줘."}},
		{"index": 7, "text": {"en": "Not now.", "ko": "나중에."}},
	]


func test_처음에는_idle_이다() -> void:
	assert_eq(_transcript.state, DialogueTranscript.State.IDLE)
	assert_false(_transcript.is_open())
	assert_true(_transcript.apply({}).is_empty(), "열린 적 없는 대화는 넘길 기록이 없다")


func test_새_대화는_open_이고_선택지를_받는다() -> void:
	_transcript.apply(dialogue(FIRST, "Psst.", two_choices()))
	assert_eq(_transcript.state, DialogueTranscript.State.OPEN)
	assert_eq(_transcript.lines.size(), 1)
	assert_eq(_transcript.choices.size(), 2)
	assert_true(_transcript.choices_enabled())


func test_같은_id_는_발화를_누적한다() -> void:
	_transcript.apply(dialogue(FIRST, "Psst.", two_choices()))
	assert_eq(_transcript.choose(1), 3, "보내는 값은 서버 index")
	var finished := _transcript.apply(dialogue(FIRST, "Here.", []))
	assert_true(finished.is_empty())
	assert_eq(_transcript.lines.size(), 3, "NPC, 나, NPC")
	assert_eq(_transcript.lines[1].get("who"), DialogueTranscript.WHO_ME)
	assert_eq(_transcript.state, DialogueTranscript.State.OPEN)
	assert_true(_transcript.choices.is_empty(), "선택지는 교체")


func test_새_id_는_앞_기록을_끝내고_비운다() -> void:
	_transcript.apply(dialogue(FIRST, "Psst.", two_choices()))
	_transcript.choose(2)
	var finished := _transcript.apply(dialogue(SECOND, "Hello.", []))
	assert_eq(finished.size(), 2, "앞 대화의 NPC·나 두 줄을 넘긴다")
	assert_eq(_transcript.dialogue_id, SECOND)
	assert_eq(_transcript.lines.size(), 1)
	assert_eq(_transcript.state, DialogueTranscript.State.OPEN)


func test_고르면_waiting_이고_선택지가_막힌다() -> void:
	_transcript.apply(dialogue(FIRST, "Psst.", two_choices()))
	_transcript.choose(1)
	assert_eq(_transcript.state, DialogueTranscript.State.WAITING)
	assert_false(_transcript.choices_enabled())
	assert_eq(_transcript.choose(2), -1, "응답 전 두 번째 선택은 보내지 않는다")
	assert_eq(_transcript.lines.size(), 2)


func test_범위_밖_순번은_고르지_않는다() -> void:
	_transcript.apply(dialogue(FIRST, "Psst.", two_choices()))
	assert_eq(_transcript.choose(0), -1)
	assert_eq(_transcript.choose(3), -1)
	assert_eq(_transcript.state, DialogueTranscript.State.OPEN)


func test_거절되면_open_으로_돌아가고_사유를_남긴다() -> void:
	_transcript.apply(dialogue(FIRST, "Psst.", two_choices()))
	assert_false(_transcript.reject({"key": "x"}), "기다리는 선택이 없으면 무시")
	_transcript.choose(1)
	assert_true(_transcript.reject({"key": "ui.notice.request_timeout", "params": {}}))
	assert_eq(_transcript.state, DialogueTranscript.State.OPEN)
	assert_true(_transcript.choices_enabled())
	var last: Dictionary = _transcript.lines.back()
	assert_eq(last.get("who"), DialogueTranscript.WHO_SYSTEM)


func test_is_active_거짓이면_closed_이고_기록을_넘긴다() -> void:
	_transcript.apply(dialogue(FIRST, "Psst.", two_choices()))
	_transcript.choose(1)
	var finished := _transcript.apply({})
	assert_eq(_transcript.state, DialogueTranscript.State.CLOSED)
	assert_false(_transcript.is_open())
	assert_eq(finished.size(), 2)
	assert_true(_transcript.choices.is_empty())
	assert_true(_transcript.apply({}).is_empty(), "두 번 넘기지 않는다")


func test_입력_요청을_받고_보낸_글을_내_발화로_남긴다() -> void:
	var asked := dialogue(FIRST, "Your name?", [])
	asked["input"] = {"kind": "display_name", "max_length": 12}
	_transcript.apply(asked)
	assert_true(_transcript.input_enabled())
	assert_eq(_transcript.submit("   "), "", "빈 글은 보내지 않는다")
	assert_eq(_transcript.submit("  Rowan "), "Rowan", "앞뒤 공백을 지운다")
	assert_eq(_transcript.state, DialogueTranscript.State.WAITING)
	assert_false(_transcript.input_enabled(), "응답까지 입력칸을 막는다")
	assert_eq(_transcript.lines[-1], {"who": DialogueTranscript.WHO_ME, "text": "Rowan"})
	assert_eq(_transcript.submit("Again"), "", "기다리는 동안은 보내지 않는다")


func test_입력_요청이_없으면_보내지_않는다() -> void:
	_transcript.apply(dialogue(FIRST, "Psst.", two_choices()))
	assert_true(_transcript.input.is_empty())
	assert_eq(_transcript.submit("Rowan"), "")
	var with_null := dialogue(FIRST, "Hm.", [])
	with_null["input"] = null
	_transcript.apply(with_null)
	assert_true(_transcript.input.is_empty(), "null 은 요청 없음")


func test_입력_거절이면_다시_쓸_수_있고_닫히면_요청을_지운다() -> void:
	var asked := dialogue(FIRST, "Your name?", [])
	asked["input"] = {"kind": "display_name", "max_length": 12}
	_transcript.apply(asked)
	_transcript.submit("Rowan")
	assert_true(_transcript.reject(null))
	assert_true(_transcript.input_enabled())
	_transcript.apply({})
	assert_true(_transcript.input.is_empty())
	assert_false(_transcript.input_enabled())
