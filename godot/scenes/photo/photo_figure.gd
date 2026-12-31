extends VBoxContainer

## 고른 것 하나를 고치는 칸들: 이름, 방향, 외형과 옷(사람), 모습(몬스터·NPC), 돌리기(장식), 빼기.
## 창이 열린 장면이면 그 창에 보이는 값: HP·기력·은화, 몹의 종류, 물건의 개수와 입음, 경매장 줄의 물건과 값.

signal command(name: String, value: Variant)

## `Look3DStudio.DIAGONALS` 순서(남동, 남서, 북서, 북동)와 단추 자리
const FACINGS := {2: "왼쪽 위", 3: "오른쪽 위", 1: "왼쪽 아래", 0: "오른쪽 아래"}
const LAYOUT := preload("res://scripts/photo/photo_layout.gd")
const BODY_LABELS := {"body": "몸", "hair": "머리 모양", "beard": "수염", "skin": "피부색", "hair_c": "머리색"}
const WEAR_LABELS := {"head": "머리", "chest": "윗옷", "legs": "바지", "feet": "신발", "left_arm": "장갑"}
## 옷 자리 → 그 자리가 정하는 외형 키
const WEAR_KEYS := {
	"head": [], "chest": ["torso", "arms", "torso_c"], "legs": ["legs", "legs_c"], "feet": ["feet", "feet_c"],
	"left_arm": ["hands"],
}

const NUMBER_LABELS := {"hp": "HP", "max_hp": "최대 HP", "stamina": "기력", "max_stamina": "최대 기력",
	"silver": "은화", "stack_count": "개수", "price": "값"}
## 경매장 줄에 넣는 물건의 칸
const GOODS_KEYS: Array[String] = ["name", "template_id", "category", "icon"]

var _catalog: Dictionary = {}
var _names: Dictionary[String, LineEdit] = {}
var _facings: Dictionary[int, Button] = {}
var _facing_box := GridContainer.new()
var _bodies: Dictionary[String, Label] = {}
var _body_box := VBoxContainer.new()
var _body_toggle := CheckButton.new()
var _number_box := GridContainer.new()
var _numbers: Dictionary[String, SpinBox] = {}
var _goods := OptionButton.new()
var _worn := CheckBox.new()
var _pick := CheckBox.new()
## 창에 보이는 줄(전투 참가자, 소지품, 경매장 줄)을 골랐으면 그 줄
var _row: Dictionary = {}
var _wears: Dictionary[String, OptionButton] = {}
var _sprite := OptionButton.new()
var _popover := CheckBox.new()
var _turn := Button.new()
var _remove := Button.new()


func build(catalog: Dictionary) -> void:
	_catalog = catalog
	var name_row := HBoxContainer.new()
	add_child(name_row)
	for locale: String in ["ko", "en"]:
		var edit := LineEdit.new()
		edit.placeholder_text = "한국어 이름" if locale == "ko" else "영어 이름"
		edit.text_submitted.connect(func(_text: String) -> void: _emit_name())
		edit.focus_exited.connect(_emit_name)
		edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_names[locale] = edit
		name_row.add_child(edit)
	_facing_box.columns = 2
	for facing: int in FACINGS:
		var button := Button.new()
		button.text = "%s 보기" % FACINGS[facing]
		button.toggle_mode = true
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(func() -> void: command.emit("facing", facing))
		_facings[facing] = button
		_facing_box.add_child(button)
	add_child(_facing_box)
	_body_toggle.text = "외형과 옷 고치기"
	_body_toggle.toggled.connect(func(on: bool) -> void: _body_box.visible = on)
	add_child(_body_toggle)
	add_child(_body_box)
	for key: String in BODY_LABELS:
		_body_box.add_child(_body_row(key))
	for slot: String in WEAR_LABELS:
		_body_box.add_child(_wear_row(slot))
	for value: Variant in Protocol.as_array(catalog.get("monsters")):
		var monster := Protocol.as_dict(value)
		_sprite.add_item(Protocol.as_string(Protocol.as_dict(monster.get("name")).get("ko")) + " 모습")
		_sprite.set_item_metadata(_sprite.item_count - 1, monster.get("sprite"))
	_sprite.clip_text = true
	_sprite.fit_to_longest_item = false
	_sprite.item_selected.connect(func(i: int) -> void:
		if _row.is_empty():
			command.emit("sprite", _sprite.get_item_metadata(i))
		else:
			command.emit("species", Protocol.as_array(_catalog.get("monsters"))[i]))
	add_child(_sprite)
	_build_values()
	_popover.text = "행동 창 열어 두기"
	_popover.toggled.connect(func(on: bool) -> void: command.emit("popover", on))
	add_child(_popover)
	_turn.text = "장식 돌리기"
	_turn.pressed.connect(func() -> void: command.emit("turn", null))
	add_child(_turn)
	_remove.text = "고른 것 빼기 (Delete)"
	_remove.pressed.connect(func() -> void: command.emit("remove", null))
	add_child(_remove)


func _build_values() -> void:
	_number_box.columns = 4
	add_child(_number_box)
	for key: String in NUMBER_LABELS:
		var label := Label.new()
		label.text = Protocol.as_string(NUMBER_LABELS[key])
		_number_box.add_child(label)
		var spin := SpinBox.new()
		spin.max_value = 999999
		spin.step = 0.1 if key.ends_with("stamina") else 1.0
		spin.min_value = 1 if key in ["max_hp", "max_stamina", "stack_count", "price"] else 0
		spin.value_changed.connect(func(value: float) -> void: command.emit("number", [key, value]))
		_numbers[key] = spin
		_number_box.add_child(spin)
	for value: Variant in Protocol.as_array(_catalog.get("items")):
		var item := Protocol.as_dict(value)
		var goods: Dictionary = {}
		for key: String in GOODS_KEYS:
			goods[key] = item.get(key)
		_goods.add_item(Protocol.as_string(Protocol.as_dict(item.get("name")).get("ko")))
		_goods.set_item_metadata(_goods.item_count - 1, goods)
	_goods.clip_text = true
	_goods.fit_to_longest_item = false
	_goods.item_selected.connect(func(i: int) -> void: command.emit("goods", _goods.get_item_metadata(i)))
	add_child(_goods)
	_worn.text = "입고 있기"
	_worn.toggled.connect(func(on: bool) -> void: command.emit("worn", on))
	add_child(_worn)
	_pick.text = "고른 물건으로 보이기"
	_pick.toggled.connect(func(_on: bool) -> void: command.emit("pick", null))
	add_child(_pick)


func _refresh_values(state: Dictionary) -> void:
	var numbers := Protocol.as_dict(state["numbers"])
	for key: String in _numbers:
		var spin := _numbers[key]
		spin.visible = numbers.has(key)
		(_number_box.get_child(spin.get_index() - 1) as Control).visible = spin.visible
		if spin.visible and not spin.get_line_edit().has_focus():
			spin.set_value_no_signal(Protocol.as_float(numbers[key]))
	_goods.visible = _row.has("mode")
	for i: int in _goods.item_count:
		if _goods.visible and Protocol.as_dict(_goods.get_item_metadata(i)).get("template_id") == _row.get("template_id"):
			_goods.select(i)
	_worn.visible = _row.has("is_equipped") and _row.get("equipment_slot") != null
	_worn.set_pressed_no_signal(Protocol.as_bool(_row.get("is_equipped")))
	var market := Protocol.as_dict(Protocol.as_dict(Protocol.as_dict(state["layout"])["view"]).get("market"))
	_pick.visible = not market.is_empty() and not _row.is_empty()
	_pick.set_pressed_no_signal(market.get("pick") == _row.get("id"))
	_pick.disabled = _pick.button_pressed


## state: `photo_panel.gd` 의 refresh 와 같다. entity 는 고른 엔티티(장식이면 빈 사전), row 는 고른 창의 줄
func refresh(state: Dictionary) -> void:
	var entity := Protocol.as_dict(state["entity"])
	var selection := Protocol.as_dict(state["selection"])
	var facing := Protocol.as_int(state["facing"])
	var opened := Protocol.as_string(Protocol.as_dict(Protocol.as_dict(state["layout"])["view"]).get("select"))
	_row = Protocol.as_dict(state["row"])
	var is_goods := _row.has("mode") or _row.has("is_equipped")
	_refresh_values(state)
	var is_player: bool = entity.get("kind") == ActionRules.KIND_PLAYER
	var is_monster: bool = entity.get("kind", _row.get("combatant_type")) == ActionRules.KIND_MONSTER
	var names := Protocol.as_dict(entity.get(LAYOUT.SHOWN_NAME, entity.get("name")))
	for locale: String in _names:
		_names[locale].visible = not entity.is_empty() and not is_goods
		if not _names[locale].has_focus():
			_names[locale].text = Protocol.as_string(names.get(locale))
	_facing_box.visible = (is_player or is_monster) and not Protocol.as_bool(state["covered"])
	for value: int in _facings:
		_facings[value].set_pressed_no_signal(value == facing)
	_body_toggle.visible = is_player and entity.get("look") is Dictionary
	_body_box.visible = _body_toggle.visible and _body_toggle.button_pressed
	if _body_toggle.visible:
		_refresh_look(Looks.normalize(entity["look"]), Protocol.as_dict(entity.get("gear_look")))
	_sprite.visible = is_monster
	for i: int in _sprite.item_count:
		if _sprite.get_item_metadata(i) == entity.get("sprite"):
			_sprite.select(i)
			break
	_popover.visible = not entity.is_empty() and not Protocol.as_bool(entity.get("is_me")) and not Protocol.as_bool(state["covered"])
	_popover.set_pressed_no_signal(entity.get("id") == opened)
	_turn.visible = Protocol.as_bool(selection.get("prop"))
	_remove.visible = not selection.is_empty() and not Protocol.as_bool(entity.get("is_me")) \
		and (_row.is_empty() or _row.has("is_equipped"))


func _refresh_look(look: Dictionary, gear: Dictionary) -> void:
	for key: String in _bodies:
		_bodies[key].text = "%s %d / %d" % [BODY_LABELS[key],
			Looks.ordinal(key, Protocol.as_string(look[key])), Looks.values(key).size()]
	for slot: String in _wears:
		_wears[slot].select(worn_index(_catalog, slot, look, gear))


## 옷 자리에 입은 것의 순번. 0 은 맨몸, 목록에 없는 옷이면 -1
static func worn_index(catalog: Dictionary, slot: String, look: Dictionary, gear: Dictionary) -> int:
	var options := [bare_of(catalog, slot)] + Protocol.as_array(Protocol.as_dict(catalog.get("outfits")).get(slot))
	for i: int in range(options.size() - 1, -1, -1):
		var option := Protocol.as_dict(options[i])
		if Protocol.as_string(option.get("gear")) != Protocol.as_string(gear.get(slot)):
			continue
		var part := Protocol.as_dict(option.get("look"))
		if part.keys().all(func(key: String) -> bool: return look.get(key) == part[key]):
			return i
	return -1


## 옷 자리에 index 번째 옷을 입힌 {look, gear_look}
static func dressed(catalog: Dictionary, slot: String, index: int, look: Dictionary, gear: Dictionary) -> Dictionary:
	var new_look := look.duplicate()
	var new_gear := gear.duplicate()
	new_gear.erase(slot)
	new_look.merge(Protocol.as_dict(bare_of(catalog, slot)["look"]), true)
	if index > 0:
		var option := Protocol.as_dict(Protocol.as_array(Protocol.as_dict(catalog.get("outfits")).get(slot))[index - 1])
		new_look.merge(Protocol.as_dict(option.get("look")), true)
		if option.has("gear"):
			new_gear[slot] = option["gear"]
	return {"look": new_look, "gear_look": new_gear}


static func bare_of(catalog: Dictionary, slot: String) -> Dictionary:
	var bare := Protocol.as_dict(catalog.get("bare"))
	var look: Dictionary = {}
	for key: String in WEAR_KEYS[slot]:
		look[key] = bare.get(key)
	return {"look": look}


func _emit_name() -> void:
	command.emit("name", {"ko": _names["ko"].text, "en": _names["en"].text})


func _body_row(key: String) -> Control:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bodies[key] = label
	row.add_child(label)
	for delta: int in [-1, 1]:
		var button := Button.new()
		button.text = "이전" if delta < 0 else "다음"
		button.pressed.connect(func() -> void: command.emit("look", [key, delta]))
		row.add_child(button)
	return row


func _wear_row(slot: String) -> Control:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = Protocol.as_string(WEAR_LABELS[slot])
	label.custom_minimum_size.x = 48
	row.add_child(label)
	var options := OptionButton.new()
	options.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	options.add_item("없음")
	for value: Variant in Protocol.as_array(Protocol.as_dict(_catalog.get("outfits")).get(slot)):
		options.add_item(Protocol.as_string(Protocol.as_dict(Protocol.as_dict(value).get("name")).get("ko")))
	options.item_selected.connect(func(i: int) -> void: command.emit("wear", [slot, i]))
	_wears[slot] = options
	row.add_child(options)
	return row
