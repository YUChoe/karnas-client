extends Node

## 포토 모드의 뿌리. 장면과 배치를 들고, 조작 창의 명령을 배치에 적어 무대에 다시 합친다.

const STAGE := preload("res://scenes/photo/photo_stage.gd")
const CANVAS := preload("res://scenes/photo/photo_canvas.gd")
const PANEL := preload("res://scenes/photo/photo_panel.gd")
const FIGURE := preload("res://scenes/photo/photo_figure.gd")
const ADD_LIST := preload("res://scenes/photo/photo_add_list.gd")
const FILES := preload("res://scripts/photo/photo_files.gd")
const SHOOTER := preload("res://scenes/photo/photo_shooter.gd")
const LAYOUT := preload("res://scripts/photo/photo_layout.gd")
## 게임의 설정·저장 로그인·지도 기억과 섞이지 않는 `user://`
const PROP_NAMES := preload("res://scripts/photo/photo_prop_names.gd")
const USER_DIR := "karnas-photo"
const LOCALES: Array[String] = ["ko", "en"]
const UNDO_LIMIT := 200
const PANEL_SIZE := Vector2i(610, 960)

var _stage := STAGE.new()
var _canvas := CANVAS.new()
var _panel: PANEL = null
var _catalog: Dictionary = {}
var _crops: Dictionary = {}
var _scene := ""
var _doc: Dictionary = {}
var _layout_name := ""
var _layout: Dictionary = {}
var _saved: Dictionary = {}
var _undo: Array[Dictionary] = []
var _redo: Array[Dictionary] = []
var _selection: Dictionary = {}
var _busy := false


func _ready() -> void:
	_isolate_user_dir()
	add_child(_stage)
	var request := OS.get_environment(FILES.SHOOT_ENV)
	if not request.is_empty():
		get_tree().quit(await SHOOTER.shoot_list(_stage, Protocol.as_dict(JSON.parse_string(request))))
		return
	_catalog = FILES.catalog()
	_crops = FILES.crops()
	_canvas.stage = _stage
	add_child(_canvas)
	_canvas.picked.connect(func(target: Dictionary) -> void: _command("select", target))
	_canvas.dropped.connect(_on_dropped)
	_canvas.key_pressed.connect(_on_key)
	_open_panel()
	var scenes := FILES.scenes()
	if scenes.is_empty():
		_panel.say("장면이 없습니다. 포토 폴더의 scenes 에 기록한 장면이 있어야 합니다.")
	else:
		_open_scene(Protocol.as_string(scenes.keys()[0]))


## 셰이더 캐시 폴더는 엔진이 켜질 때만 만들므로 같은 모양으로 만들어 둔다.
func _isolate_user_dir() -> void:
	var folders := _folders_under("user://shader_cache")
	ProjectSettings.set_setting("application/config/use_custom_user_dir", true)
	ProjectSettings.set_setting("application/config/custom_user_dir_name", USER_DIR)
	DirAccess.make_dir_recursive_absolute(OS.get_user_data_dir())
	for path: String in folders:
		DirAccess.make_dir_recursive_absolute(path)


func _folders_under(path: String) -> PackedStringArray:
	var out := PackedStringArray([path])
	for child: String in DirAccess.get_directories_at(path):
		out.append_array(_folders_under(path.path_join(child)))
	return out


func _open_panel() -> void:
	_panel = PANEL.new()
	add_child(_panel)
	_panel.build(FILES.scenes(), _catalog, _crops.keys())
	_panel.command.connect(_command)
	_panel.close_requested.connect(_on_close)
	_panel.window_input.connect(func(event: InputEvent) -> void:
		if event is InputEventKey and event.is_pressed() and not event.is_echo():
			_on_key(event as InputEventKey))
	get_tree().auto_accept_quit = false
	get_window().close_requested.connect(_on_close)
	var area := DisplayServer.screen_get_usable_rect(get_window().current_screen)
	var title_bar := get_window().get_size_with_decorations().y - get_window().size.y
	get_window().position = area.position + Vector2i(0, title_bar)
	_panel.size = Vector2i(PANEL_SIZE.x, mini(PANEL_SIZE.y, area.size.y - title_bar - 8))
	_panel.position = Vector2i(mini(area.position.x + get_window().size.x + 10, area.end.x - PANEL_SIZE.x),
		area.position.y + title_bar)
	_panel.show()


func _open_scene(scene: String, layout_name := "") -> void:
	_busy = true
	_scene = scene
	_doc = FILES.read(FILES.scene_path(scene))
	_panel.say("장면을 여는 중입니다.")
	await _stage.open(_doc)
	_busy = false
	_load_layout(layout_name)
	_panel.say("인물이나 사물을 눌러 고르고, 끌어서 옮깁니다.")


func _load_layout(layout_name: String) -> void:
	_layout_name = layout_name
	_layout = SHOOTER.layout_of(_scene, layout_name, _doc)
	_saved = _layout.duplicate(true)
	_undo = []
	_redo = []
	_selection = {}
	_apply()


func _apply() -> void:
	_stage.apply(_layout)
	_refresh()


func _refresh() -> void:
	var id := Protocol.as_string(_selection.get("id"))
	var row := _stage.windows().row(id)
	if row.is_empty() and _stage.entity(id).is_empty() and _stage.prop(id).is_empty():
		_selection = {}
	_canvas.selection = _selection
	var entity := {} if Protocol.as_bool(_selection.get("prop")) else _stage.entity(id)
	entity.merge(row)
	_panel.refresh({
		"scene": _scene, "layout_name": _layout_name, "layouts": FILES.layouts(_scene), "layout": _layout,
		"locale": _stage.locale, "dirty": _layout != _saved, "can_undo": not _undo.is_empty(),
		"can_redo": not _redo.is_empty(), "selection": _selection, "entity": entity,
		"facing": _stage.facing_of(_layout, id), "items": _items(), "row": row, "covered": _stage.covers_room(),
		"numbers": {} if _selection.is_empty() else _stage.windows().numbers(id, _layout),
	})


func _items() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var rows := _stage.windows().rows()
	if not rows.is_empty() and not _stage.windows().in_combat():
		out.append({"label": "내 캐릭터", "target": {"id": _stage.my_id(), "prop": false}})
	for value: Variant in rows:
		out.append({"label": _row_label(Protocol.as_dict(value)),
			"target": {"id": Protocol.as_string(Protocol.as_dict(value).get("id")), "prop": false}})
	if not rows.is_empty():
		return out
	for entity: Dictionary in _stage.entities():
		var name := Protocol.as_dict(entity.get(LAYOUT.SHOWN_NAME, entity.get("name")))
		out.append({"label": Protocol.as_string(name.get("ko")),
			"target": {"id": Protocol.as_string(entity.get("id")), "prop": false}})
	for value: Variant in _stage.props():
		var prop := Protocol.as_dict(value)
		out.append({"label": "장식: " + PROP_NAMES.of(Protocol.as_string(prop.get("sprite"))),
			"target": {"id": Protocol.as_string(prop.get("id")), "prop": true}})
	return out


static func _row_label(row: Dictionary) -> String:
	var label := Protocol.as_string(Protocol.as_dict(row.get("name")).get("ko"))
	if row.has("mode"):
		return "%s  %d" % [label, MarketRules.shown_price(row)]
	if Protocol.as_bool(row.get("is_equipped")):
		return label + " (입음)"
	return label if Items.stack_count(row) == 1 else "%s ×%d" % [label, Items.stack_count(row)]


## 배치를 바꾸고 되돌리기에 남긴다.
func _change(edit: Callable) -> void:
	var before := _layout.duplicate(true)
	edit.call()
	if _layout == before:
		return
	_undo.append(before)
	if _undo.size() > UNDO_LIMIT:
		_undo.pop_front()
	_redo = []
	_apply()


func _step(from: Array[Dictionary], to: Array[Dictionary]) -> void:
	if not from.is_empty():
		to.append(_layout)
		_layout = from.pop_back()
		_apply()


func _command(name: String, value: Variant) -> void:
	if _busy or not _stage.ready_scene and name != "scene":
		return
	var id := Protocol.as_string(_selection.get("id"))
	match name:
		"scene":
			_leave(func() -> void: _open_scene(Protocol.as_string(value)))
		"reload":
			_leave(func() -> void: _open_scene(_scene, _layout_name))
		"layout":
			_leave(func() -> void: _load_layout(Protocol.as_string(value)))
		"save":
			_save(Protocol.as_string(value))
		"remove_layout":
			if FILES.remove_layout(_scene, _layout_name):
				_panel.say("배치 '%s' 을 휴지통으로 옮겼습니다." % _layout_name)
				_load_layout("")
		"undo":
			_step(_undo, _redo)
		"redo":
			_step(_redo, _undo)
		"time":
			_change(func() -> void: _layout["time"] = value)
		"log":
			_change(func() -> void: Protocol.as_dict(_layout["view"])["log"] = value)
		"hide":
			_change(func() -> void: _toggle(Protocol.as_array(_layout["hide"]), Protocol.as_array(value)))
		"locale":
			_stage.set_locale(Protocol.as_string(value))
			_apply()
		"crop":
			var pair := Protocol.as_array(value)
			if Protocol.as_bool(pair[1]):
				_canvas.crops[pair[0]] = _crops[pair[0]]
			else:
				_canvas.crops.erase(pair[0])
		"pass_through":
			_canvas.pass_through = Protocol.as_bool(value)
		"select":
			_selection = Protocol.as_dict(value)
			_refresh()
		"add":
			_add(Protocol.as_dict(value))
		"shoot":
			_shoot()
		"open_shots":
			DirAccess.make_dir_recursive_absolute(FILES.shots_folder())
			OS.shell_open(FILES.shots_folder())
		_:
			if not id.is_empty():
				_edit_selection(name, value, id)


func _edit_selection(name: String, value: Variant, id: String) -> void:
	if name == "remove":
		_change(func() -> void:
			if Protocol.as_bool(_selection.get("prop")):
				LAYOUT.remove_prop(_layout, id)
			elif id != _stage.my_id() and _removable(id):
				LAYOUT.remove(_layout, id))
		return
	if name == "turn":
		_change(func() -> void: LAYOUT.prop_edit_of(_layout, id)["sprite"] = _turned(_stage.prop(id)))
		return
	var row := _stage.windows().row(id)
	match name:
		"number":
			var pair := Protocol.as_array(value)
			var market := Protocol.as_dict(Protocol.as_dict(_layout["view"]).get("market"))
			_change(func() -> void:
				if pair[0] == "price" and not row.has("mode"):
					market["price"] = pair[1]
				else:
					LAYOUT.edit_of(_layout, id)[pair[0]] = pair[1])
			return
		"species":
			var kind := Protocol.as_dict(value)
			_change(func() -> void: LAYOUT.edit_of(_layout, id).merge({"name": kind.get("name"), "sprite": kind.get("sprite"),
				"hp": kind.get("max_hp"), "max_hp": kind.get("max_hp")}, true))
			return
		"goods":
			_change(func() -> void: LAYOUT.edit_of(_layout, id)["item"] = value)
			return
		"pick":
			_change(func() -> void: Protocol.as_dict(Protocol.as_dict(_layout["view"])["market"])["pick"] = id)
			return
		"worn":
			_change(_wear.bind(row, Protocol.as_bool(value)))
			return
	var entity := _stage.entity(id)
	if entity.is_empty():
		return
	var look := Looks.normalize(entity.get("look"))
	var gear := Protocol.as_dict(entity.get("gear_look"))
	match name:
		"name":
			if value != Protocol.as_dict(entity.get(LAYOUT.SHOWN_NAME, entity.get("name"))):
				_change(func() -> void: LAYOUT.edit_of(_layout, id)["name"] = value)
		"popover":
			_change(func() -> void: Protocol.as_dict(_layout["view"])["select"] = id if Protocol.as_bool(value) else "")
		"facing", "sprite":
			_change(func() -> void: LAYOUT.edit_of(_layout, id)[name] = value)
		"look":
			var pair := Protocol.as_array(value)
			_change(func() -> void: LAYOUT.edit_of(_layout, id)["look"] = Looks.stepped(
				look, Protocol.as_string(pair[0]), Protocol.as_int(pair[1])))
		"wear":
			var pair := Protocol.as_array(value)
			_change(func() -> void: LAYOUT.edit_of(_layout, id).merge(FIGURE.dressed(
				_catalog, Protocol.as_string(pair[0]), Protocol.as_int(pair[1]), look, gear), true))


## 전투 참가자와 경매장 줄은 빼지 않는다
func _removable(id: String) -> bool:
	var row := _stage.windows().row(id)
	return row.is_empty() or row.has("is_equipped")


## 소지품을 입거나 벗는다. 같은 칸에 입고 있던 것은 벗고, 겉모습도 그 옷으로 바꾼다.
func _wear(item: Dictionary, on: bool) -> void:
	var slot := Protocol.as_string(item.get("equipment_slot"))
	for value: Variant in _stage.windows().rows():
		var other := Protocol.as_dict(value)
		if other.get("equipment_slot") == slot and Protocol.as_bool(other.get("is_equipped")):
			LAYOUT.edit_of(_layout, Protocol.as_string(other.get("id")))["is_equipped"] = false
	LAYOUT.edit_of(_layout, Protocol.as_string(item.get("id")))["is_equipped"] = on
	if not FIGURE.WEAR_KEYS.has(slot):
		return
	var index := 0
	var outfits := Protocol.as_array(Protocol.as_dict(_catalog.get("outfits")).get(slot))
	for i: int in outfits.size():
		if on and Protocol.as_dict(outfits[i]).get("name") == item.get("name"):
			index = i + 1
	var me := _stage.entity(_stage.my_id())
	LAYOUT.edit_of(_layout, _stage.my_id()).merge(FIGURE.dressed(_catalog, slot, index,
		Looks.normalize(me.get("look")), Protocol.as_dict(me.get("gear_look"))), true)


static func _toggle(list: Array, pair: Array) -> void:
	list.erase(pair[0])
	if Protocol.as_bool(pair[1]):
		list.append(pair[0])


## 그림이 있는 다음 방향의 장식 키
static func _turned(prop: Dictionary) -> String:
	var sprite := Protocol.as_string(prop.get("sprite"))
	var parts := KenneyArt.split_key(sprite)
	var key := Protocol.as_string(parts["key"])
	var dirs := "senw"
	for n: int in range(1, 4):
		var dir := dirs[(dirs.find(Protocol.as_string(parts["dir"])) + n) % 4]
		if KenneyArt.texture_of(Protocol.as_string(KenneyArt.prop_entry(key)["ref"]), dir) != null:
			return "%s_%s" % [key, dir]
	return sprite


## 사람이나 몬스터 위에 놓으면 자리를 맞바꾼다.
func _on_dropped(target: Dictionary, cell: Vector2i) -> void:
	var id := Protocol.as_string(target.get("id"))
	_change(func() -> void:
		if Protocol.as_bool(target.get("prop")):
			LAYOUT.prop_edit_of(_layout, id)["cell"] = [cell.x, cell.y]
			return
		var from: Variant = _stage.cell_of(id)
		if _stage.entity(id).get("kind") != ActionRules.KIND_OBJECT and from is Vector2i:
			var other := _stage.creature_at(cell)
			if not other.is_empty():
				LAYOUT.edit_of(_layout, other)["cell"] = [from.x, from.y]
		LAYOUT.edit_of(_layout, id)["cell"] = [cell.x, cell.y])


func _add(entry: Dictionary) -> void:
	var cell := _stage.free_cell()
	var at := [cell.x, cell.y]
	var added := Protocol.as_array(_layout["added"])
	if entry.get("kind") == ADD_LIST.KIND_PROP:
		var table := Protocol.as_array(Protocol.as_dict(_layout["props"])["added"])
		var prop_id := LAYOUT.new_id(table.map(_id_of), "prop")
		_selection = {"id": prop_id, "prop": true}
		var solid: bool = KenneyArt.prop_entry(Protocol.as_string(entry["sprite"]))["layer"] == KenneyArt.LAYER_OBJECT
		_change(func() -> void: table.append({"id": prop_id, "sprite": entry["sprite"], "cell": at, "blocks": solid}))
		return
	var entity := Protocol.as_dict(entry.get("entity")).duplicate(true)
	if entry.get("kind") == ActionRules.KIND_PLAYER:
		var look := Looks.random_look(RandomNumberGenerator.new(), Looks.CHOICE_KEYS)
		look.merge(Protocol.as_dict(_catalog.get("bare")), true)
		entity = {"kind": ActionRules.KIND_PLAYER, "name": {"ko": "새 사람", "en": "Newcomer"},
			"sprite": "default/player", "look": look, "gear_look": {}}
	var id := LAYOUT.new_id(added.map(_id_of), Protocol.as_string(entry.get("kind")))
	if entry.get("kind") == ADD_LIST.KIND_ITEM:
		entity[LAYOUT.VALUES.OWNED] = true
	entity["id"] = id
	entity["cell"] = at
	_selection = {"id": id, "prop": false}
	_change(func() -> void: added.append(entity))


static func _id_of(entry: Variant) -> Variant:
	return Protocol.as_dict(entry).get("id")


func _save(layout_name: String) -> bool:
	if layout_name.is_empty() or not layout_name.is_valid_filename():
		_panel.say("배치 이름을 적어 주세요. 파일 이름에 쓸 수 없는 글자(: / \\ ? * \" | % < >)는 뺍니다.")
		return false
	if not FILES.save_layout(_scene, layout_name, _layout):
		_panel.say("배치를 저장하지 못했습니다: %s" % FILES.layout_path(_scene, layout_name))
		return false
	_layout_name = layout_name
	_saved = _layout.duplicate(true)
	_refresh()
	_panel.say("배치 '%s' 을 저장했습니다." % layout_name)
	return true


## 저장하지 않은 배치가 있으면 묻고 나서 떠난다.
func _leave(then: Callable) -> void:
	if _layout == _saved:
		then.call()
		return
	var dialog := ConfirmationDialog.new()
	dialog.title = "저장하지 않은 배치"
	dialog.dialog_text = "고친 배치를 저장하지 않았습니다."
	dialog.ok_button_text = "저장하지 않고 넘어가기"
	dialog.cancel_button_text = "계속 고치기"
	_panel.add_child(dialog)
	dialog.confirmed.connect(then)
	dialog.canceled.connect(_refresh)
	dialog.visibility_changed.connect(func() -> void:
		if not dialog.visible:
			dialog.queue_free())
	dialog.popup_centered()


func _on_close() -> void:
	_leave(func() -> void: get_tree().quit())


func _on_key(key: InputEventKey) -> void:
	if key.keycode == KEY_F12:
		_command("shoot", null)
	elif key.ctrl_pressed and key.keycode == KEY_S:
		_command("save", _layout_name)
	elif _panel.is_typing() and _panel.has_focus():
		return
	elif key.ctrl_pressed and key.keycode == KEY_Z:
		_command("undo", null)
	elif key.ctrl_pressed and key.keycode == KEY_Y:
		_command("redo", null)
	elif key.keycode == KEY_DELETE:
		_command("remove", null)


func _shoot() -> void:
	_busy = true
	var before := _stage.locale
	var stamp := Time.get_datetime_string_from_system().replace("T", "-").replace(":", "")
	var stem := "-".join([_scene, _layout_name, stamp] if not _layout_name.is_empty() else [_scene, stamp])
	_canvas.visible = false
	var failed := await SHOOTER.shoot(_stage, FILES.shots_folder(), stem, _layout, LOCALES)
	_canvas.visible = true
	_stage.set_locale(before)
	_busy = false
	_apply()
	_panel.say("그림을 저장하지 못했습니다: %s" % ", ".join(failed) if not failed.is_empty()
		else "그림 두 장을 저장했습니다: %s-ko.png, %s-en.png" % [stem, stem])
