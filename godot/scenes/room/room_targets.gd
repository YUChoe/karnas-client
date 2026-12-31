class_name RoomTargets
extends RefCounted

## 패드로 방 안 대상 고르기(게임패드 design 4절). 순수 규칙이다.
##
## 후보는 칸이 있는 엔티티(나 제외), 출구, 통로다. 저절로 고르기는 엔티티만 보고 칸 거리
## (체비셰프)가 가까운 것, 같으면 바라보는 쪽에 가까운 것, 그래도 같으면 생물이 먼저다.
## LB·RB 넘기기는 내 캐릭터를 중심으로 화면 시계 방향(위에서 시작)이고 출구·통로는 맨
## 끝이다. 같은 칸은 생물, 물건 순이다.

const KIND_CREATURE := "creature"
const KIND_OBJECT := "object"
const KIND_EXIT := "exit"
const KIND_PASSAGE := "passage"
const EXIT_PREFIX := "exit:"
const PASSAGE_ID := "passage"
## 저절로 고르는 가장 먼 칸 거리
const AUTO_RANGE := 5


## 후보 목록. {id, cell, kind, direction}. sight 가 있으면 어두워서 보이지 않는 엔티티를 뺀다. 출구와 통로는 늘 있다
static func candidates(state: GameStateStore, layout: RoomLayout, sight: RoomSight = null) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if state == null:
		return out
	var self_id := Protocol.as_string(EntityGroups.self_entity(state.player).get("id"))
	for entity_id: Variant in state.entities:
		var entity := Protocol.as_dict(state.entities[entity_id])
		var cell: Variant = IsoGrid.parse_cell(entity.get("cell"))
		var id := Protocol.as_string(entity.get("id"), str(entity_id))
		if cell == null or id == self_id or (sight != null and sight.is_unseen(id)):
			continue
		var zone := EntityGroups.zone_of(entity)
		out.append({"id": id, "cell": cell, "direction": "",
			"kind": KIND_OBJECT if zone == EntityGroups.OBJECTS else KIND_CREATURE})
	if layout != null:
		for direction: String in layout.exits:
			out.append({"id": EXIT_PREFIX + direction, "cell": layout.exits[direction],
				"kind": KIND_EXIT, "direction": direction})
		if layout.passage is Vector2i:
			out.append({"id": PASSAGE_ID, "cell": layout.passage, "kind": KIND_PASSAGE, "direction": ""})
	return out


static func is_place(candidate: Dictionary) -> bool:
	var kind := Protocol.as_string(candidate.get("kind"))
	return kind == KIND_EXIT or kind == KIND_PASSAGE


static func find(candidates_list: Array[Dictionary], id: String) -> Dictionary:
	for candidate: Dictionary in candidates_list:
		if Protocol.as_string(candidate.get("id")) == id:
			return candidate
	return {}


## 저절로 고를 엔티티 id. 없으면 빈 문자열.
static func auto_pick(candidates_list: Array[Dictionary], me: Vector2i, facing: Vector2i) -> String:
	var best := ""
	var best_score := INF
	for candidate: Dictionary in candidates_list:
		if is_place(candidate):
			continue
		var cell: Vector2i = candidate.get("cell")
		var distance := _distance(me, cell)
		if distance > AUTO_RANGE:
			continue
		var score := distance * 100.0 + _facing_gap(me, cell, facing) * 10.0
		if Protocol.as_string(candidate.get("kind")) != KIND_CREATURE:
			score += 1.0
		if score < best_score:
			best_score = score
			best = Protocol.as_string(candidate.get("id"))
	return best


## 넘기기 순서의 id 목록.
static func cycle_order(candidates_list: Array[Dictionary], me: Vector2i) -> Array[String]:
	var items: Array[Dictionary] = []
	for candidate: Dictionary in candidates_list:
		var cell: Vector2i = candidate.get("cell")
		var offset := IsoGrid.cell_to_local(cell) - IsoGrid.cell_to_local(me)
		# 화면 위(-y)에서 시작해 시계 방향으로 0..TAU. 내 칸 위의 것은 맨 앞
		var angle := 0.0 if offset == Vector2.ZERO else fposmod(snappedf(offset.angle() + PI / 2.0, 0.001), TAU)
		if angle >= TAU - 0.001:
			angle = 0.0
		var kind := Protocol.as_string(candidate.get("kind"))
		var group := 1 if is_place(candidate) else 0
		var within := 0 if kind == KIND_CREATURE else 1
		items.append({"id": candidate.get("id"), "key": [group, snappedf(angle, 0.001), cell.x, cell.y, within,
			Protocol.as_string(candidate.get("id"))]})
	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _before(a.get("key"), b.get("key")))
	var ids: Array[String] = []
	for item: Dictionary in items:
		ids.append(Protocol.as_string(item.get("id")))
	return ids


## 지금 것에서 `step`(+1 다음, -1 앞)만큼 넘긴 id. 지금 것이 없으면 처음(또는 끝)이다.
static func cycle(candidates_list: Array[Dictionary], me: Vector2i, current: String, step: int) -> String:
	var ids := cycle_order(candidates_list, me)
	if ids.is_empty():
		return ""
	var at := ids.find(current)
	if at < 0:
		return ids[0] if step > 0 else ids[ids.size() - 1]
	return ids[posmod(at + step, ids.size())]


## 패드 A 가 보낼 동사. 적이 아닌 생물에게는 말 걸기다(공격이 앞이어도). 확인 없이 공격하지
## 않게 한다. 중립 동물(`ActionRules.WILDLIFE_FACTIONS`)은 더블클릭처럼 묻지 않고 공격하는 사냥감이라
## 예외에서 뺀다. 그 밖에는 더블클릭과 같은 기본 동작이다.
static func a_verb(entity: Dictionary, verbs: Array[String]) -> String:
	var verb := ActionRules.default_verb(verbs)
	if verb == ActionRules.ATTACK and verbs.has(ActionRules.TALK) \
			and Protocol.as_string(entity.get("disposition")) != ActionRules.DISPOSITION_HOSTILE \
			and not ActionRules.WILDLIFE_FACTIONS.has(Protocol.as_string(entity.get("faction_id"))):
		return ActionRules.TALK
	return verb


static func _distance(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


## 바라보는 쪽과 대상 쪽의 각 차(라디안, 0..PI). 같은 칸이면 0.
static func _facing_gap(me: Vector2i, cell: Vector2i, facing: Vector2i) -> float:
	var toward := Vector2(cell - me)
	if toward == Vector2.ZERO or facing == Vector2i.ZERO:
		return 0.0
	return absf(Vector2(facing).angle_to(toward))


static func _before(a: Array, b: Array) -> bool:
	for i: int in a.size():
		if a[i] == b[i]:
			continue
		return a[i] < b[i]
	return false
