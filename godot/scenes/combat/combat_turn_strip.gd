class_name CombatTurnStrip
extends HBoxContainer

## 무대 왼쪽 위 차례 띠(spec.client.combat-ui.design 5장). ATB 게이지 대신 라운드와 차례 순서를
## 칩으로 보인다. 적 칩은 붉은 글자, 쓰러진 참가자는 흐리게.

const STRIP_ENEMY := Color("e8a39c")
const STRIP_TEXT := Color("b9a98c")
const STRIP_NOW := Color("fff3cf")
const STRIP_BORDER := Color("5c4a33")
const STRIP_BORDER_NOW := Color("f2c14e")
const FALLEN := Color(1, 1, 1, 0.45)
const TIME_URGENT := Color("ff7a66")

## 플레이어 차례 남은 시간(item 170). 칩은 라운드 칩 바로 뒤에 두고 없으면 null 이다
var _clock := CombatTurnClock.new()
var _time_chip: Label = null
## 칩에 마지막으로 그린 초. -2 면 다시 그린다
var _shown := -2
var _translator: TranslatorService = null


## 라운드 칩과 `turn_order` 순서의 이름 칩을 다시 만든다. 지금 차례는 금색 테두리와 ▶ 다.
func show_turns(combat: Dictionary, turn: String, round_number: int, names: Dictionary,
		translator: TranslatorService) -> void:
	_translator = translator
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	_time_chip = null
	_shown = -2
	if combat.is_empty():
		return
	add_child(_chip(translator.t("ui.combat.round", {"round": round_number}), STRIP_NOW, false, true))
	var enemy_ids := _ids(Protocol.as_array(combat.get("enemies")))
	for value: Variant in Protocol.as_array(combat.get("turn_order")):
		var id := Protocol.as_string(value)
		var now := id == turn
		var colour := STRIP_ENEMY if enemy_ids.has(id) else STRIP_TEXT
		var chip := _chip(("▶ " if now else "") + Protocol.as_string(names.get(id)), STRIP_NOW if now else colour, now, false)
		if not _is_alive(combat, id):
			chip.modulate = FALLEN
		add_child(chip)
	_show_clock()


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
		_time_chip = _chip("", STRIP_NOW, false, false)
		add_child(_time_chip)
		move_child(_time_chip, 1)
	var urgent := CombatTurnClock.is_urgent(seconds)
	_time_chip.text = _translator.t("ui.combat.turn_time", {"seconds": seconds})
	_time_chip.add_theme_color_override("font_color", TIME_URGENT if urgent else STRIP_NOW)
	var style := _time_chip.get_theme_stylebox("normal") as StyleBoxFlat
	style.border_color = TIME_URGENT if urgent else STRIP_BORDER
	style.set_border_width_all(2 if urgent else 1)


func _chip(text: String, colour: Color, now: bool, plain: bool) -> Label:
	var chip := Label.new()
	chip.text = text
	chip.add_theme_color_override("font_color", colour)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.066, 0.05, 0.88)
	style.border_color = STRIP_BORDER_NOW if now else STRIP_BORDER
	style.set_border_width_all(2 if now else 1)
	style.set_corner_radius_all(12)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 2
	style.content_margin_bottom = 2
	if plain:
		style.border_color = STRIP_BORDER
	chip.add_theme_stylebox_override("normal", style)
	return chip


func _ids(combatants: Array) -> Array[String]:
	var ids: Array[String] = []
	for value: Variant in combatants:
		ids.append(Protocol.as_string(Protocol.as_dict(value).get("id")))
	return ids


func _is_alive(combat: Dictionary, combatant_id: String) -> bool:
	for side: String in ["enemies", "allies"]:
		for value: Variant in Protocol.as_array(combat.get(side)):
			var combatant: Dictionary = Protocol.as_dict(value)
			if Protocol.as_string(combatant.get("id")) == combatant_id:
				return Protocol.as_bool(combatant.get("is_alive"), true)
	return true
