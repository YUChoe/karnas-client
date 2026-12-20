class_name JournalModel
extends RefCounted

## 기록(저널) 표시 규칙(journal spec R8, design 7.1~7.2). 씬 없이 테스트한다.
##
## 서버 `quest_log` 값으로만 그린다. NPC 기억이나 플레이어 표식과 섞지 않는다(R8.6).
## 정렬은 서버가 한다. 여기서는 진행 중과 끝난 일로 나눌 뿐 순서를 바꾸지 않는다.

const VERB_REQUEST := "request_quests"

const TAB_ACTIVE := "active"
const TAB_DONE := "done"
## 대화 기록 탭. 서버가 `dialogue_log` 기능을 알릴 때만 켠다. 퀘스트 목록이 아니므로 `TABS` 에 없다
const TAB_DIALOGUE := "dialogue"
const TABS: Array[String] = [TAB_ACTIVE, TAB_DONE]

const STATUS_IN_PROGRESS := "in_progress"
const STATUS_COMPLETED := "completed"
const STATUS_FAILED := "failed"

## 시작·완료 알림 키 접두(server design 5.1). 클라이언트 `system.json` 에 문장이 있다
const NOTICE_PREFIX := "system.quest."


## 진입점(머리줄 [기록], J)을 켤 때인가. 서버가 기능을 알리고 첫 `quest_log` 를 받은 뒤다.
static func available(state: GameStateStore) -> bool:
	return state.has_feature(Protocol.FEATURE_JOURNAL) and state.quest_log_received


## 대화 탭을 보일 때인가. 옛 서버(기능을 알리지 않는다)에서는 감춘다.
static func dialogue_available(state: GameStateStore) -> bool:
	return state.has_feature(Protocol.FEATURE_DIALOGUE_LOG)


## 탭에 들어갈 항목. 서버 순서를 지킨다. 모르는 상태는 어느 탭에도 넣지 않는다.
static func entries(quests: Array, tab: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for value: Variant in quests:
		var entry := Protocol.as_dict(value)
		if tab_of(entry) == tab:
			out.append(entry)
	return out


## 항목이 속한 탭. 모르는 상태면 빈 문자열.
static func tab_of(entry: Dictionary) -> String:
	match Protocol.as_string(entry.get("status")):
		STATUS_IN_PROGRESS:
			return TAB_ACTIVE
		STATUS_COMPLETED, STATUS_FAILED:
			return TAB_DONE
	return ""


## 실패한 일인가. 끝난 일 탭에서 "그만둔 일" 꼬리표를 붙인다(J8).
static func is_failed(entry: Dictionary) -> bool:
	return Protocol.as_string(entry.get("status")) == STATUS_FAILED


## 줄 끝에 보일 게임 날짜. 진행 중은 시작한 날, 끝난 일은 끝난 날. 없으면 -1.
static func day_of(entry: Dictionary) -> int:
	var field := "started_day" if tab_of(entry) == TAB_ACTIVE else "completed_day"
	return Protocol.as_int(entry.get(field), -1)


## 단계 문구 메시지. 실패한 일과 서버가 null 로 보낸 항목은 빈 Dictionary.
static func stage_text(entry: Dictionary) -> Dictionary:
	if is_failed(entry):
		return {}
	return Protocol.as_dict(entry.get("stage_text"))


## `event` 가 퀘스트 시작·완료 알림인가. 기록이 열려 있으면 목록을 다시 요청한다(R8.7).
static func is_notice(event: Dictionary) -> bool:
	var key := Protocol.as_string(Protocol.as_dict(event.get("message")).get("key"))
	return key.begins_with(NOTICE_PREFIX)
