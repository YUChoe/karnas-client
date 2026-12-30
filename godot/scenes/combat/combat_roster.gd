class_name CombatRoster
extends VBoxContainer

## 아래 창의 적·우리 편 목록(spec.client.combat-ui.design 3장).
##
## 한 행이 한 참가자다. 커서(▶), 이름, HP 막대와 n/max, 우리 편이면 기력과 상태를 보인다.
## 행을 누르거나 위에 올리면 신호로만 알린다. 대상이 되는지는 `CombatFlow` 가 정한다.

signal row_pressed(combatant_id: String)
signal row_hovered(combatant_id: String)

const ROW_HEIGHT := 32.0
const CURSOR_WIDTH := 18.0
const NAME_WIDTH := 132.0
const BAR_SIZE := Vector2(100, 14)
## 긴 이름에 자리를 내줄 때 HP 막대가 줄어드는 하한
const BAR_MIN_WIDTH := 40.0
const STAMINA_BAR_SIZE := Vector2(64, 14)
const VALUE_WIDTH := 58.0
const FALLEN := Color(1, 1, 1, 0.45)
const CURSOR_COLOUR := Color("f2c14e")

## 행 id 목록(위에서 아래). 시험이 쓴다
var row_ids: Array[String] = []


## 한 쪽의 행 목록. `marks` 는 {"turn", "cursor", "me"}(차례·커서 참가자와 내 id), `names` 는 참가자 id → 보이는 이름,
## `my_state` 는 내 `player_state`(우리 편만 넘기고 적은 빈 딕셔너리). 기력은 우리 편만이고, 나는 자주 오는
## `player_state` 값을, 동료는 참가자의 `stamina`·`max_stamina`(D6)를 쓴다. 값이 없으면(몬스터, 접속 끊김, 옛 서버) 비운다.
static func build_rows(combatants: Array, marks: Dictionary, names: Dictionary, my_state: Dictionary,
		translator: TranslatorService) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for value: Variant in combatants:
		var combatant: Dictionary = Protocol.as_dict(value)
		var id := Protocol.as_string(combatant.get("id"))
		var alive := Protocol.as_bool(combatant.get("is_alive"), true)
		var status := ""
		if not alive:
			status = translator.t("ui.combat.fallen")
		elif Protocol.as_bool(combatant.get("is_defending")):
			status = translator.t("ui.combat.defending")
		var source := my_state if id == Protocol.as_string(marks.get("me")) and not my_state.is_empty() else combatant
		var player := Protocol.as_string(combatant.get("combatant_type"), "player") == "player"
		var stamina: Variant = null
		if player and source.get("stamina") != null and source.get("max_stamina") != null:
			stamina = [Protocol.as_float(source.get("stamina")), Protocol.as_float(source.get("max_stamina"))]
		rows.append({
			"id": id, "name": Protocol.as_string(names.get(id)), "alive": alive, "status": status, "stamina": stamina,
			"hp": Protocol.as_int(combatant.get("hp")), "max_hp": Protocol.as_int(combatant.get("max_hp"), 1),
			"cursor": id == Protocol.as_string(marks.get("cursor")), "current": id == Protocol.as_string(marks.get("turn")),
		})
	return rows


## 이름 칸이 `NAME_WIDTH` 보다 더 쓸 폭. 가장 긴 이름에 맞추고 그만큼 목록의 HP 막대를 모두 같이 줄여, 줄 폭과
## 막대의 세로 줄이 그대로다. 막대가 하한에 닿고도 모자라는 이름은 줄임표로 자른다.
func _name_extra(rows: Array[Dictionary]) -> float:
	var font := get_theme_font("font", "Label")
	var font_size := get_theme_font_size("font_size", "Label")
	var longest := 0.0
	for row: Dictionary in rows:
		longest = maxf(longest, font.get_string_size(
			Protocol.as_string(row.get("name")), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
	return clampf(ceilf(longest) - NAME_WIDTH, 0.0, BAR_SIZE.x - BAR_MIN_WIDTH)


## 행을 다시 만든다. `rows` 의 항목은 {"id", "name", "hp", "max_hp", "alive", "cursor",
## "current", "stamina"(null 또는 [값, 최대], 실수), "status"}. `columns` 가 참이면 기력·상태 칸을 둔다.
func show_rows(rows: Array[Dictionary], columns: bool) -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	row_ids.clear()
	var focus: Control = null
	var extra := _name_extra(rows)
	for row: Dictionary in rows:
		var button := _row(row, columns, extra)
		add_child(button)
		row_ids.append(Protocol.as_string(row.get("id")))
		if Protocol.as_bool(row.get("cursor")) or (focus == null and Protocol.as_bool(row.get("current"))):
			focus = button
	# 행이 창보다 많으면 스크롤된다(한 전투에 적이 여럿일 때). 커서·차례 행이 보이게 한다
	var scroll := get_parent() as ScrollContainer
	if scroll != null and focus != null:
		var shown := focus
		(func() -> void:
			if is_instance_valid(shown) and shown.is_inside_tree():
				scroll.ensure_control_visible(shown)).call_deferred()


func _row(row: Dictionary, columns: bool, extra: float) -> Button:
	var id := Protocol.as_string(row.get("id"))
	var button := Button.new()
	button.custom_minimum_size = Vector2(0, TextSize.row(ROW_HEIGHT))
	button.focus_mode = Control.FOCUS_NONE
	button.flat = not Protocol.as_bool(row.get("cursor")) and not Protocol.as_bool(row.get("current"))
	button.pressed.connect(func() -> void: row_pressed.emit(id))
	button.mouse_entered.connect(func() -> void: row_hovered.emit(id))
	if not Protocol.as_bool(row.get("alive"), true):
		button.modulate = FALLEN

	var line := HBoxContainer.new()
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line.offset_left = 6
	line.offset_right = -6
	line.add_theme_constant_override("separation", 8)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(line)

	var cursor := _label("▶" if Protocol.as_bool(row.get("cursor")) else "", CURSOR_WIDTH)
	cursor.add_theme_color_override("font_color", CURSOR_COLOUR)
	line.add_child(cursor)
	var name_label := _label(Protocol.as_string(row.get("name")), NAME_WIDTH + extra)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL if not columns else Control.SIZE_FILL
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	line.add_child(name_label)

	var hp := Protocol.as_int(row.get("hp"))
	var max_hp := maxi(1, Protocol.as_int(row.get("max_hp"), 1))
	line.add_child(_bar(hp, max_hp, BAR_SIZE - Vector2(extra, 0)))
	line.add_child(_label("%d/%d" % [hp, max_hp], VALUE_WIDTH))

	if columns:
		var pair := Protocol.as_array(row.get("stamina"))
		if pair.size() == 2:
			var top := maxf(1.0, Protocol.as_float(pair[1], 1.0))
			var value := clampf(Protocol.as_float(pair[0]), 0.0, top)
			line.add_child(_bar(value, top, STAMINA_BAR_SIZE, true))
			line.add_child(_label("%s/%s" % [Condition.amount_text(value), Condition.amount_text(top)], VALUE_WIDTH - 14.0))
		else:
			line.add_child(_spacer(STAMINA_BAR_SIZE.x))
			line.add_child(_label("—", VALUE_WIDTH - 14.0))
		var status := _label(Protocol.as_string(row.get("status")), 0.0)
		status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(status)
	return button


func _label(text: String, width: float) -> Label:
	var label := Label.new()
	label.text = text
	label.custom_minimum_size = Vector2(width, 0)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _bar(value: float, top: float, bar_size: Vector2, stamina: bool = false) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = bar_size
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.show_percentage = false
	bar.max_value = top
	bar.value = value
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if stamina:
		var fill := StyleBoxFlat.new()
		fill.bg_color = Color("c9a248")
		bar.add_theme_stylebox_override("fill", fill)
	return bar


func _spacer(width: float) -> Control:
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(width, 0)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return spacer
