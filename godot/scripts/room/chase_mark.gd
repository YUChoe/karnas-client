class_name ChaseMark
extends RefCounted

## 다가오는 몹의 표시(서버 엔티티 `chasing`): 누구를 쫓는지 가르기와 머리 위 느낌표.
##
## `chasing` 은 쫓기는 플레이어의 엔티티 id 다. 끝나면 null 이 오고, 쫓지 않으면 필드가 없다.
## 방 화면 이름표(`RoomLabels`)와 목록 행(`EntityButton`)이 같은 판정(`of`)을 쓴다.

enum { NONE, ME, OTHER }

const FIELD := "chasing"
const TEXT := "!"
## 이름표 글자 크기에 대한 배율. 남을 쫓는 몹은 조금 작다
const SCALES := {ME: 1.6, OTHER: 1.3}
const COLOURS := {ME: RoomPainter.CHASE_ME, OTHER: RoomPainter.CHASE_OTHER}
const TEXT_KEYS := {ME: "ui.entity.chasing_me", OTHER: "ui.entity.chasing_other"}
const OUTLINE := Color(0, 0, 0, 0.95)
const OUTLINE_SIZE := 8
## 획을 좌우로만 굵게 하려고 겹쳐 그리는 자리(px). 획이 가늘면 외곽선에 묻혀 어둡게 보이고,
## 위아래로도 굵히면 막대와 점이 붙는다
const BOLD_SHIFTS: Array[float] = [-1.0, 0.0, 1.0]
## 이름표와의 틈(px)
const GAP := 2.0


## 엔티티의 표시. 살아 있는 몬스터가 아니거나 `chasing` 이 id 문자열이 아니면 NONE
static func of(entity: Dictionary, my_id: String) -> int:
	var target := Protocol.as_string(entity.get(FIELD))
	if target.is_empty() or Protocol.as_string(entity.get("kind")) != ActionRules.KIND_MONSTER \
			or not Protocol.as_bool(entity.get("is_alive"), true):
		return NONE
	return ME if target == my_id else OTHER


## 방 사본에 있는 엔티티의 표시. 이미 빠진 몹(출구로 걸어 나가는 중)은 NONE
static func in_room(state: GameStateStore, id: String) -> int:
	return of(Protocol.as_dict(state.entities.get(id)), Protocol.as_string(state.player.get("id")))


## 나를 쫓던 표시를 방 사본에서 지운다(내 전투가 열렸다). 지운 것이 있으면 참
static func clear_mine(entities: Dictionary, my_id: String) -> bool:
	var cleared := false
	for id: Variant in entities:
		var entity := Protocol.as_dict(entities[id])
		if of(entity, my_id) == ME:
			entity.erase(FIELD)
			cleared = true
	return cleared


static func size_of(mark: int, label_size: int) -> int:
	return roundi(label_size * Protocol.as_float(SCALES.get(mark), 1.0))


## 느낌표 상자: 이름표(label) 바로 위 가운데. 화면 위로 나가면 이름표 오른쪽이다
static func box_of(font: Font, mark: int, label_size: int, label: Rect2) -> Rect2:
	var font_size := size_of(mark, label_size)
	# 글자 위아래의 빈 줄 높이를 빼고 느낌표가 차지하는 만큼만 잡는다
	var box := Rect2(Vector2.ZERO, Vector2(
		font.get_string_size(TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x, font_size * 0.8))
	box.position = Vector2(label.get_center().x - box.size.x * 0.5, label.position.y - GAP - box.size.y)
	if box.position.y < 0.0:
		box.position = Vector2(label.end.x + GAP * 2.0, label.end.y - box.size.y - GAP)
	return box


static func draw(canvas: CanvasItem, font: Font, mark: int, label_size: int, box: Rect2) -> void:
	var font_size := size_of(mark, label_size)
	var origin := Vector2(box.position.x, box.end.y)
	var colour: Color = COLOURS[mark]
	canvas.draw_string_outline(font, origin, TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, OUTLINE_SIZE, OUTLINE)
	for shift: float in BOLD_SHIFTS:
		canvas.draw_string(font, origin + Vector2(shift, 0.0), TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, colour)
