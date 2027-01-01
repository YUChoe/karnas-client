class_name CombatTurnStrip
extends HFlowContainer

## 무대 왼쪽 위 차례 띠(spec.client.combat-ui.design 5장). ATB 게이지 대신 라운드와 차례 순서를 보인다.
## 참가자는 얼굴 칸(`CombatFaceChip`)이고 이름은 칸에 마우스를 올리거나 손가락으로 누르면 나온다.
##
## 띠는 오른쪽 기록 버튼 앞에서 멈춘다. 참가자가 많아 한 줄을 넘으면 다음 줄로 넘긴다.

const STRIP_NOW := Color("fff3cf")
const STRIP_BORDER := Color("5c4a33")
const TIME_URGENT := Color("ff7a66")

## 플레이어 차례 남은 시간(item 170). 칩은 라운드 칩 바로 뒤에 두고 없으면 null 이다
var _clock := CombatTurnClock.new()
var _time_chip: Label = null
var _round_chip: Label = null
## 칩에 마지막으로 그린 초. -2 면 다시 그린다
var _shown := -2
var _translator: TranslatorService = null


## 라운드 칩과 `turn_order` 순서의 얼굴 칸을 맞춘다. `actors` 는 무대에 넘기는 참가자(`CombatStage.show_actors`)다.
## 순서가 그대로면 칸을 새로 만들지 않는다(이름을 보고 있을 때 상태가 와도 이름이 사라지지 않게).
func show_turns(combat: Dictionary, turn: String, round_number: int, actors: Array[Dictionary],
		translator: TranslatorService) -> void:
	_translator = translator
	var order: Array[String] = []
	for value: Variant in Protocol.as_array(combat.get("turn_order")):
		order.append(Protocol.as_string(value))
	if combat.is_empty() or _round_chip == null or order != _order():
		_rebuild(combat, order)
	if combat.is_empty():
		return
	_round_chip.text = translator.t("ui.combat.round", {"round": round_number})
	var by_id: Dictionary = {}
	for actor: Dictionary in actors:
		by_id[Protocol.as_string(actor.get("id"))] = actor
	for side: String in ["enemies", "allies"]:
		for value: Variant in Protocol.as_array(combat.get(side)):
			var combatant := Protocol.as_dict(value)
			var chip := _face_of(Protocol.as_string(combatant.get("id")))
			if chip != null:
				chip.show_actor(Protocol.as_dict(by_id.get(chip.id)), combatant, chip.id == turn, translator)
	_shown = -2
	_show_clock()


## 참가자 칸들(차례 순)
func faces() -> Array[CombatFaceChip]:
	var out: Array[CombatFaceChip] = []
	for child: Node in get_children():
		if child is CombatFaceChip:
			out.append(child as CombatFaceChip)
	return out


func _face_of(id: String) -> CombatFaceChip:
	for chip: CombatFaceChip in faces():
		if chip.id == id:
			return chip
	return null


func _order() -> Array[String]:
	var out: Array[String] = []
	for chip: CombatFaceChip in faces():
		out.append(chip.id)
	return out


func _rebuild(combat: Dictionary, order: Array[String]) -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	_round_chip = null
	_time_chip = null
	if combat.is_empty():
		return
	_round_chip = _chip("")
	add_child(_round_chip)
	for id: String in order:
		var chip := CombatFaceChip.new()
		chip.id = id
		add_child(chip)


## 새 `combat_state`(끝 상태면 차례를 비운 모습)로 남은 시간을 맞춘다. 칩은 `show_turns` 가 그린다.
## `lag_ms` 는 받은 뒤 그리기까지 늦춘 시간이다. 서버의 30초는 받은 때부터 줄므로 그만큼 뺀다.
func sync_clock(combat: Dictionary, lag_ms: int = 0) -> void:
	_clock.sync(combat, Time.get_ticks_msec() - lag_ms)
	_shown = -2


## 남은 시간 칩의 글자. 없으면 빈 문자열이다. 시험이 쓴다.
func time_text() -> String:
	return _time_chip.text if _time_chip != null else ""


func _process(_delta: float) -> void:
	_show_clock()


## 초가 바뀔 때만 칩을 고친다. 0 이 되거나 숨기면 매 프레임 보지 않는다.
func _show_clock() -> void:
	var seconds := _clock.seconds_left(Time.get_ticks_msec())
	set_process(seconds > 0)
	if seconds != _shown and _translator != null:
		_shown = seconds
		_show_time(seconds)


## 지금 차례의 남은 초를 라운드 칩 뒤에 보인다. 음수면 칩을 거둔다. 적으면(`CombatTurnClock.is_urgent`)
## 붉은 글자와 붉은 테두리다.
func _show_time(seconds: int) -> void:
	if seconds < 0 or get_child_count() == 0:
		if _time_chip != null:
			remove_child(_time_chip)
			_time_chip.queue_free()
			_time_chip = null
		return
	if _time_chip == null:
		_time_chip = _chip("")
		add_child(_time_chip)
		move_child(_time_chip, 1)
	var urgent := CombatTurnClock.is_urgent(seconds)
	_time_chip.text = _translator.t("ui.combat.turn_time", {"seconds": seconds})
	_time_chip.add_theme_color_override("font_color", TIME_URGENT if urgent else STRIP_NOW)
	var style := _time_chip.get_theme_stylebox("normal") as StyleBoxFlat
	style.border_color = TIME_URGENT if urgent else STRIP_BORDER
	style.set_border_width_all(2 if urgent else 1)


func _chip(text: String) -> Label:
	var chip := Label.new()
	chip.text = text
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip.add_theme_color_override("font_color", STRIP_NOW)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.066, 0.05, 0.88)
	style.border_color = STRIP_BORDER
	style.set_border_width_all(1)
	style.set_corner_radius_all(12)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 2
	style.content_margin_bottom = 2
	chip.add_theme_stylebox_override("normal", style)
	return chip
