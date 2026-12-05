class_name EquipmentPanel
extends VBoxContainer

## 장착 칸(paperdoll, item 114).
##
## 서버는 빈 슬롯을 담지 않는다. 몸 부위 12종은 `Paperdoll.CELLS` 의 고정 자리에 늘 칸이
## 있고, 비어 있으면 부위 이름을 흐리게 적는다. 판에 자리가 없는 슬롯(레거시 `weapon`,
## `armor`, `accessory`, `RING`)에 장착된 것은 판 아래 줄에 덧붙인다. 칸을 누르면 그
## 아이템을 고른다. 고른 아이템의 행동(벗기 등)은 소지품 모달의 상세 칸에 뜬다.

signal slot_selected(item_id: String)

## 판 아래 줄 칸 한 변
const EXTRA_EDGE := 40

@onready var _title: Label = %EquipmentTitle
@onready var _board: Control = %EquipmentBoard
@onready var _extras: HFlowContainer = %EquipmentExtras

var _translator: TranslatorService = null
var _equipped: Dictionary = {}
## uuid → 아이템
var _items_by_id: Dictionary = {}
var _selected_id := ""
## 슬롯 → 칸 버튼. 테스트와 선택 표시가 쓴다
var _cells: Dictionary = {}


func _ready() -> void:
	_board.custom_minimum_size = Paperdoll.BOARD


func bind(translator: TranslatorService) -> void:
	_translator = translator
	apply_texts()


func apply_texts() -> void:
	if _translator == null:
		return
	_title.text = _translator.t("ui.equipment.title")
	_rebuild()


func set_equipped(equipped: Dictionary, items: Array) -> void:
	_equipped = equipped
	_items_by_id = {}
	for value: Variant in items:
		var item: Dictionary = Protocol.as_dict(value)
		var id := Protocol.as_string(item.get("id"))
		if not id.is_empty():
			_items_by_id[id] = item
	_rebuild()


## 고른 아이템의 칸에 금빛 테두리를 두른다.
func set_selected(item_id: String) -> void:
	_selected_id = item_id
	for slot: Variant in _cells:
		var button: Button = _cells[slot]
		button.set_pressed_no_signal(not item_id.is_empty()
			and Protocol.as_string(_equipped.get(slot)) == item_id)


## 슬롯의 칸. 없으면 null.
func cell(slot: String) -> Button:
	if not _cells.has(slot):
		return null
	var button: Button = _cells[slot]
	return button


func _rebuild() -> void:
	for child: Node in _board.get_children() + _extras.get_children():
		child.queue_free()
	_cells.clear()
	if _translator == null:
		return

	for slot: String in Items.SLOTS:
		var rect := Paperdoll.cell_of(slot)
		var button := _cell(slot, rect.size)
		button.position = rect.position
		_board.add_child(button)

	var extras := Paperdoll.extras(_equipped)
	_extras.visible = not extras.is_empty()
	for slot: String in extras:
		_extras.add_child(_cell(slot, Vector2(EXTRA_EDGE, EXTRA_EDGE)))
	set_selected(_selected_id)


func _cell(slot: String, edge: Vector2) -> Button:
	var button := ItemCell.make(edge)
	_cells[slot] = button
	var item_id := Protocol.as_string(_equipped.get(slot))
	var item := Protocol.as_dict(_items_by_id.get(item_id))
	if item_id.is_empty() or item.is_empty():
		button.tooltip_text = _slot_name(slot)
		button.add_child(ItemCell.caption(_slot_name(slot)))
		button.toggle_mode = false
		return button

	ItemCell.fill(button, item, _translator)
	button.tooltip_text = "%s\n%s" % [_slot_name(slot),
		ItemCell.tooltip(item, 1, float(item.get("weight", 0.0)), _translator)]
	button.pressed.connect(_on_slot_pressed.bind(item_id))
	return button


## 목록 밖의 슬롯은 번역 키가 없으므로 원래 이름을 그대로 보인다
func _slot_name(slot: String) -> String:
	var key := "ui.slot.%s" % slot
	return _translator.t(key) if _translator.has_key(key) else slot


func _on_slot_pressed(item_id: String) -> void:
	slot_selected.emit(item_id)
