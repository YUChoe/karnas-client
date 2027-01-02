class_name InventoryScreen
extends Control

## 소지품 모달(item 114). 탐험 화면 가운데 영역(MainArea) 위에 대화 모달처럼 막을 덮고
## 돌 판 창을 띄운다. HUD·로그·말하기 줄은 가리지 않아 창이 열려 있어도 로그와 채팅이
## 흐른다. 머리줄 [인벤토리]·`I` 로 열고 닫으며 `Esc`·[닫기] 로도 닫는다(`InventoryEntry`).
##
## 왼쪽은 몸 모양 장착 판(`EquipmentPanel`), 가운데는 아이콘 칸 격자, 오른쪽은 고른
## 아이템의 정보 창(`ItemCard`)과 행동이다. 같은 칸에 장착한 것이 있으면 그 정보 창을 나란히 두고 차이를 적는다.
## 장착한 것은 격자에 두지 않고 판에서 고른다.
##
## 같은 `template_id` 아이템을 묶어 수량과 함께 보인다. 서버는 묶지 않고 개별
## 엔티티로 보내므로 묶음은 표시 규칙이다. 액션의 `target` 은 언제나 개별 uuid 다.
##
## 순서 번호로 아이템을 지정하지 않는다. 100번대 번호 체계는 사라졌다.
##
## 컨테이너가 열리면 왼쪽에 컨테이너, 오른쪽에 내 소지품 열을 둔다. 장착 판은
## 그동안 숨긴다. 1280 폭에 네 열을 두면 소지품 격자가 좁아진다. 닫으면 되돌린다.

## 열리거나 닫혔다. 탐험 화면이 뒤 화면의 키 입력을 막고 푼다
signal open_changed(open: bool)
signal action_requested(verb: String, target_id: String, params: Dictionary)
signal notice_requested(key: String, params: Dictionary)

const FILTER_ALL := "all"
## 소지품 격자 칸 한 변
const GRID_EDGE := 44
## 정보 창 하나의 너비와, 정보 창을 하나 또는 둘 두는 오른쪽 열의 너비. 상자를 열면 하나만 둔다
const CARD_WIDTH := 228.0
const DETAIL_ONE := 236.0
const DETAIL_TWO := 472.0

@onready var _title: Label = %InventoryTitle
@onready var _weight: Label = %WeightLabel
@onready var _silver: Label = %SilverLabel
@onready var _close: Button = %InventoryClose
@onready var _unequip_all: Button = %UnequipAllButton
@onready var _filters: HFlowContainer = %FilterButtons
@onready var _grid: HFlowContainer = %ItemGrid
@onready var _empty: Label = %ItemsEmpty
@onready var _detail: Control = %Detail
@onready var _cards: HBoxContainer = %DetailCards
@onready var _verbs: HFlowContainer = %DetailVerbs
@onready var _quantity_row: HBoxContainer = %QuantityRow
@onready var _quantity_label: Label = %QuantityLabel
@onready var _quantity: SpinBox = %QuantitySpin
@onready var _give_row: HBoxContainer = %GiveRow
@onready var _give_label: Label = %GiveLabel
@onready var _give_target: OptionButton = %GiveTarget
@onready var _equipment: EquipmentPanel = %EquipmentPanel
@onready var _container: ContainerPanel = %ContainerPanel
@onready var _equipment_column: Control = %EquipmentColumn

var _state: GameStateStore = null
var _translator: TranslatorService = null

var _filter := FILTER_ALL
## 필터 → 버튼
var _filter_buttons: Dictionary = {}
var _selected_id := ""
## 항목 인덱스 → 플레이어 uuid
var _give_ids: Array[String] = []


func _ready() -> void:
	visible = false
	add_to_group(MainArea.OVERLAY_GROUP)
	_close.pressed.connect(close)
	var clock := Timer.new()
	clock.autostart = true  # 1초마다
	clock.timeout.connect(_on_clock)
	add_child(clock)
	# design.md 의 대상 없는 액션 표에 있다. 장착 중인 것이 있을 때만 보인다
	_unequip_all.pressed.connect(
		func() -> void: action_requested.emit("unequip_all", "", {}))


func bind(state: GameStateStore, translator: TranslatorService) -> void:
	_state = state
	_translator = translator

	_state.inventory_changed.connect(_refresh)
	_state.player_changed.connect(_refresh_header)
	# 외형을 바꾸면 장비 판 초상도 바뀐다
	_state.player_changed.connect(_refresh_figure)
	_state.entities_changed.connect(_refresh_give_targets)
	_state.container_contents_received.connect(_on_container_contents)
	_translator.locale_changed.connect(_on_locale_changed)

	for filter: String in _filter_names():
		var button := Button.new()
		button.toggle_mode = true
		button.button_pressed = filter == FILTER_ALL
		button.pressed.connect(_on_filter_pressed.bind(filter))
		_filters.add_child(button)
		_filter_buttons[filter] = button

	_equipment.bind(_translator)
	_equipment.slot_selected.connect(_select_item)
	_container.bind(_translator)
	_container.take_requested.connect(_on_take_requested)
	_container.closed.connect(_on_container_closed)

	apply_texts()
	_refresh()


func apply_texts() -> void:
	if _translator == null:
		return
	_title.text = _translator.t("ui.inventory.title").to_upper()
	_close.text = _translator.t("ui.inventory.close")
	_unequip_all.text = _translator.t("ui.verb.unequip_all")
	_empty.text = _translator.t("ui.inventory.empty")
	_quantity_label.text = _translator.t("ui.quantity.label")
	_give_label.text = _translator.t("ui.give.target")

	for filter: String in _filter_names():
		var button: Button = _filter_buttons[filter]
		button.text = _translator.t("ui.filter.%s" % filter)

	_equipment.apply_texts()
	_container.apply_texts()
	_refresh()


func is_open() -> bool:
	return visible


## 열 때 최신 상태를 요청한다. 이미 열려 있으면 그대로 둔다.
func open() -> void:
	if visible:
		return
	visible = true
	open_changed.emit(true)
	action_requested.emit("request_inventory", "", {})


## 닫는다. 열어 둔 컨테이너도 함께 닫는다.
func close() -> void:
	if not visible:
		return
	if _container.is_open():
		_container.close()
		_apply_layout()
	visible = false
	open_changed.emit(false)


func toggle() -> void:
	if visible:
		close()
	else:
		open()


## Esc. 열려 있으면 닫는다.
func handle_escape() -> bool:
	if not visible:
		return false
	close()
	return true


## `I` 로 열고 닫는다. 탐험 화면이 떠 있고 문자 입력 중이 아닐 때만 받는다. 열려 있는
## 동안 숫자키와 위아래 방향키는 창 뒤 대화 모달의 선택지로 넘기지 않는다.
func _unhandled_key_input(event: InputEvent) -> void:
	var host := get_parent_control()
	if host == null or not host.is_visible_in_tree() or KeyBindings.is_typing(get_viewport()):
		return
	if event.is_action_pressed(KeyBindings.TOGGLE_INVENTORY):
		toggle()
	elif not visible or (KeyBindings.choice_number(event) == 0
			and not event.is_action("ui_up") and not event.is_action("ui_down")):
		return
	get_viewport().set_input_as_handled()


func _filter_names() -> Array[String]:
	var names: Array[String] = [FILTER_ALL]
	names.append_array(Items.CATEGORIES)
	return names


func _refresh() -> void:
	if _state == null or _translator == null:
		return
	_refresh_header()
	_refresh_items()
	_equipment.set_equipped(_state.equipped,
		Protocol.as_array(_state.inventory.get("items")))
	_refresh_figure()
	_unequip_all.visible = not _state.equipped.is_empty()
	_refresh_detail()


func _refresh_figure() -> void:
	if _state != null:
		_equipment.set_figure(LookLayers.self_figure(_state.player))


func _refresh_header() -> void:
	if _state == null or _translator == null:
		return

	_weight.text = _translator.t("ui.inventory.weight", {
		"current": _state.inventory.get("total_weight", 0.0),
		"max": _state.inventory.get("max_weight", 0.0),
	})
	# 짐 단계(서버 8 `player_state.carry_stage`). 옛 서버는 단계가 없어 무게만 보인다
	var stage_key := CarryLoad.stage_key(_state.player)
	_weight.tooltip_text = ""
	if not stage_key.is_empty():
		_weight.text = _translator.t("ui.inventory.weight_stage", {
			"weight": _weight.text, "stage": _translator.t(stage_key)})
		_weight.tooltip_text = _translator.t(stage_key + ".hint")
		_weight.mouse_filter = Control.MOUSE_FILTER_PASS
	_silver.text = _translator.t("ui.inventory.silver", {"silver": _state.silver()})


func _refresh_items() -> void:
	for child: Node in _grid.get_children():
		child.queue_free()

	var groups := Items.group(_carried_items())
	var shown := 0

	for entry: Dictionary in groups:
		var item: Dictionary = Protocol.as_dict(entry.get("item"))
		if _filter != FILTER_ALL and Items.category_of(item) != _filter:
			continue
		shown += 1
		_grid.add_child(_item_cell(entry))

	_empty.visible = shown == 0
	_equipment.set_selected(_selected_id)


## 장착하지 않은 소지품. 장착한 것은 판에 있다.
func _carried_items() -> Array:
	var items: Array = []
	for value: Variant in Protocol.as_array(_state.inventory.get("items")):
		if not Protocol.as_bool(Protocol.as_dict(value).get("is_equipped")):
			items.append(value)
	return items


func _item_cell(entry: Dictionary) -> Button:
	var item: Dictionary = Protocol.as_dict(entry.get("item"))
	var count := Protocol.as_int(entry.get("count"), 1)
	var button := ItemCell.make(Vector2(GRID_EDGE, GRID_EDGE))
	ItemCell.fill(button, item, _translator)
	ItemCell.add_count(button, count)
	button.tooltip_text = ItemCell.tooltip(item, count, float(entry.get("weight", 0.0)), _translator)
	var item_id := Protocol.as_string(item.get("id"))
	button.set_meta("pad_key", InventoryPad.ITEM + item_id)
	button.set_meta("pad_focus_only", true)
	button.set_pressed_no_signal(item_id == _selected_id)
	button.pressed.connect(_select_item.bind(item_id))
	return button


func _select_item(item_id: String) -> void:
	_selected_id = item_id
	_refresh_items()
	_refresh_detail()


func _selected_item() -> Dictionary:
	for value: Variant in Protocol.as_array(_state.inventory.get("items")):
		var item: Dictionary = Protocol.as_dict(value)
		if Protocol.as_string(item.get("id")) == _selected_id:
			return item
	return {}


func _refresh_detail() -> void:
	for child: Node in _verbs.get_children():
		child.queue_free()

	var item := _selected_item()
	if item.is_empty():
		_selected_id = ""
		MarketView.clear(_cards)
		_quantity_row.visible = false
		_give_row.visible = false
		return

	_refresh_cards()

	var verbs := ActionRules.for_inventory_item(item, _action_context())
	if _container.is_open() and ActionRules.can_part_with(item):
		verbs.append("put")

	for verb: String in verbs:
		var button := Button.new()
		button.text = _translator.t(TorchRules.verb_key(item, verb))
		button.set_meta("pad_key", InventoryPad.VERB + verb)
		button.set_meta("pad_no_auto", verb == ActionRules.DROP)
		button.pressed.connect(_on_verb_pressed.bind(verb))
		_verbs.add_child(button)

	# 수량은 `stack_count` 가 1을 넘을 때만 의미가 있다. 현재는 화폐뿐이다
	var stack := Items.stack_count(item)
	_quantity_row.visible = Items.supports_quantity(item)
	if _quantity_row.visible:
		_quantity.min_value = 1
		_quantity.max_value = stack
		_quantity.value = mini(int(_quantity.value), stack)
		if _quantity.value < 1:
			_quantity.value = 1

	_give_row.visible = verbs.has("give")
	if _give_row.visible:
		_refresh_give_targets()


## 켜 둔 횃불은 남은 시간이 줄어든다
func _on_clock() -> void:
	if visible and TorchRules.is_light(_selected_item()):
		_refresh_cards()


func _refresh_cards() -> void:
	ItemCards.fill(_cards, _selected_item(), _state, _translator, CARD_WIDTH, not _container.is_open())


func _action_context() -> Dictionary:
	return {"has_other_players": not _room_players().is_empty()}


func _room_players() -> Dictionary:
	var my_id := Protocol.as_string(_state.player.get("id"))
	var players: Dictionary = {}
	for entity_id: Variant in _state.entities:
		var entity: Dictionary = Protocol.as_dict(_state.entities[entity_id])
		if Protocol.as_string(entity.get("kind")) != ActionRules.KIND_PLAYER:
			continue
		var id := Protocol.as_string(entity.get("id"))
		if id.is_empty() or id == my_id:
			continue
		players[id] = _translator.pick(entity.get("name"))
	return players



func _refresh_give_targets() -> void:
	if _translator == null:
		return
	var players := _room_players()

	_give_target.clear()
	_give_ids.clear()
	for id: Variant in players:
		_give_target.add_item(Protocol.as_string(players[id]))
		_give_ids.append(Protocol.as_string(id))

	if _give_ids.is_empty():
		_give_target.add_item(_translator.t("ui.give.no_target"))
		_give_target.disabled = true
	else:
		_give_target.disabled = false


func _on_verb_pressed(verb: String) -> void:
	var item := _selected_item()
	if item.is_empty():
		return

	# 요구사항이 정한 셋에 `give` 를 더한다. 계약의 `give` params 에 quantity 가
	# 있고 스택 아이템을 나눠 건넬 수 있어야 한다.
	var params: Dictionary = {}
	if _quantity_row.visible and verb in ["drop", "put", "give"]:
		params["quantity"] = int(_quantity.value)

	if verb == "give":
		if _give_ids.is_empty():
			notice_requested.emit("ui.give.no_target", {})
			return
		var index := maxi(0, _give_target.selected)
		params["to"] = _give_ids[index]

	if verb == "put" or verb == "take_from":
		params["container"] = _container.container_id()

	action_requested.emit(verb, _selected_id, params)


func _on_take_requested(item_id: String) -> void:
	action_requested.emit("take_from", item_id,
		{"container": _container.container_id()})


func _on_container_contents(container_id: String, items: Array) -> void:
	var entity: Dictionary = Protocol.as_dict(_state.entities.get(container_id))
	_container.show_contents(container_id, items, entity.get("name"))
	_apply_layout()
	_refresh_detail()


func _on_container_closed() -> void:
	_apply_layout()
	_refresh_detail()


## 컨테이너가 열려 있는 동안만 장착 칸을 숨긴다
func _apply_layout() -> void:
	_equipment_column.visible = not _container.is_open()
	_detail.custom_minimum_size.x = DETAIL_ONE if _container.is_open() else DETAIL_TWO


func _on_filter_pressed(filter: String) -> void:
	_filter = filter
	for name: String in _filter_names():
		var button: Button = _filter_buttons[name]
		button.button_pressed = name == filter
	_refresh_items()


func _on_locale_changed(_locale: String) -> void:
	apply_texts()


# 게임패드(`InventoryPad`)가 쓰는 것 --------------------------------------------

func translator() -> TranslatorService:
	return _translator


func selected_id() -> String:
	return _selected_id


func container_open() -> bool:
	return _container.is_open()


func equipped_id(slot: String) -> String:
	return Protocol.as_string(_state.equipped.get(slot)) if _state != null else ""


func close_button() -> Button:
	return _close


## 지금 그려진 동작 버튼(지울 것은 뺀다).
func verb_buttons() -> Array[Button]:
	var out: Array[Button] = []
	for child: Node in _verbs.get_children():
		if child is Button and not child.is_queued_for_deletion():
			out.append(child as Button)
	return out


## X. 장착할 수 있으면 장착, 장착한 것이면 벗기. 동작 버튼과 같은 길로 보낸다.
func pad_toggle_equip(item_id: String) -> void:
	_selected_id = item_id
	var item := _selected_item()
	if item.is_empty():
		return
	var verbs := ActionRules.for_inventory_item(item, _action_context())
	for verb: String in [ActionRules.UNEQUIP, ActionRules.EQUIP]:
		if verbs.has(verb):
			_on_verb_pressed(verb)
			return


## Y. 열린 상자의 것을 모두 꺼낸다. 줄마다 [꺼내기]를 누른 것과 같다.
func pad_take_all() -> void:
	for item_id: String in _container.item_ids():
		_on_take_requested(item_id)


func pad_next_filter(step: int) -> void:
	var names := _filter_names()
	_on_filter_pressed(names[posmod(names.find(_filter) + step, names.size())])
