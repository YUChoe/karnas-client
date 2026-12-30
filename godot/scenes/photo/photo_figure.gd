extends VBoxContainer

## 고른 것 하나를 고치는 칸들: 이름, 방향, 외형과 옷(사람), 모습(몬스터·NPC), 돌리기(장식), 빼기.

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

var _catalog: Dictionary = {}
var _names: Dictionary[String, LineEdit] = {}
var _facings: Dictionary[int, Button] = {}
var _facing_box := GridContainer.new()
var _bodies: Dictionary[String, Label] = {}
var _body_box := VBoxContainer.new()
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
	_sprite.item_selected.connect(func(i: int) -> void: command.emit("sprite", _sprite.get_item_metadata(i)))
	add_child(_sprite)
	_popover.text = "행동 창 열어 두기"
	_popover.toggled.connect(func(on: bool) -> void: command.emit("popover", on))
	add_child(_popover)
	_turn.text = "장식 돌리기"
	_turn.pressed.connect(func() -> void: command.emit("turn", null))
	add_child(_turn)
	_remove.text = "고른 것 빼기 (Delete)"
	_remove.pressed.connect(func() -> void: command.emit("remove", null))
	add_child(_remove)


## entity: 고른 엔티티(장식이면 빈 사전), selection: {id, prop}
## opened: 행동 창이 열린 엔티티의 id
func refresh(entity: Dictionary, selection: Dictionary, facing: int, opened: String) -> void:
	var is_player: bool = entity.get("kind") == ActionRules.KIND_PLAYER
	var is_monster: bool = entity.get("kind") == ActionRules.KIND_MONSTER
	var names := Protocol.as_dict(entity.get(LAYOUT.SHOWN_NAME, entity.get("name")))
	for locale: String in _names:
		_names[locale].visible = not entity.is_empty()
		if not _names[locale].has_focus():
			_names[locale].text = Protocol.as_string(names.get(locale))
	_facing_box.visible = is_player or is_monster
	for value: int in _facings:
		_facings[value].set_pressed_no_signal(value == facing)
	_body_box.visible = is_player and entity.get("look") is Dictionary
	if _body_box.visible:
		_refresh_look(Looks.normalize(entity["look"]), Protocol.as_dict(entity.get("gear_look")))
	_sprite.visible = is_monster
	for i: int in _sprite.item_count:
		if _sprite.get_item_metadata(i) == entity.get("sprite"):
			_sprite.select(i)
			break
	_popover.visible = not entity.is_empty() and not Protocol.as_bool(entity.get("is_me"))
	_popover.set_pressed_no_signal(entity.get("id") == opened)
	_turn.visible = Protocol.as_bool(selection.get("prop"))
	_remove.visible = not selection.is_empty() and not Protocol.as_bool(entity.get("is_me"))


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
