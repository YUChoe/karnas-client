class_name RoomSpeech
extends Control

## 방에서 한 말과 표현을 그 사람의 이름표 위에 잠시 띄운다. 그림 상자 없이 글만 그리고, 이어서 말하면 위로 쌓는다.
##
## 누구의 글인지는 엔티티 id 로만 정한다: 방 채팅은 `from.id`, 표현은 `params.actor_id`, 내 표현(`emote.*.self`)은 나.
## id 가 없는 서버의 표현은 띄우지 않는다(기록 줄은 그대로다). 이름표를 그린 사람 위에만 띄우므로 어두워서 이름표가
## 없으면 글도 없다. 그리기만 하고 입력을 받지 않는다.

## 보이는 시간(초) = BASE + 글자 수 × PER_CHAR, MIN~MAX. 마지막 FADE 동안 흐려진다
const BASE_SECONDS := 2.5
const CHAR_SECONDS := 0.08
const MIN_SECONDS := 3.5
const MAX_SECONDS := 9.0
const FADE_SECONDS := 1.0
## 한 사람 위에 쌓는 글의 수. 넘으면 오래된 것부터 뺀다
const MAX_STACK := 3
## 글 하나의 너비(기본 글자 15 기준 px)와 줄 수. 넘으면 끝을 줄인다
const WIDTH := 260.0
const MAX_LINES := 3
## 글과 글, 글과 이름표 사이, 화면 가장자리까지의 틈(px)
const GAP := 3.0
const MARGIN := 6.0
## 다른 이름표나 글과 겹칠 때 비키는 횟수
const DODGES := 4
## 글의 종류. 파티 말은 색으로, 몸짓은 색과 기울임으로 방 말과 가른다
enum { SPEECH, PARTY, GESTURE }
const COLOURS := {SPEECH: Color("fbf6e9"), PARTY: Color("a9f7c8"), GESTURE: Color("e4cdff")}
## 말을 띄우는 채널. 귓속말은 방에 있는 사람이 다 들은 것처럼 보이므로 없다. 파티 말은 서버가 파티원에게만 보낸 것으로
## 본다(클라이언트는 누가 파티원인지 모른다). 지금 서버에는 파티 채널이 없다
const CHANNELS := {Protocol.CHAT_ROOM: SPEECH, EventLog.CHANNEL_PARTY: PARTY}
## 밝은 바닥에서 가는 획이 외곽선에 묻히지 않게 조금 굵힌다
const EMBOLDEN := 0.5
const SLANT := Transform2D(Vector2(1.0, 0.22), Vector2(0.0, 1.0), Vector2.ZERO)
const OUTLINE := Color(0, 0, 0, 0.9)
const OUTLINE_SIZE := 5

## 왼쪽에서 목록 손잡이가 덮는 폭. `MainArea` 가 정한다
var left_inset := 0.0
var _right_inset := 0.0
var _state: GameStateStore = null
var _translator: TranslatorService = null
var _room_id := ""
## 엔티티 id → [{text, kind, age, life, shaped: TextParagraph}]. 오래된 것이 앞이다
var _said: Dictionary = {}
## 엔티티 id → 이름표 상자(`RoomLabels.draw`). 앞에 있는 사람부터다
var _plates: Dictionary = {}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	set_process(false)


func bind(state: GameStateStore, translator: TranslatorService) -> void:
	_state = state
	_translator = translator
	_state.chat_received.connect(_on_chat)
	_state.event_received.connect(_on_event)
	_state.room_changed.connect(_on_room_changed)
	_state.entities_changed.connect(_drop_absent)
	_state.combat_changed.connect(_on_combat_changed)


## 지금 그린 이름표들. 사람이 걸으면 글도 따라간다
func place(plates: Dictionary, right_inset: float) -> void:
	_plates = plates
	_right_inset = right_inset
	queue_redraw()


## 이 사람 위에 떠 있는 글. 오래된 것부터다
func lines_of(entity_id: String) -> Array[String]:
	var out: Array[String] = []
	for line: Dictionary in Protocol.as_array(_said.get(entity_id)):
		out.append(Protocol.as_string(line.get("text")))
	return out


static func seconds_for(text: String) -> float:
	return clampf(BASE_SECONDS + text.length() * CHAR_SECONDS, MIN_SECONDS, MAX_SECONDS)


static func alpha_at(age: float, life: float) -> float:
	return clampf((life - age) / FADE_SECONDS, 0.0, 1.0)


func _process(delta: float) -> void:
	advance(delta)


## 시간을 진행한다. 흐려지거나 사라질 때만 다시 그린다
func advance(delta: float) -> void:
	for id: Variant in _said.keys():
		var kept: Array = []
		for line: Dictionary in _said[id]:
			line["age"] = Protocol.as_float(line.get("age")) + delta
			var left := Protocol.as_float(line.get("life")) - Protocol.as_float(line.get("age"))
			if left > 0.0:
				kept.append(line)
			if left < FADE_SECONDS:
				queue_redraw()
		_said[id] = kept
		if kept.is_empty():
			_said.erase(id)
	set_process(not _said.is_empty())


func clear() -> void:
	_said.clear()
	set_process(false)
	queue_redraw()


func _on_chat(entry: Dictionary) -> void:
	var channel := Protocol.as_string(entry.get("channel"))
	if CHANNELS.has(channel):
		_say(Protocol.as_string(Protocol.as_dict(entry.get("from")).get("id")),
			Protocol.as_string(entry.get("message")), Protocol.as_int(CHANNELS[channel]))


func _on_event(entry: Dictionary) -> void:
	var message := Protocol.as_dict(entry.get("message"))
	var emote := Emotes.parse_event(Protocol.as_string(message.get("key")))
	if emote.is_empty():
		return
	var id := Protocol.as_string(Protocol.as_dict(message.get("params")).get("actor_id"))
	if Protocol.as_bool(emote.get("mine")):
		id = _my_id()
	var emote_id := Protocol.as_string(emote.get("id"))
	_say(id, Emotes.overhead_text(emote_id, _translator), GESTURE if Emotes.is_gesture(emote_id) else SPEECH)


func _say(entity_id: String, text: String, kind: int) -> void:
	text = text.strip_edges()
	if text.is_empty() or entity_id.is_empty() or _fighting() or not _is_here(entity_id):
		return
	var lines := Protocol.as_array(_said.get(entity_id))
	lines.append({"text": text, "kind": kind, "age": 0.0, "life": seconds_for(text)})
	while lines.size() > MAX_STACK:
		lines.pop_front()
	_said[entity_id] = lines
	set_process(true)
	queue_redraw()


func _my_id() -> String:
	return Protocol.as_string(_state.player.get("id"))


func _is_here(entity_id: String) -> bool:
	return entity_id == _my_id() or _state.entities.has(entity_id)


## 전투 화면이 방을 덮는 동안 한 말은 띄우지 않는다. 전투가 끝난 뒤 늦게 나오지 않는다
func _fighting() -> bool:
	return not _state.combat.is_empty() and not Protocol.as_bool(_state.combat.get("is_over"))


func _on_combat_changed() -> void:
	if _fighting():
		clear()


## 방을 옮기면 바로 지운다. 같은 방의 재동기화(`look`)는 지우지 않는다
func _on_room_changed() -> void:
	var id := Protocol.as_string(_state.room.get("id"))
	if id != _room_id:
		_room_id = id
		clear()


func _drop_absent() -> void:
	for id: Variant in _said.keys():
		if not _is_here(str(id)):
			_said.erase(id)
			queue_redraw()


func _draw() -> void:
	for block: Dictionary in _blocks():
		var line: Dictionary = block.get("line")
		var box: Rect2 = block.get("box")
		var shaped: TextParagraph = line.get("shaped")
		var alpha := alpha_at(Protocol.as_float(line.get("age")), Protocol.as_float(line.get("life")))
		var colour: Color = COLOURS[Protocol.as_int(line.get("kind"))]
		# 한 줄씩 그린다. `TextParagraph.draw_outline` 은 `max_lines_visible` 을 넘은 줄의 외곽선까지 그린다
		var top := box.position.y
		for i: int in mini(shaped.get_line_count(), MAX_LINES):
			var line_size := shaped.get_line_size(i)
			var at := Vector2(box.get_center().x - line_size.x * 0.5, top)
			shaped.draw_line_outline(get_canvas_item(), at, i, OUTLINE_SIZE, Color(OUTLINE, OUTLINE.a * alpha))
			shaped.draw_line(get_canvas_item(), at, i, Color(colour, alpha))
			top += line_size.y


## 그릴 글과 자리 [{line, box}]
func _blocks() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _said.is_empty():
		return out
	var view := Rect2(Vector2.ZERO, size)
	var area := Rect2(left_inset + MARGIN, MARGIN, size.x - left_inset - _right_inset - MARGIN * 2.0, size.y - MARGIN * 2.0)
	var taken: Array[Rect2] = []
	taken.assign(_plates.values())
	for id: Variant in _plates:
		var plate: Rect2 = _plates[id]
		if not _said.has(id) or not view.intersects(plate):
			continue
		var lines := Protocol.as_array(_said[id])
		var sizes: Array[Vector2] = []
		for line: Dictionary in lines:
			if not line.has("shaped"):
				line["shaped"] = _shape(Protocol.as_string(line.get("text")), Protocol.as_int(line.get("kind")) == GESTURE)
			var shaped: TextParagraph = line["shaped"]
			sizes.append(shaped.get_size())
		var boxes := stack(sizes, plate, area, taken)
		for i: int in boxes.size():
			out.append({"line": lines[lines.size() - boxes.size() + i], "box": boxes[i]})
		taken.append_array(boxes)
	return out


## 글 상자들(오래된 것이 위). 새 글이 이름표 바로 위다. 위가 모자라면 오래된 것부터 빼고, 하나도 들어가지 않으면
## 이름표 아래에 둔다. area 밖으로 나가지 않게 밀고, taken(다른 이름표와 글)과 겹치면 비킨다
static func stack(sizes: Array[Vector2], plate: Rect2, area: Rect2, taken: Array[Rect2]) -> Array[Rect2]:
	var first := sizes.size()
	var total := Vector2(0.0, -GAP)
	while first > 0:
		var next := total.y + GAP + sizes[first - 1].y
		if first < sizes.size() and plate.position.y - GAP - next < area.position.y:
			break
		first -= 1
		total = Vector2(maxf(total.x, sizes[first].x), next)
	var at := Vector2(plate.get_center().x - total.x * 0.5, plate.position.y - GAP - total.y)
	at.x = clampf(at.x, area.position.x, maxf(area.position.x, area.end.x - total.x))
	if at.y < area.position.y:
		at.y = plate.end.y + GAP
	at = _dodge(Rect2(at, total), plate, area, taken)
	var out: Array[Rect2] = []
	for i: int in range(first, sizes.size()):
		out.append(Rect2(Vector2(at.x + (total.x - sizes[i].x) * 0.5, at.y), sizes[i]))
		at.y += sizes[i].y + GAP
	return out


## 겹치지 않는 자리. 옆으로 비켜도 제 이름 가운데 위에 걸치면 옆으로, 아니면 위로 비킨다. 위로 먼저 올리면 뒤에 선
## 사람의 이름표 위에 놓여 그 사람의 말로 읽힌다
static func _dodge(box: Rect2, plate: Rect2, area: Rect2, taken: Array[Rect2]) -> Vector2:
	var middle := plate.get_center().x
	for _try: int in DODGES:
		var hits := taken.filter(func(other: Rect2) -> bool: return other.intersects(box))
		if hits.is_empty():
			break
		var left := INF
		var right := -INF
		var top := INF
		for other: Rect2 in hits:
			left = minf(left, other.position.x - GAP - box.size.x)
			right = maxf(right, other.end.x + GAP)
			top = minf(top, other.position.y - GAP - box.size.y)
		var sides: Array[float] = [left, right]
		if right - box.position.x < box.position.x - left:
			sides.reverse()
		for x: float in sides:
			var moved := Rect2(Vector2(x, box.position.y), box.size)
			if x >= area.position.x and moved.end.x <= area.end.x and x <= middle and moved.end.x >= middle \
					and not taken.any(func(other: Rect2) -> bool: return other.intersects(moved)):
				return moved.position
		if top < area.position.y:
			break
		box.position.y = top
	return box.position


## 플레이어가 쓴 글은 서식 없이 그대로 그린다(`RichTextLabel` 을 쓰지 않는다)
func _shape(text: String, gesture: bool) -> TextParagraph:
	var font := FontVariation.new()
	font.base_font = get_theme_font("font", "Label")
	font.variation_embolden = EMBOLDEN
	if gesture:
		font.variation_transform = SLANT
	var out := TextParagraph.new()
	out.width = TextSize.px(WIDTH)
	out.break_flags = TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	out.max_lines_visible = MAX_LINES
	out.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	out.add_string(text, font, get_theme_font_size("font_size", "Label"))
	return out
