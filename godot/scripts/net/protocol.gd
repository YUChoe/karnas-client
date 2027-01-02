class_name Protocol
extends RefCounted

## 프로토콜 계약 상수.
##
## 서버 저장소 `docs/protocol/` 이 유일한 기준이다. 계약이 바뀌면 이 파일을
## 먼저 고친다. 계약에 없는 `type` 은 무시하고 경고를 남긴다는 규칙이 하위
## 호환을 보장하므로, 목록에 없다는 이유로 연결을 끊지 않는다.

## 지원하는 `welcome.protocol_version` 목록
const SUPPORTED_VERSIONS: Array[int] = [1]

const CHANNEL_GAME := "game"

## WebSocket 업그레이드 경로
const PATH_GAME := "/ws"

# 클라이언트 → 서버
const REGISTER := "register"
const LOGIN := "login"
const LOGOUT := "logout"
const ACTION := "action"
const CHAT := "chat"
const PING := "ping"
const CLIENT_INFO := "client_info"
## 콘텐츠 묶음 요청. 인증 전후 모두 보낼 수 있다
const CONTENT_FETCH := "content_fetch"

## 선택 기능 이름. `welcome.features` 로 받고 쓰려는 것을 `login.features` 로 보낸다
const FEATURE_ROOM_CELLS := "room_cells"
## 기록(저널, journal spec R3.3). 서버가 알리기만 한다. `login.features` 로 보내지 않는다
const FEATURE_JOURNAL := "journal"
## 기록 화면의 대화 기록 탭(`request_dialogue_log`). 알리기만 한다
const FEATURE_DIALOGUE_LOG := "dialogue_log"
## 게임 안 경매장. 서버가 알리고 클라이언트가 `login.features` 로 선언해야 경매인 NPC 에 `auction_house` 가 온다
const FEATURE_MARKET := "market"
## 대화에 끼어드는 능력치·스킬의 목소리 줄(`dialogue.lines[].voice`). 선언한 세션에만 그 줄이 온다
const FEATURE_DIALOGUE_VOICE := "dialogue_voice"
## 물러선 몬스터 알림(`monster.holds_back`, `monster.holds_back.pack`). 선언한 세션에만 알림이 온다
const FEATURE_MONSTER_HOLDS_BACK := "monster_holds_back"
## 따라가던 플레이어를 놓쳤다는 알림(`follow.lost`). 선언한 세션에만 알림이 온다
const FEATURE_FOLLOW_LOST := "follow_lost"
## 밤과 지하의 어둠, 들고 다니는 광원(`room.light`, 엔티티 `light`). 서버가 알릴 때만 어둡게 그린다
const FEATURE_LIGHT := "light"
## 상인과의 거래 창. 선언해야 상인 NPC 에 `merchant` 가 오고, 상인의 대화에서 사기·팔기 선택지가 빠진다
const FEATURE_TRADE := "trade"
## 웹 계정 화면에서 탈퇴할 수 있다. 설정 화면의 설명만 바뀌어 `login.features` 에는 싣지 않는다
const FEATURE_ACCOUNT_LEAVE := "account_leave"
## 이 클라이언트가 쓸 줄 아는 선택 기능
const CLIENT_FEATURES: Array[String] = [
	FEATURE_ROOM_CELLS, FEATURE_MARKET, FEATURE_DIALOGUE_VOICE, FEATURE_MONSTER_HOLDS_BACK,
	FEATURE_FOLLOW_LOST, FEATURE_LIGHT, FEATURE_TRADE,
]

const CLIENT_TYPES: Array[String] = [
	REGISTER, LOGIN, LOGOUT, ACTION, CHAT, PING, CLIENT_INFO, CONTENT_FETCH,
]

# 서버 → 클라이언트
const WELCOME := "welcome"
const REGISTER_RESULT := "register_result"
const LOGIN_RESULT := "login_result"
const LOGOUT_RESULT := "logout_result"
const PONG := "pong"
const ROOM_INFO := "room_info"
const ENTITY_ENTER := "entity_enter"
const ENTITY_LEAVE := "entity_leave"
const ENTITY_UPDATE := "entity_update"
## 아이소 2단계. 서버 이동 틱마다 방당 한 건의 걸음 묶음
const ENTITY_MOVE := "entity_move"
const PLAYER_STATE := "player_state"
const INVENTORY := "inventory"
const CONTAINER_CONTENTS := "container_contents"
const READABLE_CONTENT := "readable_content"
const COMBAT_STATE := "combat_state"
const DIALOGUE := "dialogue"
const WHO_RESULT := "who_result"
const EVENT := "event"
const ACTION_REJECTED := "action_rejected"
const ERROR := "error"
## 콘텐츠 매니페스트와 묶음 조각. 인증 전에도 온다
const CONTENT_MANIFEST := "content_manifest"
const CONTENT_CHUNK := "content_chunk"
## 치장 지갑(서버 wallet spec). 본인 잔액, 스킨 권한·장착, 상점 카탈로그
const WALLET_STATE := "wallet_state"
const SKIN_STATE := "skin_state"
const STORE_CATALOG := "store_catalog"
## 기록(journal spec 5.1). `request_quests` verb 의 응답
const QUEST_LOG := "quest_log"
## `request_dialogue_log` verb 의 응답. 대화 묶음·화자·처음 들은 외침
const DIALOGUE_LOG := "dialogue_log"
## 게임 안 경매장 메시지(client-to-server.md "경매장", server-to-client.md "경매장 메시지")
const MARKET_STATE := "market_state"
const MARKET_RESULTS := "market_results"
const MARKET_LISTING := "market_listing"
const MARKET_MINE := "market_mine"
const MARKET_RESULT := "market_result"
## 2차 기능(`capabilities` 에 `price`). 템플릿별 최근 거래 시세
const MARKET_PRICE := "market_price"
const MARKET_CLOSED := "market_closed"
## 거래 창 메시지(server-to-client.md "거래 창")
const TRADE_STATE := "trade_state"
const TRADE_RESULT := "trade_result"
const TRADE_CLOSED := "trade_closed"
## 방 안 거리 규칙(칸 반경을 켠 서버). 곁에 없는 대상의 동작을 서버가 걸어가서 한다. 시작과 끝을 알린다
const APPROACH := "approach"

const SERVER_TYPES: Array[String] = [
	WELCOME, REGISTER_RESULT, LOGIN_RESULT, LOGOUT_RESULT, PONG,
	ROOM_INFO, ENTITY_ENTER, ENTITY_LEAVE, ENTITY_UPDATE, ENTITY_MOVE,
	PLAYER_STATE, INVENTORY, CONTAINER_CONTENTS, READABLE_CONTENT,
	COMBAT_STATE,
	DIALOGUE, WHO_RESULT, CHAT, EVENT,
	ACTION_REJECTED, ERROR,
	CONTENT_MANIFEST, CONTENT_CHUNK,
	WALLET_STATE, SKIN_STATE, STORE_CATALOG,
	QUEST_LOG, DIALOGUE_LOG,
	MARKET_STATE, MARKET_RESULTS, MARKET_LISTING, MARKET_MINE, MARKET_RESULT, MARKET_PRICE,
	MARKET_CLOSED, TRADE_STATE, TRADE_RESULT, TRADE_CLOSED, APPROACH,
]

## 게이트웨이가 자체 생성하는 프레임.
##
## MUD 서버가 아니라 게이트웨이가 만든다. `docs/protocol/` 에 정의돼 있지 않아
## 계약의 빈 자리다. 다만 `gateway_error` 는 풀 용량 초과와 프레임 규약 위반을
## 알리는 실제 신호이므로 무시하면 사용자가 원인을 알 수 없다.
const GATEWAY_CONNECTED := "gateway_connected"
const GATEWAY_ERROR := "gateway_error"

const GATEWAY_TYPES: Array[String] = [GATEWAY_CONNECTED, GATEWAY_ERROR]

## `action_rejected` 의 사유 코드. entities.md 의 표와 같은 순서다.
const NOT_AUTHENTICATED := "NOT_AUTHENTICATED"
const NOT_FOUND := "NOT_FOUND"
const NOT_APPLICABLE := "NOT_APPLICABLE"
const PERMISSION_DENIED := "PERMISSION_DENIED"
const WRONG_STATE := "WRONG_STATE"
const NOT_YOUR_TURN := "NOT_YOUR_TURN"
const OUT_OF_RANGE := "OUT_OF_RANGE"
const INSUFFICIENT_FUNDS := "INSUFFICIENT_FUNDS"
const INSUFFICIENT_QUANTITY := "INSUFFICIENT_QUANTITY"
const INVENTORY_FULL := "INVENTORY_FULL"
const SLOT_OCCUPIED := "SLOT_OCCUPIED"
## 장비의 STR 요구를 기본 STR 이 채우지 못한다(`obj.equip.str_required`)
const STR_REQUIRED := "STR_REQUIRED"
const COOLDOWN := "COOLDOWN"
const TARGET_REQUIRED := "TARGET_REQUIRED"
const INVALID_PARAMS := "INVALID_PARAMS"
const INTERNAL_ERROR := "INTERNAL_ERROR"
## 치장 지갑 거절(서버 wallet spec). 서버가 `message`(wallet.reject.*)를 싣는다
const UNKNOWN_SKIN := "UNKNOWN_SKIN"
const NOT_ON_SALE := "NOT_ON_SALE"
const ALREADY_OWNED := "ALREADY_OWNED"
const INVALID_SKIN := "INVALID_SKIN"
const NOT_OWNED := "NOT_OWNED"
const LISTED := "LISTED"
const COST_CHANGED := "COST_CHANGED"
const NEGATIVE_BALANCE := "NEGATIVE_BALANCE"
const RATE_LIMITED := "RATE_LIMITED"
## 읽은 물건이 쓰기 전에 바뀌었다(웹 경매장 등록 등). 서버가 소지품을 다시 보낸다(`obj.item_moved`)
const ITEM_MOVED := "ITEM_MOVED"
## 다른 프로세스의 DB 쓰기가 오래 걸려 처리하지 못했다(`server.busy`)
const BUSY := "BUSY"
## 외형 값이 카탈로그 밖이다(`look_set`, spec.server.char-appearance)
const INVALID_LOOK := "INVALID_LOOK"
## 경매장 거절(entities.md "거절 이유 코드", "경매장 거절 코드"). 서버 문구 키는 `market.reject.<코드 소문자>`
const MFA_REQUIRED := "MFA_REQUIRED"
const MFA_INVALID := "MFA_INVALID"
const MFA_NOT_ENROLLED := "MFA_NOT_ENROLLED"
const LOCKED := "LOCKED"
const NOT_ELIGIBLE := "NOT_ELIGIBLE"
const SERVICE_UNAVAILABLE := "SERVICE_UNAVAILABLE"
const EQUIPPED := "EQUIPPED"
const BOUND := "BOUND"
const NOT_TRADABLE := "NOT_TRADABLE"
const PRICE_TOO_LOW := "PRICE_TOO_LOW"
const BAD_DURATION := "BAD_DURATION"
const LISTING_LIMIT := "LISTING_LIMIT"
const NOT_OPEN := "NOT_OPEN"
const ENDED := "ENDED"
const OWN_LISTING := "OWN_LISTING"
const WRONG_MODE := "WRONG_MODE"
const PRICE_CHANGED := "PRICE_CHANGED"
const BID_TOO_LOW := "BID_TOO_LOW"
const BID_LIMIT := "BID_LIMIT"
const HAS_BIDS := "HAS_BIDS"
const WEEKLY_BUY_LIMIT := "WEEKLY_BUY_LIMIT"
const SELLER_WEEKLY_CAP := "SELLER_WEEKLY_CAP"
const OVERWEIGHT := "OVERWEIGHT"
## 2차 기능(개당 가격). 이번 판은 쓰지 않지만 오면 안내한다
const INSUFFICIENT_SUPPLY := "INSUFFICIENT_SUPPLY"
## 즐겨찾기 템플릿 수 상한(2차 `market_favorite`)
const FAVORITE_LIMIT := "FAVORITE_LIMIT"

## 거래 창. 목록이 바뀐 뒤의 요청, 상인의 은화 모자람
const TRADE_STALE := "TRADE_STALE"
const NPC_INSUFFICIENT_FUNDS := "NPC_INSUFFICIENT_FUNDS"

## 경매장 거절 코드 전부. 코드마다 `market.reject.<소문자>` 문구가 있어야 한다
const MARKET_REJECTION_CODES: Array[String] = [
	MFA_REQUIRED, MFA_INVALID, MFA_NOT_ENROLLED, LOCKED, NOT_ELIGIBLE, SERVICE_UNAVAILABLE,
	EQUIPPED, BOUND, NOT_TRADABLE, PRICE_TOO_LOW, BAD_DURATION, LISTING_LIMIT, NOT_OPEN, ENDED,
	OWN_LISTING, WRONG_MODE, PRICE_CHANGED, BID_TOO_LOW, BID_LIMIT, HAS_BIDS, WEEKLY_BUY_LIMIT,
	SELLER_WEEKLY_CAP, OVERWEIGHT, INSUFFICIENT_SUPPLY, FAVORITE_LIMIT, INSUFFICIENT_QUANTITY,
]

const REJECTION_CODES: Array[String] = [
	NOT_AUTHENTICATED, NOT_FOUND, NOT_APPLICABLE, PERMISSION_DENIED,
	WRONG_STATE, NOT_YOUR_TURN, OUT_OF_RANGE, INSUFFICIENT_FUNDS,
	INSUFFICIENT_QUANTITY, INVENTORY_FULL, SLOT_OCCUPIED, STR_REQUIRED,
	COOLDOWN, TARGET_REQUIRED, INVALID_PARAMS, INTERNAL_ERROR,
	UNKNOWN_SKIN, NOT_ON_SALE, ALREADY_OWNED, INVALID_SKIN, NOT_OWNED, LISTED,
	COST_CHANGED, NEGATIVE_BALANCE, RATE_LIMITED, ITEM_MOVED, BUSY, INVALID_LOOK,
	MFA_REQUIRED, MFA_INVALID, MFA_NOT_ENROLLED, LOCKED, NOT_ELIGIBLE, SERVICE_UNAVAILABLE,
	EQUIPPED, BOUND, NOT_TRADABLE, PRICE_TOO_LOW, BAD_DURATION, LISTING_LIMIT, NOT_OPEN, ENDED,
	OWN_LISTING, WRONG_MODE, PRICE_CHANGED, BID_TOO_LOW, BID_LIMIT, HAS_BIDS, WEEKLY_BUY_LIMIT,
	SELLER_WEEKLY_CAP, OVERWEIGHT, INSUFFICIENT_SUPPLY, FAVORITE_LIMIT, TRADE_STALE, NPC_INSUFFICIENT_FUNDS,
]

## `error` 전용 코드. 계약 위반에만 쓰이며 게임 로직 거절과 구분된다.
const MALFORMED_MESSAGE := "MALFORMED_MESSAGE"

## `event.category` 값. 로그 채널 분류에 쓴다.
const EVENT_CATEGORIES: Array[String] = [
	"combat", "movement", "item", "social", "system", "dialogue",
]

## 채팅 채널
const CHAT_ROOM := "room"
const CHAT_WHISPER := "whisper"


## 값이 Dictionary 면 그대로, 아니면 빈 Dictionary 를 돌려준다.
##
## `JSON.parse_string` 결과가 Variant 이므로 상태 저장소로 넘기기 전에 이곳에서
## 형을 확정한다. 서버가 계약을 어겨도 클라이언트가 죽지 않게 한다.
static func as_dict(value: Variant) -> Dictionary:
	if value is Dictionary:
		return value
	return {}


## 값이 Array 면 그대로, 아니면 빈 Array 를 돌려준다.
static func as_array(value: Variant) -> Array:
	if value is Array:
		return value
	return []


## 값이 String 이면 그대로, 아니면 기본값을 돌려준다.
static func as_string(value: Variant, fallback: String = "") -> String:
	if value is String:
		return value
	return fallback


## 값이 정수로 해석되면 그 값을, 아니면 기본값을 돌려준다.
##
## JSON 숫자는 소수점이 없어도 float 으로 파싱되는 경우가 있어 둘 다 받는다.
static func as_int(value: Variant, fallback: int = 0) -> int:
	if value is int:
		return value
	if value is float:
		return int(value)
	return fallback


## 값이 숫자면 float 으로, 아니면 기본값을 돌려준다.
static func as_float(value: Variant, fallback: float = 0.0) -> float:
	if value is int or value is float:
		return float(value)
	return fallback


## 값이 bool 이면 그대로, 아니면 기본값을 돌려준다.
static func as_bool(value: Variant, fallback: bool = false) -> bool:
	if value is bool:
		return value
	return fallback
