class_name DialogueLogModel
extends RefCounted

## 기록의 대화 탭 규칙(서버 `dialogue_log`, journal spec R9). 씬 없이 시험한다.
##
## 서버가 정렬해 보낸 순서(최근 대화부터)를 그대로 둔다. 쪽 잇기는 `before_id` 로 하고,
## 화자 목록(`speakers`)과 외침(`shouts`)은 `before_id` 가 없는 첫 쪽 응답에만 온다.
## 응답이 요청을 되풀이하지 않으므로 두 키가 있는 응답을 첫 쪽으로 본다.

const VERB_REQUEST := "request_dialogue_log"
## 서버가 받는 한 쪽 최대 묶음 수(1~20)
const PAGE_LIMIT := 20

## 쪽마다 받은 묶음, 최근순
var records: Array[Dictionary] = []
## 거르기 목록. 첫 쪽에서 갱신한다
var speakers: Array[Dictionary] = []
var shouts: Array[Dictionary] = []
var more := false
## 거르는 화자(`npc_key`). 빈 문자열이면 모두
var filter := ""
## 요청을 보냈고 응답을 기다린다. 기다리는 동안 새 요청을 만들지 않는다
var loading := false
## 이 세션에 응답을 한 번이라도 받았는가
var received := false
## 펼친 묶음 id
var expanded: Dictionary = {}


func reset() -> void:
	records = []
	speakers = []
	shouts = []
	more = false
	filter = ""
	loading = false
	received = false
	expanded = {}


## 응답을 받는다. 첫 쪽이면 바꾸고 다음 쪽이면 뒤에 붙인다.
func apply(payload: Dictionary) -> void:
	var page: Array[Dictionary] = _dicts(payload.get("records"))
	var first := payload.has("speakers") or payload.has("shouts")
	if first:
		records = []
		expanded = {}
		speakers = _dicts(payload.get("speakers"))
		shouts = _dicts(payload.get("shouts"))
	for record: Dictionary in page:
		if not _has_id(Protocol.as_int(record.get("id"))):
			records.append(record)
	# 첫 쪽에서는 가장 최근 묶음 하나를 펼쳐 둔다
	if first and not records.is_empty():
		expanded[Protocol.as_int(records[0].get("id"))] = true
	more = Protocol.as_bool(payload.get("more"))
	loading = false
	received = true


## 첫 쪽 요청 params. 거르는 화자가 있으면 `npc_key` 를 넣는다.
func first_page_params() -> Dictionary:
	var params: Dictionary = {}
	if not filter.is_empty():
		params["npc_key"] = filter
	return params


## 다음(더 오래된) 쪽 요청 params. 받은 쪽 중 가장 작은 id 가 `before_id` 다.
func next_page_params() -> Dictionary:
	var params := first_page_params()
	params["before_id"] = oldest_id()
	return params


## 받은 묶음 중 가장 작은 id. 없으면 0
func oldest_id() -> int:
	var oldest := 0
	for record: Dictionary in records:
		var id := Protocol.as_int(record.get("id"))
		if oldest == 0 or id < oldest:
			oldest = id
	return oldest


func can_load_more() -> bool:
	return more and not loading and not records.is_empty()


func is_expanded(id: int) -> bool:
	return expanded.has(id)


func toggle(id: int) -> void:
	if expanded.has(id):
		expanded.erase(id)
	else:
		expanded[id] = true


## 번역할 수 있는 줄인가. 입력한 글(문자열)은 늘 그렇다. 키가 묶음에 없으면 거짓이다.
static func is_drawable(text: Variant, translator: TranslatorService) -> bool:
	if text is Dictionary:
		var message: Dictionary = text
		return translator.has_key(Protocol.as_string(message.get("key")))
	return true


## 줄 하나를 지금 언어로 그린다. 키를 번역하지 못하면 키 문자열을 보이지 않고 대체 줄을 쓴다.
## 화자 호칭은 서버가 준 이름(`speaker.name`)이다.
static func line_text(
	line: Dictionary, speaker_name: Variant, translator: TranslatorService
) -> String:
	if is_drawable(line.get("text"), translator):
		return DialogueModal.line_text(line, speaker_name, translator)
	var faded := {"who": line.get("who"), "text": translator.t("ui.journal.faded_line")}
	return DialogueModal.line_text(faded, speaker_name, translator)


## 외침 한 줄. 키를 번역하지 못하면 대체 줄이다.
static func shout_text(shout: Dictionary, translator: TranslatorService) -> String:
	var speaker: Variant = Protocol.as_dict(shout.get("speaker")).get("name")
	var key := Protocol.as_string(shout.get("key"))
	var text: String = (
		translator.t(key) if translator.has_key(key) else translator.t("ui.journal.faded_line"))
	return translator.t("ui.log.speaker_line", {"speaker": translator.pick(speaker), "text": text})


## 줄이 플레이어 쪽인가(색을 나눈다)
static func is_mine(line: Dictionary) -> bool:
	return Protocol.as_string(line.get("who")) == DialogueTranscript.WHO_ME


func _has_id(id: int) -> bool:
	for record: Dictionary in records:
		if Protocol.as_int(record.get("id")) == id:
			return true
	return false


static func _dicts(value: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item: Variant in Protocol.as_array(value):
		if item is Dictionary:
			var entry: Dictionary = item
			out.append(entry)
	return out
