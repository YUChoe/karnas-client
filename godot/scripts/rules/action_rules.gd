class_name ActionRules
extends RefCounted

## 엔티티 속성 → 표시할 동사 목록.
##
## 서버는 가용 동사 목록을 보내지 않는다. 대상의 성질(`is_container`,
## `disposition` 등)만 알려주고 그 성질로 어떤 버튼을 만들지는 클라이언트가
## 정한다.
##
## 이것은 규칙 판정이 아니라 표시 규칙이다. 실제 적용 가능성은 서버가 판정하며
## 어긋나면 `NOT_APPLICABLE` 로 거절한다. 그 거절은 정상 동작 범위다.
##
## 서버가 보낸 속성만 판단 근거로 쓴다. 파생 계산을 하지 않는다.
##
## 방 대상에는 `examine`(살펴보기)을 둔다(owner item 128). 고르면 팝오버는 이름과
## 동사만 보이고, 살펴보기를 누르면 서버에 `examine` 을 보내 `entity_update` 로 사본을
## 갱신하며 세력·평판·설명·다친 정도·사물 성질을 팝오버 안에 펼친다.
##
## 더블클릭(`default_verb`)은 종류별 첫 동작이다. 팝오버의 버튼과 같은 길로 보내므로
## 우호·세력 NPC 공격 확인 창(`needs_confirm`)을 건너뛰지 않는다.

const ATTACK := "attack"
const EXAMINE := "examine"
const TALK := "talk"
const GET := "get"
const OPEN := "open"
const READ := "read"
const DROP := "drop"
const USE := "use"
const EQUIP := "equip"
const UNEQUIP := "unequip"
const GIVE := "give"
const FOLLOW := "follow"
const FLEE := "flee"
const USE_ITEM := "use_item"
const END_TURN := "end_turn"
## 제단에 재물 바치기. 바치기 화면을 연다(`OfferRules`)
const OFFER := OfferRules.VERB
## 던전 인스턴스에서 나가기. 대상 없이 보내고 확인은 던전 표시줄이 묻는다(`DungeonBar`)
const DUNGEON_LEAVE := DungeonView.LEAVE_VERB
## 경매인의 경매장 열기. 경매장 창을 연다(`MarketEntry`)
const MARKET_OPEN := MarketRules.VERB_OPEN
## 상인과의 거래. 거래 창을 연다(`TradeEntry`)
const TRADE_OPEN := TradeRules.VERB_OPEN

## 시체의 그림 열쇠(서버 `CORPSE_SPRITE`)
const CORPSE_SPRITE := "object/corpse"

const KIND_MONSTER := "monster"
const KIND_OBJECT := "object"
const KIND_PLAYER := "player"

const DISPOSITION_HOSTILE := "hostile"
const DISPOSITION_FRIENDLY := "friendly"
const DISPOSITION_NEUTRAL := "neutral"
## 사냥감 세력. 보는 사람 기준 `neutral` 이어도 공격 전에 묻지 않는다
const WILDLIFE_FACTIONS: Array[String] = ["animals"]


## 방 안의 엔티티에 적용할 동사.
##
## `context` 는 엔티티 밖의 조건을 담는다.
##   `has_inventory_items` — 내 인벤토리에 아이템이 있는가(플레이어 대상 `give`)
##   `self_id` — 내 플레이어 id(본인 전용 시체 `open`)
##   `market_enabled` — 서버가 `market` 기능을 알렸는가(경매인의 `market_open`)
##   `trade_enabled` — 서버가 `trade` 기능을 알렸는가(상인의 `trade_open`)
static func for_room_entity(entity: Dictionary, context: Dictionary = {}) -> Array[String]:
	match Protocol.as_string(entity.get("kind")):
		KIND_MONSTER:
			return for_monster(entity, context)
		KIND_OBJECT:
			return for_room_object(entity, context)
		KIND_PLAYER:
			return for_room_player(entity, context)
	push_warning("알 수 없는 kind: %s" % Protocol.as_string(entity.get("kind")))
	return []


## 몬스터. NPC 와 몬스터는 같은 테이블이며 `disposition` 으로 갈린다.
##
## `talk` 은 항상 표시한다. 서버가 대화 스크립트 없는 대상에게도 침묵 응답을
## 주고, 평판이 모자라면 거절 문구(`interaction.talk.standing`)로 이유를 알려 주기
## 때문이다. `can_talk` 은 버튼 표시 조건이 아니라 우선순위 판단용이다. 보는
## 플레이어의 평판 단계로 바뀌며 `entity_update` 로 다시 온다.
##
## 상인(`merchant`)은 서버가 `trade` 기능을 알렸을 때만 [거래] 가 맨 앞이고 대화가 그다음이다(owner 2027-01-02).
## 옛 서버의 상인은 일반 NPC 와 같고 거래는 대화 안에서 한다.
##
## 우호(`friendly`) 대상, 지금 대화할 수 있는(`can_talk`) 대상, 공격 전에 묻는 세력
## NPC(`needs_confirm`)는 대화를 앞에 둔다. 그 공격은 남기되 확인 창을 거쳐 보낸다.
## 서버가 우호 대상 공격을 막지 않으므로 잘못 누르면 전투가 열린다. 그 밖의
## 동물(`neutral`)과 적(`hostile`)은 사냥이 주 동작이라 공격이 앞이다. 살펴보기는
## 늘 둘째다.
##
## 경매인(`auction_house`)은 서버가 `market` 기능을 알렸을 때만 대화 자리에 [경매장 열기] 가 온다. 말을 거는
## 길도 경매장으로 이어진다. 왼쪽 누르기는 이 목록을 띄우지 않고 바로 연다(`MarketRules.offers_market`).
## 기능이 없으면 일반 NPC 와 같다(서버가 필드도 보내지 않는다).
static func for_monster(entity: Dictionary, context: Dictionary = {}) -> Array[String]:
	if not Protocol.as_bool(entity.get("is_alive"), true):
		return []

	if MarketRules.offers_market(entity, Protocol.as_bool(context.get("market_enabled"))):
		return [MARKET_OPEN, EXAMINE, ATTACK]
	if TradeRules.offers_trade(entity, Protocol.as_bool(context.get("trade_enabled"))):
		return [TRADE_OPEN, TALK, EXAMINE, ATTACK]
	var verbs: Array[String] = []
	if (is_friendly(entity) or Protocol.as_bool(entity.get("can_talk"))
			or needs_confirm(entity, ATTACK)):
		verbs = [TALK, EXAMINE, ATTACK]
	else:
		verbs = [ATTACK, EXAMINE, TALK]
	return verbs


## 더블클릭에 보낼 동사. 그 대상의 동사 목록 첫째다(목록이 비면 빈 문자열).
##
## 우호·세력 NPC 는 말 걸기, 적과 동물은 공격, 읽을거리는 읽기, 상자·시체는 열기,
## 바닥 아이템은 줍기, 고정 사물과 다른 플레이어는 살펴보기가 된다. 서버가 적용
## 불가라고 답해 지운 동사는 목록에 없으므로 다음 동사가 된다.
static func default_verb(verbs: Array[String]) -> String:
	return "" if verbs.is_empty() else verbs[0]


static func is_friendly(entity: Dictionary) -> bool:
	return Protocol.as_string(entity.get("disposition")) == DISPOSITION_FRIENDLY


## 확인 창을 거쳐야 보내는 동사인가(owner item 74). 적대가 아닌 NPC 공격이 그렇다.
##
## `disposition` 은 보는 플레이어의 평판 단계로 정해진다(서버 `disposition_of`). 우호면
## 묻는다. 중립은 세력이 있는 NPC 만 묻는다. 평판이 비우호로 떨어진 기사단원이 여기
## 든다. 동물(`WILDLIFE_FACTIONS`)과 세력 없는 몬스터, 적대는 바로 공격한다.
static func needs_confirm(entity: Dictionary, verb: String) -> bool:
	if verb != ATTACK or Protocol.as_string(entity.get("kind")) != KIND_MONSTER:
		return false
	match Protocol.as_string(entity.get("disposition")):
		DISPOSITION_FRIENDLY:
			return true
		DISPOSITION_NEUTRAL:
			var faction := Protocol.as_string(entity.get("faction_id"))
			return not faction.is_empty() and not WILDLIFE_FACTIONS.has(faction)
	return false


## 방에 놓인 오브젝트.
##
## 고정 사물(`is_fixed`, 게시판·우물 등)은 서버가 `get` 을 거절하므로 줍기를 넣지
## 않는다. 그 필드가 없는 옛 서버에서는 버튼이 보이고, 누르면 서버가 실은 거절
## 문구(`obj.get.fixed`)가 알림 줄에 뜬다. 시체(`is_corpse`)도 서버가 늘 거절하므로
## 줍기를 넣지 않는다.
##
## 순서는 읽기·열기·줍기 가운데 첫째, 살펴보기, 나머지다. 첫째가 더블클릭 동작이다.
## 제단(`altar`)은 재물 바치기, 나가는 빛(`dungeon_leave`)은 나가기가 맨 앞이다(instance-dungeon
## R9.2, design 6.1). 남의 본인 전용 시체(`corpse_owner_id`)는 열기를 넣지 않는다(`context.self_id`).
static func for_room_object(entity: Dictionary, context: Dictionary = {}) -> Array[String]:
	var verbs: Array[String] = []
	if OfferRules.is_altar(entity):
		verbs.append(OFFER)
	if DungeonView.is_leave_point(entity):
		verbs.append(DUNGEON_LEAVE)
	if Protocol.as_bool(entity.get("is_readable")):
		verbs.append(READ)
	if (Protocol.as_bool(entity.get("is_container"))
			and not DungeonView.is_others_corpse(entity, Protocol.as_string(context.get("self_id")))):
		verbs.append(OPEN)
	if not Protocol.as_bool(entity.get("is_fixed")) and not is_corpse(entity):
		verbs.append(GET)
	verbs.insert(mini(1, verbs.size()), EXAMINE)
	return verbs


## 시체인가. 서버는 시체에 템플릿 대신 고정 그림 열쇠를 싣는다(entities.md `sprite`).
static func is_corpse(entity: Dictionary) -> bool:
	return Protocol.as_string(entity.get("sprite")) == CORPSE_SPRITE


## 같은 방의 다른 플레이어.
##
## 귓속말은 동사가 아니라 채팅 채널이므로 이 목록에 넣지 않는다. 대상 선택은
## 채팅 UI 가 담당한다(Task 5.7).
static func for_room_player(_entity: Dictionary, context: Dictionary = {}) -> Array[String]:
	var verbs: Array[String] = [EXAMINE, FOLLOW]
	if Protocol.as_bool(context.get("has_inventory_items")):
		verbs.append(GIVE)
	return verbs


## 인벤토리 아이템.
##
## `context` 키:
##   `has_other_players` — 같은 방에 다른 플레이어가 있는가(`give`)
##
## 귀속 아이템(`is_bound`, 생명의 정수)은 서버가 `drop`·`give`·`put` 을 거절하므로
## 그 버튼을 넣지 않는다. `put` 은 인벤토리 화면이 `can_part_with` 로 거른다.
static func for_inventory_item(item: Dictionary, context: Dictionary = {}) -> Array[String]:
	var parting := can_part_with(item)
	var verbs: Array[String] = []
	if parting:
		verbs.append(DROP)

	if Protocol.as_bool(item.get("is_usable")):
		verbs.append(USE)

	var equipped := Protocol.as_bool(item.get("is_equipped"))
	var slot := Protocol.as_string(item.get("equipment_slot"))
	if not slot.is_empty() and not equipped:
		verbs.append(EQUIP)
	if equipped:
		verbs.append(UNEQUIP)

	if Protocol.as_bool(item.get("is_readable")):
		verbs.append(READ)
	if parting and Protocol.as_bool(context.get("has_other_players")):
		verbs.append(GIVE)
	if Protocol.as_bool(item.get("is_container")):
		verbs.append(OPEN)

	return verbs


## 손에서 놓을 수 있는가(`drop`, `give`, `put`). 귀속이면 거짓이다.
static func can_part_with(item: Dictionary) -> bool:
	return not Protocol.as_bool(item.get("is_bound"))


## 전투 참가자에게 적용할 동사.
##
## 내 턴이 아니면 아무 버튼도 활성화하지 않는다.
static func for_combatant(
	combatant: Dictionary, is_enemy: bool, is_my_turn: bool
) -> Array[String]:
	if not is_my_turn or not is_enemy:
		return []
	if not Protocol.as_bool(combatant.get("is_alive"), true):
		return []
	return [ATTACK]


## 전투 액션 바. 대상이 없는 전투 동사다.
static func combat_bar(is_my_turn: bool) -> Array[String]:
	if not is_my_turn:
		return []
	return [FLEE, USE_ITEM, END_TURN]

