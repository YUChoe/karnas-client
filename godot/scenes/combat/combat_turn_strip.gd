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


## 라운드 칩과 `turn_order` 순서의 이름 칩을 다시 만든다. 지금 차례는 금색 테두리와 ▶ 다.
func show_turns(combat: Dictionary, turn: String, round_number: int, names: Dictionary,
		translator: TranslatorService) -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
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
