class_name DialogueTranscript
extends RefCounted

## 대화 한 인스턴스 동안 오간 발화와 내 선택의 누적 기록(UI/UX design "대화 모달").
##
## 씬 없이 테스트한다. 저장하지 않는다(Q3). 대화가 끝나면 기록을 돌려주고 그쪽이
## 로그 "대화" 탭으로 옮긴다.
##
## | 상태 | 들어오는 때 |
## |---|---|
## | IDLE | 아직 대화가 없다 |
## | OPEN | 새 `dialogue_id`(기록을 비우고 시작) 또는 같은 id 의 다음 응답, 거절 |
## | WAITING | 선택지를 골랐거나 글을 보냈다. 다음 응답이나 거절까지 선택지와 입력칸을 막는다 |
## | CLOSED | `is_active` 거짓(상태 저장소가 비움) |

enum State { IDLE, OPEN, WAITING, CLOSED }

const WHO_NPC := "npc"
const WHO_ME := "me"
const WHO_SYSTEM := "system"
## 대사에 끼어든 능력치·스킬의 목소리 줄(`lines[].voice`). NPC 의 말이 아니다
const WHO_VOICE := "voice"
## 외형 바꾸기 입력 종류(재단사). 글자 입력이 아니다
const KIND_LOOK := "look"

var state: State = State.IDLE
var dialogue_id := ""
## 화자 이름(언어별 dict)
var speaker: Variant = null
## 마지막으로 끝난 기록의 화자. 새 `dialogue_id` 가 바로 오면 `speaker` 는 새 화자로 바뀐다
var finished_speaker: Variant = null
## {"who": WHO_*, "text": Variant}. text 는 키 payload, 언어별 dict, 문자열 중 하나다.
## WHO_VOICE 줄은 서버 `voice`(`{kind, id}`)를 "voice" 로 함께 갖는다
var lines: Array[Dictionary] = []
## 마지막 서버 응답의 첫 줄 번호(`lines`). 바로 앞이 내가 고른 말이면 그 줄
var response_start := 0
## 지금 고를 수 있는 선택지. 서버 순서 그대로 {"index", "text", "topic"?, "farewell"?}
var choices: Array[Dictionary] = []
## 선택지를 묶을 주제 `{"id", "text"}`(item 308). 보내지 않는 서버면 비어 있다
var topics: Array = []
## 서버가 요청한 글자 입력 `{"kind", "max_length"}`(item 115). 요청이 없으면 빈 dict
var input: Dictionary = {}
## 답을 기다리는 내 작별. NPC 가 한마디 하면 그 앞에 남기고, 바로 끝나면 남기지 않는다
var _parting: Variant = null


func is_open() -> bool:
	return state == State.OPEN or state == State.WAITING


## 상태 저장소의 `dialogue` 를 반영한다. 끝난 기록이 있으면 돌려준다.
##
## 빈 dict 는 대화가 끝났다는 뜻이다. 다른 `dialogue_id` 가 오면 앞 기록을 끝내고
## 새로 시작한다.
func apply(dialogue: Dictionary) -> Array[Dictionary]:
	var id := Protocol.as_string(dialogue.get("dialogue_id"))
	var finished: Array[Dictionary] = []
	if is_open() and (dialogue.is_empty() or id != dialogue_id):
		finished = lines.duplicate()
		finished_speaker = speaker
		_parting = null
		state = State.CLOSED
		choices.clear()
		input = {}
	if dialogue.is_empty():
		return finished

	if not is_open():
		state = State.OPEN
		dialogue_id = id
		lines.clear()
	elif _parting != null:
		lines.append({"who": WHO_ME, "text": _parting})
	_parting = null
	speaker = Protocol.as_dict(dialogue.get("speaker")).get("name")
	# 이번 응답의 첫 줄. 바로 앞이 내가 고른 말이면 그 줄부터다(대사 칸 스크롤이 쓴다)
	response_start = lines.size()
	if response_start > 0 and Protocol.as_string(lines[response_start - 1].get("who")) == WHO_ME:
		response_start -= 1
	for value: Variant in Protocol.as_array(dialogue.get("lines")):
		var voice := DialogueVoice.of(value)
		if voice.is_empty():
			lines.append({"who": WHO_NPC, "text": value})
		else:
			lines.append({"who": WHO_VOICE, "text": value, "voice": voice})
	choices.clear()
	for value: Variant in Protocol.as_array(dialogue.get("choices")):
		choices.append(Protocol.as_dict(value))
	topics = Protocol.as_array(dialogue.get("topics"))
	input = Protocol.as_dict(dialogue.get("input"))
	state = State.OPEN
	return finished


## 서버 순번(1부터)의 선택지를 고른다. 보낼 서버 `index` 를 돌려준다. 고를 수 없으면 -1.
func choose(number: int) -> int:
	if state != State.OPEN or number < 1 or number > choices.size():
		return -1
	var choice := choices[number - 1]
	lines.append({"who": WHO_ME, "text": choice.get("text")})
	state = State.WAITING
	return Protocol.as_int(choice.get("index"), -1)


## 서버 순번(1부터)의 작별로 대화를 끝낸다. 보낼 서버 `index` 를 돌려준다. 고를 수 없으면 -1.
func leave(number: int) -> int:
	if state != State.OPEN or number < 1 or number > choices.size():
		return -1
	_parting = choices[number - 1].get("text")
	state = State.WAITING
	return Protocol.as_int(choices[number - 1].get("index"), -1)


## 입력칸의 글을 보낸다. 앞뒤 공백을 지운 글을 돌려준다. 보낼 수 없으면 빈 문자열.
## 내 발화로 남기고 응답까지 선택지와 입력칸을 막는다.
func submit(text: String) -> String:
	var value := text.strip_edges()
	if not input_enabled() or value.is_empty():
		return ""
	lines.append({"who": WHO_ME, "text": value})
	state = State.WAITING
	return value


func input_enabled() -> bool:
	return state == State.OPEN and text_input()


## 글자 입력칸을 띄울 요청인가. 외형 입력(`kind` 가 `look`)은 외형 화면이 맡는다(`LookEntry`)
func text_input() -> bool:
	return not input.is_empty() and Protocol.as_string(input.get("kind")) != KIND_LOOK


## 고른 선택이 거절되거나 응답이 없었다. 선택지를 되살리고 사유 한 줄을 남긴다.
func reject(reason: Variant) -> bool:
	if state != State.WAITING:
		return false
	_parting = null
	if reason != null:
		lines.append({"who": WHO_SYSTEM, "text": reason})
	state = State.OPEN
	return true


## 이 대화에서 이미 고른 답의 글(지금 언어). 같은 질문이 화면마다 다른 키로 오므로 글로 견준다.
## 거절되거나 응답이 없던 답은 뺀다.
func asked_texts(translator: TranslatorService) -> Dictionary:
	var out: Dictionary = {}
	for i: int in lines.size():
		var failed := i + 1 < lines.size() and Protocol.as_string(lines[i + 1].get("who")) == WHO_SYSTEM
		if Protocol.as_string(lines[i].get("who")) == WHO_ME and not failed:
			out[translator.text_of(lines[i].get("text"))] = true
	return out


func choices_enabled() -> bool:
	return state == State.OPEN
