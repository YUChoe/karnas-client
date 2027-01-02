class_name ItemCompare
extends RefCounted

## 아이템과 지금 장착한 것의 견줌. 서버가 보낸 값만 쓴다.

const RING_SLOTS: Array[String] = ["ring", "ring2"]


## 이 아이템을 장착하면 벗게 될 것. 없으면 빈 dict 다. 반지는 서버와 같이 빈 칸부터 쓰고, 둘 다 차 있으면 첫 칸의
## 반지와 바꾼다. 이미 장착한 아이템은 견줄 것이 없다.
static func worn_against(item: Dictionary, items: Array) -> Dictionary:
	var slots := slots_of(Protocol.as_string(item.get("equipment_slot")))
	if slots.is_empty() or Protocol.as_bool(item.get("is_equipped")):
		return {}
	var worn := {}
	for value: Variant in items:
		var other := Protocol.as_dict(value)
		if Protocol.as_bool(other.get("is_equipped")):
			var slot := Protocol.as_string(other.get("equipment_slot"))
			worn[RING_SLOTS[0] if slot == "RING" else slot] = other
	for slot: String in slots:
		if not worn.has(slot):
			return {}
	return worn[slots[0]]


## 들어갈 수 있는 장착 칸. 반지만 둘이다.
static func slots_of(slot: String) -> Array[String]:
	if slot.is_empty():
		return []
	if slot == "RING" or RING_SLOTS.has(slot):
		return RING_SLOTS
	return [slot]


## 주사위(`2d6+1`)의 가장 작은 값과 큰 값. 읽을 수 없으면 둘 다 0 이다.
static func dice_range(dice: String) -> Vector2i:
	var found := RegEx.create_from_string("^(\\d+)d(\\d+)([+-]\\d+)?$").search(dice)
	if found == null:
		return Vector2i.ZERO
	var count := found.get_string(1).to_int()
	var bonus := found.get_string(3).to_int()
	return Vector2i(count + bonus, count * found.get_string(2).to_int() + bonus)


## 주사위의 평균. 강화값이 더하는 몫은 강화 줄에서 따로 견준다.
static func dice_average(dice: String) -> float:
	var span := dice_range(dice)
	return (span.x + span.y) / 2.0
