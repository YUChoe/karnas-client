class_name MarketRules
extends RefCounted

## 게임 안 경매장 표시 규칙(서버 `ingame-auction`, client-to-server.md "경매장").
##
## 판정은 서버가 한다. 이곳은 화면이 쓰는 순수 계산과 문구 키 고르기만 한다. 수수료와
## 등록비, 최소 가격, 기간은 `market_state.config` 로 오는 값이며 숫자를 코드에 박지 않는다.

const VERB_OPEN := "market_open"
const VERB_UNLOCK := "market_unlock"
const VERB_SEARCH := "market_search"
const VERB_DETAIL := "market_detail"
const VERB_MINE := "market_mine"
const VERB_POST := "market_post"
const VERB_BUY := "market_buy"
const VERB_BID := "market_bid"
const VERB_CANCEL := "market_cancel"
const VERB_CLAIM := "market_claim"

## 2단계 인증 코드가 필요한 쓰기. 서버가 `MFA_REQUIRED` 로 거절한다
const WRITE_VERBS: Array[String] = [VERB_POST, VERB_BUY, VERB_BID, VERB_CANCEL, VERB_CLAIM]
const ALL_VERBS: Array[String] = [
	VERB_OPEN, VERB_UNLOCK, VERB_SEARCH, VERB_DETAIL, VERB_MINE,
	VERB_POST, VERB_BUY, VERB_BID, VERB_CANCEL, VERB_CLAIM,
]

const MODE_FIXED := "fixed"
const MODE_AUCTION := "auction"
const CATEGORIES: Array[String] = ["weapon", "armor", "consumable", "material", "readable", "misc"]
const MODES: Array[String] = [MODE_FIXED, MODE_AUCTION]
const SORTS: Array[String] = ["ends", "new", "price_asc", "price_desc"]
const DEFAULT_SORT := "ends"
## 검색어 상한(계약 `q` 최대 50자)
const QUERY_MAX := 50
const CODE_LENGTH := 6

## 로그와 디버그 출력에 남기지 않을 값. verb → params 키
const SECRET_PARAMS := {VERB_UNLOCK: ["code"]}
const MASK := "***"

const MFA_UNENROLLED := "unenrolled"
const MFA_LOCKED := "locked"
const MFA_UNLOCKED := "unlocked"

const HOUR := 3600.0
const MINUTE := 60.0


static func is_market_verb(verb: String) -> bool:
	return ALL_VERBS.has(verb)


static func is_write(verb: String) -> bool:
	return WRITE_VERBS.has(verb)


## 로그에 남겨도 되는 params 사본. 인증 코드는 가린다.
static func redact(verb: String, params: Dictionary) -> Dictionary:
	if not SECRET_PARAMS.has(verb):
		return params
	var copy := params.duplicate()
	for key: Variant in Protocol.as_array(SECRET_PARAMS[verb]):
		if copy.has(key):
			copy[key] = MASK
	return copy


## 경매인 엔티티에 [경매장 열기] 를 낼까. 서버가 기능을 알렸고 엔티티가 `auction_house` 를 가질 때만이다.
static func offers_market(entity: Dictionary, market_enabled: bool) -> bool:
	return market_enabled and Protocol.as_bool(entity.get("auction_house"))


## 앱 코드 입력. 공백과 `-` 는 서버가 무시하므로 보내기 전에 지운다. 6자리 숫자가 아니면 빈 문자열이다
static func clean_code(raw: String) -> String:
	var code := raw.replace(" ", "").replace("-", "")
	if code.length() != CODE_LENGTH or not code.is_valid_int():
		return ""
	return code


## 검색 params. 기본값은 싣지 않는다(서버 기본: 전체, 마감 임박 순, 1쪽).
static func search_params(query: String, category: String, mode: String, sort: String, page: int) -> Dictionary:
	var params: Dictionary = {}
	var q := query.strip_edges().left(QUERY_MAX)
	if not q.is_empty():
		params["q"] = q
	if CATEGORIES.has(category):
		params["category"] = category
	if MODES.has(mode):
		params["mode"] = mode
	if SORTS.has(sort) and sort != DEFAULT_SORT:
		params["sort"] = sort
	if page > 1:
		params["page"] = page
	return params


## 전체 쪽 수. 결과가 없어도 1 이다
static func page_count(results: Dictionary) -> int:
	var size := maxi(Protocol.as_int(results.get("page_size"), 20), 1)
	return maxi(ceili(Protocol.as_int(results.get("total")) / float(size)), 1)


## 2단계 인증 상태: 켜지 않음, 잠김(이 접속에서 코드 전), 풀림
static func mfa_mode(state: Dictionary) -> String:
	var mfa := Protocol.as_dict(state.get("mfa"))
	if not Protocol.as_bool(mfa.get("enrolled")):
		return MFA_UNENROLLED
	return MFA_UNLOCKED if Protocol.as_bool(mfa.get("unlocked")) else MFA_LOCKED


## 쓰기 자격을 막는 이유(`progress`, `account_age`, `negative_balance`, `sanctioned`, `mfa_hold`). 통과면 빈 문자열
static func eligible_block(state: Dictionary) -> String:
	return Protocol.as_string(state.get("eligible"))


## 즉시 구매가 등록의 수입 추정. 수수료는 판매가에서 `sale_bp`(1/10000)만큼이고 최소 `sale_min` 이다.
## 서버가 올림·내림을 어떻게 하는지 계약에 없으므로 내림으로 어림한다. 화면은 "예상" 으로 쓴다
static func sale_estimate(price: int, config: Dictionary) -> Dictionary:
	var fees := Protocol.as_dict(config.get("fees"))
	var listing := maxi(Protocol.as_int(fees.get("listing")), 0)
	var fee := maxi(floori(price * Protocol.as_int(fees.get("sale_bp")) / 10000.0),
		Protocol.as_int(fees.get("sale_min")))
	return {"listing_fee": listing, "sale_fee": fee, "net": maxi(price - fee, 0)}


## 쓰기 입력 검사. 문제가 있으면 문구 키를, 없으면 빈 문자열을 돌려준다. 서버가 다시 검사한다
static func post_problem(mode: String, price: int, duration_h: int, config: Dictionary) -> String:
	if price < maxi(Protocol.as_int(config.get("min_price")), 1):
		return "ui.market.sell.err_price"
	if mode == MODE_AUCTION and not Protocol.as_array(config.get("durations_h")).has(duration_h):
		return "ui.market.sell.err_duration"
	return ""


## 서버 시각(UTC, `2026-12-28T09:00:00Z`)의 유닉스 초. 읽지 못하면 -1
static func parse_time(text: String) -> float:
	if text.length() < 19:
		return -1.0
	return float(Time.get_unix_time_from_datetime_string(text.left(19)))


## 남은 시간 문구 `{key, params}`. 지났으면 끝남, 1분 미만, 분, 시간(96시간 미만), 일 순이다
static func remaining(ends_at: String, now: float) -> Dictionary:
	var end := parse_time(ends_at)
	if end < 0.0:
		return {"key": "ui.market.time.none", "params": {}}
	var left := end - now
	if left <= 0.0:
		return {"key": "ui.market.time.ended", "params": {}}
	if left < MINUTE:
		return {"key": "ui.market.time.soon", "params": {}}
	if left < HOUR:
		return {"key": "ui.market.time.minutes", "params": {"n": ceili(left / MINUTE)}}
	if left < 96.0 * HOUR:
		return {"key": "ui.market.time.hours", "params": {"n": ceili(left / HOUR)}}
	return {"key": "ui.market.time.days", "params": {"n": ceili(left / (24.0 * HOUR))}}


## 목록 줄의 지금 가격. 즉시 구매가는 `price`, 입찰은 입찰이 있으면 현재가 없으면 시작가다
static func shown_price(listing: Dictionary) -> int:
	if Protocol.as_string(listing.get("mode")) == MODE_AUCTION:
		var current: Variant = listing.get("current_bid")
		if current != null:
			return Protocol.as_int(current)
		return Protocol.as_int(listing.get("start_price"))
	return Protocol.as_int(listing.get("price"))


static func has_bids(listing: Dictionary) -> bool:
	return Protocol.as_int(listing.get("bid_count")) > 0


## 소지품에 올릴 수 있는가. `sellable` 항목의 `reject` 가 없으면 된다
static func sellable_entry(mine: Dictionary, object_id: String) -> Dictionary:
	for raw: Variant in Protocol.as_array(mine.get("sellable")):
		var entry := Protocol.as_dict(raw)
		if Protocol.as_string(entry.get("object_id")) == object_id:
			return entry
	return {}


## 올릴 수 없는 이유 문구 키. `EQUIPPED`, `BOUND`, `NOT_TRADABLE`. 올릴 수 있으면 빈 문자열이다.
## 서버가 아직 모르는 항목(`sellable` 에 없음)은 올릴 수 있다고 보지 않는다
static func sell_reject_key(mine: Dictionary, object_id: String) -> String:
	var entry := sellable_entry(mine, object_id)
	if entry.is_empty():
		return "ui.market.sell.reject.unknown"
	var code := Protocol.as_string(entry.get("reject"))
	return "" if code.is_empty() else "ui.market.sell.reject." + code.to_lower()


## 거절 안내 `{key, params}`. 서버 문구 키가 번역에 있으면 그것을, 없으면 코드별 문구를 쓴다.
## 잠금 시간(`retry_after` 초)은 분으로도 풀어 `minutes` 에 싣는다
static func reject_message(payload: Dictionary, translator: TranslatorService) -> Dictionary:
	var code := Protocol.as_string(payload.get("reason_code"))
	var message := Protocol.as_dict(payload.get("message"))
	var params := Protocol.as_dict(message.get("params")).duplicate()
	if params.has("retry_after"):
		params["minutes"] = maxi(ceili(Protocol.as_float(params.get("retry_after")) / MINUTE), 1)
	var key := Protocol.as_string(message.get("key"))
	if code == Protocol.NOT_ELIGIBLE and not Protocol.as_string(params.get("reason")).is_empty():
		return {"key": "ui.market.eligible." + Protocol.as_string(params.get("reason")), "params": params}
	if not key.is_empty() and translator != null and translator.has_key(key):
		return {"key": key, "params": params}
	if Protocol.MARKET_REJECTION_CODES.has(code):
		return {"key": "market.reject." + code.to_lower(), "params": params}
	var fallback := RejectionPolicy.notice_message(payload)
	return {"key": Protocol.as_string(fallback.get("key")), "params": params}
