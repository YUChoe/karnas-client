class_name DialogueEnd
extends RefCounted

## [대화 끝내기] 단추가 서버에 보내는 것. 작별 선택지는 목록에 보이지 않으므로(`DialogueTopics.rows`) 끝내는 길은
## 이 단추(Esc 두 번, 고를 것이 없을 때의 Enter 와 패드 A 도 같다)뿐이다.
##
## - 화면에 작별 선택지가 있으면 그 `index` 를 `dialogue_choice` 로 보낸다. 작별에 답하는 NPC 가 있어서다. 그
##   한마디가 오면 대화는 열려 있고, 한 번 더 끝내면 닫힌다
## - 없거나 다른 답을 기다리는 중이거나 작별이 거절되었으면 `dialogue_end` 를 보낸다
## - 보낸 것의 답을 기다리는 동안과 화면이 바뀐 직후(`DialogueTopics.locked`)에는 보내지 않는다

const VERB_CHOICE := "dialogue_choice"
const VERB_END := "dialogue_end"

## Esc 를 한 번 눌러 끝내기를 확인하는 중
var confirming := false

var _transcript: DialogueTranscript
var _topics: DialogueTopics
## 끝내려고 보낸 요청. 없으면 0
var _seq := 0
## 그 요청이 작별 선택지인가
var _parting := false
## 이 화면의 작별이 거절되었거나 답이 없었다
var _refused := false


func _init(transcript: DialogueTranscript, topics: DialogueTopics) -> void:
	_transcript = transcript
	_topics = topics


## 고를 줄도 글자 입력칸도 없어 끝내는 것만 남았는가
func only_way() -> bool:
	return _transcript.choices_enabled() and _topics.rows().is_empty() and not _transcript.text_input()


## 끝낸다. 작별 선택지를 보내 선택지를 막았으면 참이다.
func send(sender: ActionSender) -> bool:
	if sender == null or _seq != 0 or _topics.locked():
		return false
	confirming = false
	var index := -1 if _refused else _transcript.leave(_topics.farewell())
	_parting = index >= 0
	_seq = sender.send_action(VERB_CHOICE, "", {"choice": index}) if _parting else sender.send_action(VERB_END)
	if _seq == 0 and _parting:
		_parting = false
		_transcript.reject(null)
	return _parting


## 서버의 새 응답이 왔다. 작별 선택지를 보낸 뒤였으면 참이다.
func settle() -> bool:
	var parted := _parting
	_seq = 0
	_parting = false
	_refused = false
	return parted


## 요청이 거절되었거나 답이 없었다. 작별 선택지였으면 참이다. 다음에는 `dialogue_end` 로 끝낸다.
func failed(seq: int) -> bool:
	if seq == 0 or seq != _seq:
		return false
	var parted := _parting
	_seq = 0
	_parting = false
	_refused = _refused or parted
	return parted
