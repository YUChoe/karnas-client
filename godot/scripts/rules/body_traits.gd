class_name BodyTraits
extends RefCounted

## 기준 체형 표시 규칙(item 178·179, 서버 PR #158 `player_state.player`).
##
## - `trait_body`: 확정된 기준 체형 id(`body_1` 성벽, `body_2` 등불). 잠정이면 null
## - `trait_pending`: 참이면 잠정(튜토리얼 완료 전). 보정·스킬은 지금 저장 체형(`look.body`)을 따른다
## - `trait_bonuses`: 효과 스탯에 더한 체형 보정(`{"strength": 1}`). `stats` 에 이미 들어 있고
##   `equipment_bonuses` 와 다른 칸이다
##
## 옛 서버는 세 필드를 보내지 않는다. 그때는 안내 문구를 두지 않고 보정을 0 으로 본다.
## 화면 문구는 번역 메시지(`{"key", "params"}`)로 돌려주고 번역기의 `render` 가 문장으로 바꾼다.

const NAME_KEY := "look.value.%s"
const GIFT_KEY := "ui.look.trait.gift.%s"
const TIP_KEY := "ui.look.trait.tip.%s"
const CAPTION_KEY := "ui.look.trait.caption"
const PENDING_KEY := "ui.look.trait.pending"
const FIXED_KEY := "ui.look.trait.fixed"
const BONUS_KEY := "ui.status.trait_bonus"


## 서버가 기준 체형을 보냈는가.
static func has_traits(player: Dictionary) -> bool:
	return player.has("trait_pending")


## 잠정인가. 필드가 없으면 잠정으로 본다.
static func is_pending(player: Dictionary) -> bool:
	return Protocol.as_bool(player.get("trait_pending"), true) or Protocol.as_string(player.get("trait_body")).is_empty()


## 보정을 정하는 체형. 확정 뒤에는 `trait_body`, 잠정 중에는 지금 저장 체형이다.
static func body_of(player: Dictionary) -> String:
	if not is_pending(player):
		return Protocol.as_string(player.get("trait_body"))
	return Protocol.as_string(Protocol.as_dict(player.get("look")).get("body"))


## 스탯 하나의 체형 보정. 없으면 0.
static func bonus(player: Dictionary, stat: String) -> int:
	return Protocol.as_int(Protocol.as_dict(player.get("trait_bonuses")).get(stat))


## 체형 단추 아래 줄("성벽 — 지구력 · 힘 +1").
static func caption(body: String) -> Dictionary:
	return {"key": CAPTION_KEY, "params": _named(body)}


## 외형 화면 아래 줄. 잠정이면 확정 전 안내, 확정 뒤에는 타고난 몸.
static func footnote(player: Dictionary) -> Dictionary:
	if is_pending(player):
		return {"key": PENDING_KEY, "params": {}}
	return {"key": FIXED_KEY, "params": _named(body_of(player))}


## 상태 화면 스탯 옆 보정("+1(성벽)"). 보정이 없으면 빈 dict.
static func bonus_message(player: Dictionary, stat: String) -> Dictionary:
	var value := bonus(player, stat)
	if value == 0:
		return {}
	return {"key": BONUS_KEY, "params": {"bonus": value, "body": {"key": NAME_KEY % body_of(player)}}}


static func _named(body: String) -> Dictionary:
	return {"name": {"key": NAME_KEY % body}, "gift": {"key": GIFT_KEY % body}}
