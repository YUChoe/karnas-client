extends RefCounted

## 배치 파일의 내용과, 그것을 기록한 방에 합치는 규칙. 화면과 파일을 모른다.
##
##   time      "" 이면 기록대로, "day", "night"
##   hide      숨길 화면 요소(`HIDE_*`)
##   view      {log: 기록 탭, select: 고른 대상, moment: 차례 알림이 뜬 순간, market: {tab, pick, mode, price}}
##   edit      엔티티 id → {cell, facing, name: {ko, en}, look, gear_look, sprite}. 창의 값은 `photo_values.gd`
##   removed   뺀 엔티티 id
##   added     더한 엔티티(목록의 엔티티에 id 를 붙인 것)
##   props     {edit: 장식 id → {cell, sprite}, removed: [], added: [{id, sprite, cell, blocks}]}

const VALUES := preload("res://scripts/photo/photo_values.gd")
const FORMAT := 1
const HIDE_HUD := "hud"
const HIDE_MAP := "map"
const HIDE_LOG := "log"
const HIDE_NAMES := "names"
const HIDE_BUTTONS := "buttons"
const HIDE_LIST := "list"
const HIDES: Array[String] = [HIDE_HUD, HIDE_MAP, HIDE_LIST, HIDE_LOG, HIDE_NAMES, HIDE_BUTTONS]
## 이름표를 숨겨도 조작 창에는 보일 원래 이름을 담는 칸
const SHOWN_NAME := "photo_name"


static func empty(scene: String, view: Dictionary) -> Dictionary:
	return complete({"scene": scene, "view": view})


## 빠진 칸을 채운다. 파일에서 읽은 것도 이 함수를 거친다.
static func complete(doc: Dictionary) -> Dictionary:
	var out := doc.duplicate(true)
	var blank := {"format": FORMAT, "scene": "", "time": "", "hide": [], "view": {}, "edit": {}, "removed": [],
		"added": [], "props": {}}
	out.merge(blank)
	Protocol.as_dict(out["props"]).merge({"edit": {}, "removed": [], "added": []})
	return out


## 엔티티 하나의 고친 값(없으면 만들어 붙인다). 이 사전을 바꾸면 배치가 바뀐다.
static func edit_of(layout: Dictionary, id: String) -> Dictionary:
	return _slot(Protocol.as_dict(layout["edit"]), id)


static func prop_edit_of(layout: Dictionary, id: String) -> Dictionary:
	return _slot(Protocol.as_dict(Protocol.as_dict(layout["props"])["edit"]), id)


static func _slot(table: Dictionary, id: String) -> Dictionary:
	if not table.has(id):
		table[id] = {}
	return table[id]


## 같은 이름으로 여러 번 더해도 겹치지 않는 id
static func new_id(used: Array, base: String) -> String:
	var n := 1
	while used.has("added/%s/%d" % [base, n]):
		n += 1
	return "added/%s/%d" % [base, n]


## 빼기. 더한 것이면 더한 목록에서 지운다.
static func remove(layout: Dictionary, id: String) -> void:
	_remove(layout, Protocol.as_dict(layout["edit"]), id)


static func remove_prop(layout: Dictionary, id: String) -> void:
	var props := Protocol.as_dict(layout["props"])
	_remove(props, Protocol.as_dict(props["edit"]), id)


static func _remove(table: Dictionary, edits: Dictionary, id: String) -> void:
	edits.erase(id)
	var added := Protocol.as_array(table["added"])
	for entry: Variant in added:
		if Protocol.as_dict(entry).get("id") == id:
			added.erase(entry)
			return
	Protocol.as_array(table["removed"]).append(id)


## base(`room_info`)에 배치를 합친 `room_info`. my_id 는 내 캐릭터다(엔티티 목록에 없고 `self_cell` 만 있다).
static func room_info(base: Dictionary, layout: Dictionary, my_id: String) -> Dictionary:
	var out := base.duplicate(true)
	var edits := Protocol.as_dict(layout["edit"])
	if not Protocol.as_string(layout["time"]).is_empty():
		out["time_of_day"] = layout["time"]
	if Protocol.as_dict(edits.get(my_id)).has("cell"):
		out["self_cell"] = Protocol.as_dict(edits[my_id])["cell"]

	var hide_names := Protocol.as_array(layout["hide"]).has(HIDE_NAMES)
	var entities: Array = []
	for value: Variant in Protocol.as_array(out.get("entities")) + Protocol.as_array(layout["added"]).duplicate(true):
		var entity := Protocol.as_dict(value)
		if entity.has(VALUES.OWNED):
			continue
		if Protocol.as_array(layout["removed"]).has(entity.get("id")):
			continue
		var edit := Protocol.as_dict(edits.get(entity.get("id")))
		for key: String in ["cell", "name", "look", "gear_look", "sprite"]:
			if edit.has(key):
				entity[key] = Protocol.as_dict(edit[key]).duplicate() if edit[key] is Dictionary else edit[key]
		if edit.has("name"):
			entity["display_name"] = entity["name"]
		if edit.has("sprite") or edit.has("cell"):
			# 자세는 그 NPC 의 그림과 앉은 가구에 맞춘 것이다
			entity.erase("pose")
			entity.erase("seat")
		if hide_names and entity.get("kind") != ActionRules.KIND_OBJECT:
			_blank_name(entity)
		entities.append(entity)
	out["entities"] = entities

	var room := Protocol.as_dict(out.get("room"))
	if room.get("layout") is Dictionary:
		_merge_props(room["layout"], Protocol.as_dict(layout["props"]))
	return out


## player(`player_state.player`)에 내 캐릭터의 고친 값을 합친 것
static func player(base: Dictionary, layout: Dictionary, locale: String) -> Dictionary:
	var out := base.duplicate(true)
	var edit := Protocol.as_dict(Protocol.as_dict(layout["edit"]).get(base.get("id")))
	for key: String in VALUES.VITALS + ["cell", "look", "gear_look", "silver"]:
		if edit.has(key):
			out[key] = edit[key]
	if edit.has("name"):
		out["display_name"] = Protocol.as_dict(edit["name"]).get(locale)
	if Protocol.as_array(layout["hide"]).has(HIDE_NAMES):
		out[SHOWN_NAME] = Protocol.as_dict(edit.get("name", {"ko": out.get("display_name"), "en": out.get("display_name")}))
		out["display_name"] = ""
		out.erase("appearance")
	return out


static func _blank_name(entity: Dictionary) -> void:
	entity[SHOWN_NAME] = entity.get("name")
	entity["name"] = {"ko": "", "en": ""}
	entity.erase("pack_id")
	entity.erase("appearance")


## 장식을 합친다. 여러 칸을 덮는 장식은 그 밑의 막힌 칸도 함께 옮긴다.
static func _merge_props(room_layout: Dictionary, changes: Dictionary) -> void:
	var blocked := Protocol.as_array(room_layout.get("blocked"))
	var props: Array = []
	var edits := Protocol.as_dict(changes["edit"])
	for value: Variant in Protocol.as_array(room_layout.get("props")):
		var prop := Protocol.as_dict(value)
		var id: Variant = prop.get("id")
		var gone := Protocol.as_array(changes["removed"]).has(id)
		if gone or edits.has(id):
			for cell: Array in _covered(prop):
				blocked.erase(cell)
		if gone:
			continue
		if edits.has(id):
			prop.merge(Protocol.as_dict(edits[id]), true)
			blocked.append_array(_covered(prop))
		props.append(prop)
	for value: Variant in Protocol.as_array(changes["added"]):
		var prop := Protocol.as_dict(value).duplicate(true)
		prop.merge(Protocol.as_dict(edits.get(prop.get("id"))), true)
		blocked.append_array(_covered(prop))
		props.append(prop)
	room_layout["props"] = props
	room_layout["blocked"] = blocked


## 여러 칸을 덮는 장식의 가운데 밖 칸들. 값은 서버 JSON 과 같은 `[x, y]` 실수 배열이다
static func _covered(prop: Dictionary) -> Array[Array]:
	var out: Array[Array] = []
	var cell: Variant = IsoGrid.parse_cell(prop.get("cell"))
	if cell is Vector2i:
		var footprint := PropScales.footprint_of(Protocol.as_string(prop.get("sprite")), cell)
		for at: Vector2i in footprint:
			if at != cell:
				out.append([float(at.x), float(at.y)])
	return out
