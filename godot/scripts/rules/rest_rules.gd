class_name RestRules
extends RefCounted

## 탐험 화면 휴식 토글 규칙.
##
## 서버 `player_state.player.resting` 이 참이면 일어서기(`stand`), 거짓이면
## 쉬기(`rest`)다. 대화 중이면 서버가 거절하므로 버튼을 끈다. 전투 화면에는
## 두지 않는다. 결과는 서버의 다음 `player_state` 로만 바뀐다.

const VERB_REST := "rest"
const VERB_STAND := "stand"


## 보낼 verb.
static func verb_for(player: Dictionary) -> String:
	return VERB_STAND if Protocol.as_bool(player.get("resting")) else VERB_REST


## 버튼 글자 번역 키.
static func label_key(player: Dictionary) -> String:
	return "ui.rest.stand" if Protocol.as_bool(player.get("resting")) else "ui.rest.rest"


## 버튼을 끌지.
static func disabled(player: Dictionary) -> bool:
	return Protocol.as_bool(player.get("in_dialogue"))
