class_name DialogueTopics
extends RefCounted

## 선택지를 주제로 묶는 규칙(item 308). 씬 없이 시험한다. 서버가 `topics` 와 `choices[].topic` 을 보낸 대화만 묶는다.
##
## - 선택지가 `GROUP_FROM` 개 이상일 때 묶는다(작별도 센다). 한 번 묶은 대화는 끝날 때까지 묶는다(답마다 모양이 바뀌지 않게)
## - 첫 화면은 묶지 않은 답(서버 순서), 주제(서버 순서) 순이다. 질문이 하나뿐인 주제는 그 질문을 바로 보인다
## - 주제를 열면 그 질문들과 뒤로가 보인다. 여닫는 것은 서버에 보내지 않는다
## - 대답을 들은 뒤에도 연 주제에 머문다. 주제가 없어졌거나 이 대화에서 처음 보는 묶지 않은 답이 생기면 첫
##   화면으로 돌아간다. 새로 생긴 의뢰 답을 놓치지 않게 하려는 것이다
## - 작별(`farewell` 이 참이거나 공용 "안녕히.")은 줄로 보이지 않는다. [대화 끝내기] 단추가 대신한다(`DialogueEnd`)
## - 화면이 바뀐 뒤 `LOCK_MS` 동안 고르기를 받지 않는다. 빠르게 두 번 누른 숫자가 새 화면의 답을 고르지 않게 한다

const GROUP_FROM := 7
const LOCK_MS := 250
const FAREWELL_KEY := "npc.dialogue.farewell"

## 지금 시각(ms). 시험이 바꾼다
var now_ms: Callable = Callable(Time, "get_ticks_msec")
## 연 주제의 id. 첫 화면이면 빈 문자열
var opened := ""

var _dialogue_id := ""
var _grouped := false
## 이 대화에서 본 묶지 않은 답의 글. 언어를 바꿔도 견줄 수 있게 서버 값 그대로 둔다
var _seen: Array = []
var _locked_until := 0
## 지금 선택지. 서버 순서 그대로다
var _choices: Array[Dictionary] = []
## 주제 id → 이름. 서버 순서다
var _names: Dictionary = {}


## 서버의 새 응답을 받는다.
func apply(transcript: DialogueTranscript, translator: TranslatorService) -> void:
	lock()
	if transcript.dialogue_id != _dialogue_id or not transcript.is_open():
		_dialogue_id = transcript.dialogue_id
		_grouped = false
		_seen.clear()
		opened = ""
	_choices = transcript.choices.duplicate()
	_names.clear()
	for value: Variant in transcript.topics:
		var topic := Protocol.as_dict(value)
		_names[Protocol.as_string(topic.get("id"))] = topic.get("text")
	_grouped = _grouped or (_choices.size() >= GROUP_FROM and not _members().is_empty())
	var seen := _seen.map(func(text: Variant) -> String: return translator.text_of(text))
	var fresh := false
	for choice: Dictionary in _choices:
		var text: Variant = choice.get("text")
		if _topic_of(choice).is_empty() and not is_farewell(choice) and not seen.has(translator.text_of(text)):
			fresh = true
			_seen.append(text)
	if fresh or not _members().has(opened):
		opened = ""


## 지금 화면의 줄. `{"number": 선택지의 서버 순번}`, `{"topic": id, "count": 질문 수}`, `{"back": true}` 중 하나다.
func rows() -> Array[Dictionary]:
	var members := _members() if _grouped else {}
	var out: Array[Dictionary] = []
	if members.has(opened):
		for number: int in members[opened]:
			out.append({"number": number})
		out.append({"back": true})
		return out
	for i: int in _choices.size():
		if not is_farewell(_choices[i]) and not members.has(_topic_of(_choices[i])):
			out.append({"number": i + 1})
	for id: String in members:
		var numbers: Array = members[id]
		out.append({"topic": id, "count": numbers.size()})
	return out


## 작별 선택지의 서버 순번(1부터). 없으면 0
func farewell() -> int:
	return _choices.find_custom(is_farewell) + 1


## 주제의 이름(서버 값).
func name_of(id: String) -> Variant:
	return _names.get(id)


func open(id: String) -> void:
	opened = id
	lock()


## 연 주제를 닫고 그 주제의 줄 번호(0부터)를 돌려준다. 열려 있지 않으면 -1.
func close() -> int:
	var id := opened
	if id.is_empty():
		return -1
	open("")
	return rows().find_custom(func(row: Dictionary) -> bool: return row.get("topic") == id)


func lock() -> void:
	_locked_until = _now() + LOCK_MS


func locked() -> bool:
	return _now() < _locked_until


static func is_farewell(choice: Dictionary) -> bool:
	return Protocol.as_bool(choice.get("farewell")) \
		or Protocol.as_string(Protocol.as_dict(choice.get("text")).get("key")) == FAREWELL_KEY


## 질문이 둘 이상인 주제 → 그 질문들의 서버 순번
func _members() -> Dictionary:
	var out: Dictionary = {}
	for id: String in _names:
		var numbers: Array[int] = []
		for i: int in _choices.size():
			if _topic_of(_choices[i]) == id and not is_farewell(_choices[i]):
				numbers.append(i + 1)
		if numbers.size() > 1:
			out[id] = numbers
	return out


## 선택지의 주제. 없거나 이름이 오지 않은 주제면 빈 문자열
func _topic_of(choice: Dictionary) -> String:
	var id := Protocol.as_string(choice.get("topic"))
	return id if _names.has(id) else ""


func _now() -> int:
	return Protocol.as_int(now_ms.call())
