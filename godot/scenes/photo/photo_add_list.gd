extends VBoxContainer

## 넣을 수 있는 것의 목록. 게임에 있는 사람·몬스터·NPC·물건·장식만 보인다. 두 번 누르거나 단추로 넣는다.

const PROP_NAMES := preload("res://scripts/photo/photo_prop_names.gd")
const KIND_PROP := "prop"
## 방이 아니라 내 소지품에 넣는 물건
const KIND_ITEM := "item"
const KINDS := {
	ActionRules.KIND_PLAYER: "사람", ActionRules.KIND_MONSTER: "몬스터·NPC", ActionRules.KIND_OBJECT: "방에 놓인 물건", KIND_PROP: "장식",
	KIND_ITEM: "내 소지품",
}
const ICON := Vector2i(40, 40)

## {kind, entity} 또는 {kind: "prop", sprite}
signal chosen(entry: Dictionary)

var _catalog: Dictionary = {}
var _kind := OptionButton.new()
var _search := LineEdit.new()
var _list := ItemList.new()


func build(catalog: Dictionary) -> void:
	_catalog = catalog
	for kind: String in KINDS:
		_kind.add_item(Protocol.as_string(KINDS[kind]))
		_kind.set_item_metadata(_kind.item_count - 1, kind)
	_kind.select(1)
	_kind.item_selected.connect(func(_i: int) -> void: _refill())
	add_child(_kind)
	_search.placeholder_text = "이름으로 찾기"
	_search.text_changed.connect(func(_text: String) -> void: _refill())
	add_child(_search)
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.fixed_icon_size = ICON
	_list.item_activated.connect(func(_i: int) -> void: _emit_chosen())
	add_child(_list)
	var button := Button.new()
	button.text = "고른 것 넣기"
	button.pressed.connect(_emit_chosen)
	add_child(button)
	_refill()


func _emit_chosen() -> void:
	for index: int in _list.get_selected_items():
		chosen.emit(_list.get_item_metadata(index))


func _refill() -> void:
	_list.clear()
	var kind := Protocol.as_string(_kind.get_selected_metadata())
	match kind:
		ActionRules.KIND_PLAYER:
			_add("새 사람", null, {"kind": kind})
		KIND_PROP:
			for sprite: String in KenneyArt.PROPS:
				var entry := KenneyArt.prop_entry(sprite)
				var texture := KenneyArt.texture_of(Protocol.as_string(entry["ref"]), Protocol.as_string(entry["dir"]))
				if texture != null:
					_add(PROP_NAMES.of(sprite), texture, {"kind": kind, "sprite": sprite})
		_:
			var key := Protocol.as_string({ActionRules.KIND_MONSTER: "monsters", KIND_ITEM: "items"}.get(kind), "objects")
			for value: Variant in Protocol.as_array(_catalog.get(key)):
				var entity := Protocol.as_dict(value)
				var name := Protocol.as_dict(entity.get("name"))
				_add("%s (%s)" % [name.get("ko"), name.get("en")], _icon_of(entity), {"kind": kind, "entity": entity})


func _add(label: String, icon: Texture2D, entry: Dictionary) -> void:
	if _search.text.is_empty() or label.containsn(_search.text):
		var index := _list.add_item(label, icon)
		_list.set_item_metadata(index, entry)


static func _icon_of(entity: Dictionary) -> Texture2D:
	if entity.get("kind") == ActionRules.KIND_OBJECT:
		return IconSheet.texture_of(ItemIcons.number_of_item(entity))
	var sheet := EntitySprites.texture_of(EntitySprites.resolve(entity))
	if sheet == null:
		return null
	var icon := AtlasTexture.new()
	icon.atlas = sheet
	icon.region = NpcSheet.region_of(Look3DBaker.ROOM, Look3DStudio.SOUTH_WEST, 0)
	return icon
