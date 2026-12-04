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
## `examine` 은 목록에 없다. 그 verb 는 대상 엔티티를 `entity_update` 로 다시
## 보내 사본을 갱신하는 경로이고, 값이 같으면 화면에 아무 변화가 없다. 눌러도
## 반응이 없는 버튼이었다. 이름과 설명, HP 는 대상을 고르면 팝오버가 이미
## 보여준다. 계약에는 남아 있으므로 사본이 오래되는 문제가 실제로 드러나면 그때
## 다시 쓴다.

const ATTACK := "attack"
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
static func for_room_entity(entity: Dictionary, context: Dictionary = {}) -> Array[String]:
	match Protocol.as_string(entity.get("kind")):
		KIND_MONSTER:
			return for_monster(entity)
		KIND_OBJECT:
			return for_room_object(entity)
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
## 상인 구분이 없다. 거래는 대화 안에서 이루어지므로 `talk` 하나로 닿는다.
##
## 우호(`friendly`) 대상과 지금 대화할 수 있는(`can_talk`) 대상은 대화를 앞에 둔다.
## 우호 대상 공격은 남기되 확인 창을 거쳐 보낸다(`needs_confirm`). 서버가 우호 대상
## 공격을 막지 않으므로 잘못 누르면 전투가 열린다. 그 밖의 동물(`neutral`)과
## 적(`hostile`)은 사냥이 주 동작이라 공격이 앞이다.
static func for_monster(entity: Dictionary) -> Array[String]:
	if not Protocol.as_bool(entity.get("is_alive"), true):
		return []

	if is_friendly(entity) or Protocol.as_bool(entity.get("can_talk")):
		return [TALK, ATTACK]
	return [ATTACK, TALK]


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
## 문구(`obj.get.fixed`)가 알림 줄에 뜬다.
static func for_room_object(entity: Dictionary) -> Array[String]:
	var verbs: Array[String] = []
	if not Protocol.as_bool(entity.get("is_fixed")):
		verbs.append(GET)
	if Protocol.as_bool(entity.get("is_container")):
		verbs.append(OPEN)
	if Protocol.as_bool(entity.get("is_readable")):
		verbs.append(READ)
	return verbs


## 같은 방의 다른 플레이어.
##
## 귓속말은 동사가 아니라 채팅 채널이므로 이 목록에 넣지 않는다. 대상 선택은
## 채팅 UI 가 담당한다(Task 5.7).
static func for_room_player(_entity: Dictionary, context: Dictionary = {}) -> Array[String]:
	var verbs: Array[String] = [FOLLOW]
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

