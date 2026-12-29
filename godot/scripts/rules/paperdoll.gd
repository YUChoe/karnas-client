class_name Paperdoll
extends RefCounted

## 장착 칸을 몸 모양 판에 놓는 규칙(item 114, 디아블로2 인벤토리 참조).
##
## 서버 장비 슬롯(`GameObject` 검증 목록)은 몸 부위 14종과 레거시 4종(`RING`, `weapon`,
## `armor`, `accessory`)이다. 부위 14종(`Items.SLOTS`)은 판의 고정 자리에 놓고, 그 밖의
## 슬롯에 장착된 것은 판 아래 줄(extras)에 덧붙인다. 목걸이(`neck`)는 머리 오른쪽 작은 칸,
## 반지 두 칸(`ring` 첫 칸, `ring2` 둘째 칸)은 허리띠 양옆이다. 서버가 빈 반지 칸부터 채운다.
##
## 판은 위에서 아래로 어깨·머리·목걸이 / 오른손·몸통·왼손 / 오른팔·반지·허리·반지·왼팔 /
## 등·다리·발 이다. 화면 왼쪽이 오른손이다(인물을 마주 본다).

## 판 크기
const BOARD := Vector2(336, 296)

## 슬롯 → 판 안의 칸. 무기·몸통은 크고 반지는 작다. 등(망토)은 발 맞은편.
## 폭은 빈 칸에 적는 부위 이름의 가장 긴 낱말(영어 Shoulders)이 꺾이지 않을 만큼이다
const CELLS := {
	"shoulder": Rect2(72, 12, 56, 44),
	"head": Rect2(136, 0, 64, 64),
	"neck": Rect2(208, 12, 56, 44),
	"right_hand": Rect2(0, 40, 64, 128),
	"chest": Rect2(128, 72, 80, 112),
	"left_hand": Rect2(272, 40, 64, 128),
	"right_arm": Rect2(0, 176, 64, 56),
	"ring": Rect2(88, 192, 32, 32),
	"waist": Rect2(128, 192, 80, 32),
	"ring2": Rect2(216, 192, 32, 32),
	"left_arm": Rect2(272, 176, 64, 56),
	"back": Rect2(0, 240, 64, 56),
	"legs": Rect2(128, 232, 80, 64),
	"feet": Rect2(272, 240, 64, 56),
}


## 판에 자리가 있는 슬롯인가.
static func has_cell(slot: String) -> bool:
	return CELLS.has(slot)


static func cell_of(slot: String) -> Rect2:
	return CELLS.get(slot, Rect2())


## 판에 자리가 없는데 장착된 슬롯. 서버가 보낸 순서를 지킨다.
static func extras(equipped: Dictionary) -> Array[String]:
	var slots: Array[String] = []
	for key: Variant in equipped:
		var slot := Protocol.as_string(key)
		if slot.is_empty() or has_cell(slot):
			continue
		if Protocol.as_string(equipped[key]).is_empty():
			continue
		slots.append(slot)
	return slots
