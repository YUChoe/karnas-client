class_name RejectionPolicy
extends RefCounted

## 거절 사유 코드별 처리 방침.
##
## 낙관적 버튼 구성이므로 `NOT_APPLICABLE` 은 정상 동작 범위다. 클라이언트의
## 버튼 추론이 서버 규칙과 어긋났다는 뜻이며 조용히 버튼을 지운다. 오류로
## 표시하지 않는다. 다만 서버가 `message` 를 실었으면(고정 사물 `obj.get.fixed`)
## 버튼을 지운 뒤 그 문장을 안내한다. 코드만으로는 왜 안 되는지 알 수 없다.
##
## 여기서는 무엇을 할지만 정하고 실제 처리는 화면과 조립 지점이 한다. 규칙과
## 실행을 나눠야 서버 없이 이 표를 검증할 수 있다.

enum Effect {
	## 해당 버튼을 지운다. 오류로 표시하지 않는다
	REMOVE_BUTTON,
	## `look` verb 로 방 정보를 재동기화한다
	RESYNC_ROOM,
	## 로그인 화면으로 전환한다
	RETURN_TO_LOGIN,
	## 안내를 표시한다
	SHOW_NOTICE,
	## 턴 대기를 표시한다
	SHOW_TURN_WAIT,
	## 수량 입력 상한을 조정한다
	ADJUST_QUANTITY,
	## 교체 확인을 제안한다
	CONFIRM_REPLACE,
	## 남은 시간을 표시한다
	SHOW_COOLDOWN,
	## 클라이언트 버그다. 로그만 남긴다
	LOG_CLIENT_BUG,
}

const EFFECTS := {
	Protocol.NOT_APPLICABLE: Effect.REMOVE_BUTTON,
	Protocol.NOT_FOUND: Effect.RESYNC_ROOM,
	Protocol.NOT_AUTHENTICATED: Effect.RETURN_TO_LOGIN,
	Protocol.PERMISSION_DENIED: Effect.SHOW_NOTICE,
	Protocol.WRONG_STATE: Effect.SHOW_NOTICE,
	Protocol.NOT_YOUR_TURN: Effect.SHOW_TURN_WAIT,
	Protocol.OUT_OF_RANGE: Effect.SHOW_NOTICE,
	Protocol.INSUFFICIENT_FUNDS: Effect.SHOW_NOTICE,
	Protocol.INSUFFICIENT_QUANTITY: Effect.ADJUST_QUANTITY,
	Protocol.INVENTORY_FULL: Effect.SHOW_NOTICE,
	Protocol.SLOT_OCCUPIED: Effect.CONFIRM_REPLACE,
	# 버튼을 지우지 않는다. STR 이 오르면 낄 수 있다
	Protocol.STR_REQUIRED: Effect.SHOW_NOTICE,
	Protocol.COOLDOWN: Effect.SHOW_COOLDOWN,
	Protocol.TARGET_REQUIRED: Effect.LOG_CLIENT_BUG,
	Protocol.INVALID_PARAMS: Effect.LOG_CLIENT_BUG,
	Protocol.INTERNAL_ERROR: Effect.SHOW_NOTICE,
	# 치장 지갑. 서버 문구(wallet.reject.*)를 보인다. COST_CHANGED 는 상점이 다시 확인받는다
	Protocol.UNKNOWN_SKIN: Effect.SHOW_NOTICE,
	Protocol.NOT_ON_SALE: Effect.SHOW_NOTICE,
	Protocol.ALREADY_OWNED: Effect.SHOW_NOTICE,
	Protocol.INVALID_SKIN: Effect.LOG_CLIENT_BUG,
	Protocol.NOT_OWNED: Effect.SHOW_NOTICE,
	Protocol.LISTED: Effect.SHOW_NOTICE,
	Protocol.COST_CHANGED: Effect.SHOW_NOTICE,
	Protocol.NEGATIVE_BALANCE: Effect.SHOW_NOTICE,
	Protocol.RATE_LIMITED: Effect.SHOW_COOLDOWN,
	# 경매장 단계 1. 서버 문구(obj.item_moved·server.busy)를 보인다. 소지품은 서버가 다시 보낸다
	Protocol.ITEM_MOVED: Effect.SHOW_NOTICE,
	Protocol.BUSY: Effect.SHOW_NOTICE,
	# 외형 표가 서버 카탈로그와 어긋났다. 외형 화면이 로그에 남기고 다시 그린다
	Protocol.INVALID_LOOK: Effect.LOG_CLIENT_BUG,
	# 경매장. 서버 문구(market.reject.*)나 코드별 문구를 경매장 창이 직접 보인다
	Protocol.MFA_REQUIRED: Effect.SHOW_NOTICE,
	Protocol.MFA_INVALID: Effect.SHOW_NOTICE,
	Protocol.MFA_NOT_ENROLLED: Effect.SHOW_NOTICE,
	Protocol.LOCKED: Effect.SHOW_COOLDOWN,
	Protocol.NOT_ELIGIBLE: Effect.SHOW_NOTICE,
	Protocol.SERVICE_UNAVAILABLE: Effect.SHOW_NOTICE,
	Protocol.EQUIPPED: Effect.SHOW_NOTICE,
	Protocol.BOUND: Effect.SHOW_NOTICE,
	Protocol.NOT_TRADABLE: Effect.SHOW_NOTICE,
	Protocol.PRICE_TOO_LOW: Effect.SHOW_NOTICE,
	Protocol.BAD_DURATION: Effect.SHOW_NOTICE,
	Protocol.LISTING_LIMIT: Effect.SHOW_NOTICE,
	Protocol.NOT_OPEN: Effect.SHOW_NOTICE,
	Protocol.ENDED: Effect.SHOW_NOTICE,
	Protocol.OWN_LISTING: Effect.SHOW_NOTICE,
	Protocol.WRONG_MODE: Effect.SHOW_NOTICE,
	Protocol.PRICE_CHANGED: Effect.CONFIRM_REPLACE,
	Protocol.BID_TOO_LOW: Effect.SHOW_NOTICE,
	Protocol.BID_LIMIT: Effect.SHOW_NOTICE,
	Protocol.HAS_BIDS: Effect.SHOW_NOTICE,
	Protocol.WEEKLY_BUY_LIMIT: Effect.SHOW_NOTICE,
	Protocol.SELLER_WEEKLY_CAP: Effect.SHOW_NOTICE,
	Protocol.OVERWEIGHT: Effect.SHOW_NOTICE,
	Protocol.INSUFFICIENT_SUPPLY: Effect.ADJUST_QUANTITY,
	Protocol.FAVORITE_LIMIT: Effect.SHOW_NOTICE,
	# 거래. 서버 문구(trade.reject.*)를 거래 창이 직접 보인다
	Protocol.TRADE_STALE: Effect.SHOW_NOTICE,
	Protocol.NPC_INSUFFICIENT_FUNDS: Effect.SHOW_NOTICE,
}

const NOTICE_PREFIX := "ui.rejection."

## 거절 안내를 그 화면이 직접 하는 verb. 이름 변경은 잔여 시간이 담겨 오고,
## EoL 흡수는 버튼이 그 화면에 있어 안내도 그 자리에 둔다.
const STATUS_SCREEN_VERBS: Array[String] = ["changename", "absorb"]

## 거절 안내를 대화 모달이 직접 하는 verb. 모달 기록에 남고 끝나면 로그 "대화" 탭으로 간다.
const DIALOGUE_MODAL_VERBS: Array[String] = ["dialogue_choice"]

## 거절 안내를 상점 화면이 직접 하는 verb. 구매·장착 결과와 같은 상점 안내 줄에 남는다.
const SHOP_SCREEN_VERBS: Array[String] = ["skin_buy", "skin_equip"]
## 외형 화면이 스스로 안내하는 verb(spec.client.char-appearance design 3.2)
const LOOK_SCREEN_VERBS: Array[String] = ["look_set"]
## 거절 안내를 재물 바치기 모달이 직접 하는 verb(instance-dungeon C2). 모달 아래 안내 줄에 남는다
const OFFER_MODAL_VERBS: Array[String] = ["offer"]
## 거절 안내를 경매장 창이 직접 하는 verb. 창 아래 안내 줄에 남는다(`MarketScreen`)
const MARKET_SCREEN_VERBS: Array[String] = MarketRules.ALL_VERBS

## 게임 행동의 거절·안내를 남길 곳(이슈 #45, item 79).
enum Sink {
	## 탐험 화면 로그 "전체"
	MAIN_LOG,
	## 전투 기록
	COMBAT_LOG,
	## 알림 줄. 로그가 없는 화면(소지품·캐릭터·읽기 등)에서만 쓴다
	NOTICE,
}

## 사용자에게 보일 문구가 없는 코드. 처리만 하고 말한다.
const SILENT_CODES: Array[String] = [
	Protocol.NOT_APPLICABLE,
	Protocol.NOT_FOUND,
	Protocol.NOT_AUTHENTICATED,
	Protocol.TARGET_REQUIRED,
	Protocol.INVALID_PARAMS,
]


## 모르는 코드는 안내를 표시한다. 조용히 삼키면 원인을 알 수 없다.
static func effect_for(reason_code: String) -> Effect:
	if EFFECTS.has(reason_code):
		return EFFECTS[reason_code]
	push_warning("알 수 없는 거절 코드: %s" % reason_code)
	return Effect.SHOW_NOTICE


## 사용자에게 오류로 보여야 하는 코드인가.
static func is_user_facing(reason_code: String) -> bool:
	return not SILENT_CODES.has(reason_code)


## 안내 문구의 번역 키. 문구가 없는 코드면 빈 문자열이다.
static func notice_key(reason_code: String) -> String:
	if not is_user_facing(reason_code):
		return ""
	if EFFECTS.has(reason_code):
		return NOTICE_PREFIX + reason_code
	return NOTICE_PREFIX + "unknown"


## 상태 화면이 그 거절을 안내하는가. 화면이 떠 있을 때만 맡긴다.
static func handled_by_status(verb: String, status_visible: bool) -> bool:
	return status_visible and STATUS_SCREEN_VERBS.has(verb)


## 대화 모달이 그 거절을 안내하는가. 선택은 모달에서만 보낸다.
static func handled_by_dialogue(verb: String) -> bool:
	return DIALOGUE_MODAL_VERBS.has(verb)


## 상점 화면이 그 거절을 안내하는가. 상점이 떠 있을 때만 맡긴다.
static func handled_by_shop(verb: String, shop_visible: bool) -> bool:
	return shop_visible and SHOP_SCREEN_VERBS.has(verb)


## 그 거절을 떠 있는 화면(대화 모달, 상점)이 직접 안내하는가. 그러면 공통 경로는 남기지 않는다.
static func handled_by_screen(verb: String, shop_visible: bool) -> bool:
	return handled_by_dialogue(verb) or handled_by_shop(verb, shop_visible) or LOOK_SCREEN_VERBS.has(verb)


## 바치기 모달이 그 거절을 안내하는가. 모달이 열려 있을 때만 맡긴다.
static func handled_by_offer(verb: String, offer_open: bool) -> bool:
	return offer_open and OFFER_MODAL_VERBS.has(verb)


## 경매장 창이 그 거절을 안내하는가. 창이 떠 있을 때만 맡긴다.
static func handled_by_market(verb: String, market_open: bool) -> bool:
	return verb == MarketRules.VERB_OPEN or (market_open and MARKET_SCREEN_VERBS.has(verb))


## 거래 창이 그 거절을 안내하는가. 창이 떠 있을 때만 맡긴다. 여는 요청의 거절은 창이 없으므로 공통 경로가 안내한다.
static func handled_by_trade(verb: String, trade_open: bool) -> bool:
	return trade_open and TradeRules.SCREEN_VERBS.has(verb)


## 거절·안내를 떠 있는 화면의 로그에 남긴다. 알림 줄은 로그와 눈이 갈리고 다음 안내가
## 덮으므로 로그가 없는 화면에서만 쓴다. 한 메시지는 한 곳에만 남는다.
static func sink_for(main_visible: bool, combat_visible: bool) -> Sink:
	if combat_visible:
		return Sink.COMBAT_LOG
	if main_visible:
		return Sink.MAIN_LOG
	return Sink.NOTICE


## 일반 안내 경로에서 띄울 메시지. `{"key", "params"}` 이며 띄울 것이 없으면
## 빈 dict 다.
##
## 서버가 `message` 를 실었으면 그것을 쓴다. 사유 코드만으로 화면을 구성할 수
## 없을 때만 담겨 온다(서버 `docs/protocol/server-to-client.md` 의
## `action_rejected`). 문구가 없는 코드(`NOT_APPLICABLE` 등)여도 마찬가지다.
## 없으면 사유 코드별 일반 문구다.
static func notice_message(payload: Dictionary) -> Dictionary:
	var message: Dictionary = Protocol.as_dict(payload.get("message"))
	var key := Protocol.as_string(message.get("key"))
	if not key.is_empty():
		return {"key": key, "params": Protocol.as_dict(message.get("params"))}

	var code := Protocol.as_string(payload.get("reason_code"), "UNKNOWN")
	var fallback := notice_key(code)
	if fallback.is_empty():
		return {}
	return {"key": fallback, "params": {"reason_code": code}}
