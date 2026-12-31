class_name RoomSight
extends RefCounted

## 방에서 지금 무엇이 보이는가. 이름표, 목록, 누르기, 패드 후보가 모두 이 판단(`is_unseen`)을 쓴다.
##
## 서버가 기능 `light` 를 알릴 때만 어두워진다. 화면에서만 빼는 것이고 서버는 방의 엔티티를 다 보낸다.
## 늘 보이는 것: 나, 나를 쫓는 몹, 나와 싸우는 이, 내가 다가가는 대상. 칸이 없는 엔티티도 목록에 그대로 둔다.

## 보이지 않는 것들이 바뀌었다. 목록과 선택을 다시 맞춘다
signal changed()

## 이 밝기부터 나타나고, 나타난 뒤에는 더 어두워져야 사라진다. 빛 가장자리에서 깜빡이지 않는다.
## 광원이 없으면 둘레 여덟 칸, 횃불(2칸)을 들면 두 칸 떨어진 곳까지 보이는 값이다
const APPEAR := 0.09
const VANISH := 0.05
## 이만큼 어두워진 뒤부터 뺀다. 해가 지는 동안 화면이 아직 밝으면 다 보인다
const HIDE_FROM := 0.5
## 낮밤이 바뀌는 데 걸리는 시간(초)
const DUSK_SECONDS := 4.0
## 걷는 동안 다시 보는 간격(초)
const EVERY := 0.1
## 물러선 몹의 알림. 보이지 않으면 뒤에 `UNSEEN` 을 붙인 글로 바꾼다
const HOLDS_BACK: Array[String] = ["monster.holds_back", "monster.holds_back.pack"]
const UNSEEN := ".unseen"

## 지금 어두운 정도(0~1)
var darkness := 0.0
var _state: GameStateStore = null
var _layout: RoomLayout = null
## 지금 그리는 방의 밝기 값. 방 전환 효과가 덮기 전에는 옛 방의 것이다
var _room_light := ""
var _fires: Array[Dictionary] = []
## 엔티티 id → 보이는가. 어두운 방에서만 채운다
var _seen: Dictionary = {}
var _since := 0.0


func bind(state: GameStateStore) -> void:
	_state = state


func enabled() -> bool:
	return _state != null and _state.has_feature(Protocol.FEATURE_LIGHT)


## 지금 있는 방이 어두운가(기능, 방의 밝기 값, 낮밤). 빛이 있는지는 보지 않는다
static func is_dark_room(state: GameStateStore) -> bool:
	return state.has_feature(Protocol.FEATURE_LIGHT) and RoomView.available(state) \
		and RoomLight.darkness(Protocol.as_string(state.room.get("light")), state.time_of_day == "night") > 0.0


## 새 방. 낮밤을 바꾸는 동안의 밝기를 잇지 않고 바로 그 방의 밝기로 시작한다
func reset(layout: RoomLayout) -> void:
	_layout = layout
	_room_light = Protocol.as_string(_state.room.get("light"))
	_fires = RoomLight.of_layout(layout)
	darkness = _wanted()


func _wanted() -> float:
	if _layout == null or not enabled():
		return 0.0
	return RoomLight.darkness(_room_light, _state.time_of_day == "night")


## 해가 지거나 뜨는 중인가
func is_fading() -> bool:
	return not is_equal_approx(darkness, _wanted())


## 낮밤을 진행하고 빛이 움직였을 때 다시 본다. more: 다음 프레임에도 움직이는가. 멈추는 프레임에는 꼭 다시 본다
func advance(delta: float, actors: Array[Dictionary], foot: Callable, more: bool) -> void:
	darkness = move_toward(darkness, _wanted(), delta / DUSK_SECONDS)
	_since += delta
	if _since >= EVERY or not more:
		update(actors, foot)


## 지금 방의 빛들: 불 켜진 사물, 광원을 든 이, 광원이 없으면 내 둘레
func lights(actors: Array[Dictionary], foot: Callable) -> Array[Dictionary]:
	var out := _fires.duplicate()
	var centre := IsoCamera.content_rect().get_center()
	for actor: Dictionary in actors:
		var is_me := Protocol.as_bool(actor.get("is_me"))
		var radius := Protocol.as_float(Protocol.as_dict(actor.get("light")).get("radius"))
		if not is_me and radius <= 0.0:
			continue
		var at: Vector2 = foot.call(actor)
		if is_me:
			centre = at
		if radius > 0.0:
			out.append(RoomLight.light(at, radius, RoomLight.FIRE, 1.0))
		else:
			out.append(RoomLight.light(at, RoomLight.SELF_RADIUS, RoomLight.SELF, RoomLight.SELF_POWER))
	return RoomLight.nearest(out, centre)


## 보이는 것을 다시 정한다. actors: `RoomView` 의 항목, foot: 항목 → 지금 그려지는 발 자리
func update(actors: Array[Dictionary], foot: Callable) -> void:
	_since = 0.0
	var next: Dictionary = {}
	if darkness >= HIDE_FROM:
		var lit := lights(actors, foot)
		for actor: Dictionary in actors:
			var id := Protocol.as_string(actor.get("id"))
			next[id] = Protocol.as_bool(actor.get("is_me")) or _always_seen(id) \
				or RoomLight.at(lit, foot.call(actor)) >= (VANISH if _seen.get(id, false) else APPEAR)
	_replace(next)


## 새 방을 받았으나 아직 옛 방을 그리는 동안. 새 방이 어두우면 빛을 볼 때까지 목록에 내지 않는다
func hold() -> void:
	var next: Dictionary = {}
	if is_dark_room(_state):
		for id: Variant in _state.entities:
			if IsoGrid.parse_cell(Protocol.as_dict(_state.entities[id]).get("cell")) != null:
				next[str(id)] = _always_seen(str(id))
	_replace(next)


func _replace(next: Dictionary) -> void:
	var before := _hidden(_seen)
	_seen = next
	if _hidden(next) != before:
		changed.emit()


static func _hidden(seen: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for id: Variant in seen:
		if not seen[id]:
			out[id] = true
	return out


func _always_seen(id: String) -> bool:
	return ChaseMark.in_room(_state, id) == ChaseMark.ME or id == _state.approach.target or _fights_me(id)


func _fights_me(id: String) -> bool:
	if Protocol.as_bool(_state.combat.get("is_over")):
		return false
	for side: String in ["enemies", "allies"]:
		for value: Variant in Protocol.as_array(_state.combat.get(side)):
			if Protocol.as_string(Protocol.as_dict(value).get("id")) == id:
				return true
	return false


## 어두워서 보이지 않는 엔티티인가. 밝은 방이면 늘 거짓이다
func is_unseen(entity_id: String) -> bool:
	return not _seen.get(entity_id, true)


## 그 엔티티가 어두워서 보이지 않는가를 상태의 칸만으로 정한다. 방에 들어서자마자 온 알림은 화면이 아직 옛 방을
## 그리는 때라 `is_unseen` 을 쓸 수 없다. 방 사본에 없거나 칸이 없으면 보이는 것으로 둔다
static func is_dark_at(state: GameStateStore, entity_id: String) -> bool:
	var at: Variant = IsoGrid.parse_cell(Protocol.as_dict(state.entities.get(entity_id)).get("cell"))
	if at == null or not is_dark_room(state):
		return false
	var lit := RoomLight.of_layout(RoomLayout.parse(state.room.get("layout")))
	for id: Variant in state.entities:
		var entity := Protocol.as_dict(state.entities[id])
		var cell: Variant = IsoGrid.parse_cell(entity.get("cell"))
		var radius := Protocol.as_float(RoomLight.held_by(entity).get("radius"))
		if cell != null and radius > 0.0:
			lit.append(RoomLight.light(IsoGrid.cell_to_local(cell), radius, RoomLight.FIRE, 1.0))
	if state.self_cell is Vector2i:
		var mine := Protocol.as_float(RoomLight.held_by(state.player).get("radius"))
		lit.append(RoomLight.light(IsoGrid.cell_to_local(state.self_cell), mine if mine > 0.0 else RoomLight.SELF_RADIUS,
			RoomLight.SELF, 1.0 if mine > 0.0 else RoomLight.SELF_POWER))
	return RoomLight.at(lit, IsoGrid.cell_to_local(at)) < APPEAR


## 물러선 몹이 보이지 않으면 이름 없는 글로 바꾼다. 무리는 한 마리라도 보이면 그대로다
static func event_message(message: Dictionary, state: GameStateStore) -> Dictionary:
	var key := Protocol.as_string(message.get("key"))
	if not HOLDS_BACK.has(key):
		return message
	var id := Protocol.as_string(Protocol.as_dict(message.get("params")).get("monster_id"))
	if not is_dark_at(state, id):
		return message
	var pack := Protocol.as_string(Protocol.as_dict(state.entities.get(id)).get("pack_id"))
	for other: Variant in state.entities:
		if not pack.is_empty() and Protocol.as_string(Protocol.as_dict(state.entities[other]).get("pack_id")) == pack \
				and not is_dark_at(state, str(other)):
			return message
	return {"key": key + UNSEEN, "params": message.get("params")}


## 방 엔티티에서 보이지 않는 것을 뺀 사본
func seen_entities() -> Dictionary:
	var out := _state.entities.duplicate()
	for id: Variant in _state.entities:
		if is_unseen(str(id)):
			out.erase(id)
	return out
