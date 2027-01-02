class_name StatusCosmetics
extends VBoxContainer

## 상태 창의 치장 자리(서버 wallet R5, R8.4). 가진 치장을 입고, 벗고, 바꾼다.
##
## 자리(이름 색, 칭호, 입장·퇴장 문구, 색조)마다 [없음] 과 가진 치장이 단추로 서고 지금 것이 눌려 있다.
## 사고파는 곳은 경매장이라 값과 가지지 않은 치장은 보이지 않는다. 유료 교체는 비용과 환산값을 보이고
## 확인받은 뒤 보낸다. 서버가 `COST_CHANGED` 로 비용을 고치면 새 비용으로 다시 확인받는다.
## 서버가 치장 상태를 보내지 않으면(기능 꺼짐) 통째로 숨긴다.

signal action_requested(verb: String, target_id: String, params: Dictionary)

const VERB_EQUIP := "skin_equip"
const KEY := "skin:"
const LABEL_WIDTH := 150.0
const DIM := Color("a89c86")

var _state: GameStateStore = null
var _translator: TranslatorService = null
var _config: ClientConfig = null
## 보냈거나 확인을 기다리는 장착 params. `COST_CHANGED` 면 새 비용으로 다시 묻는다
var _pending: Dictionary = {}

var _title := Label.new()
var _rows := VBoxContainer.new()
## 자리 → 줄의 이름표, 고르기 단추 칸, 아래 글. 줄바꿈 칸은 한 번 놓인 뒤에야 높이를 알아서, 줄을 새로 만들면
## 아래 글과 겹친다. 줄은 두고 단추만 바꾼다
var _labels: Dictionary[String, Label] = {}
var _choices: Dictionary[String, HFlowContainer] = {}
var _notes: Dictionary[String, Label] = {}
var _hide := CheckBox.new()
var _confirm := ConfirmationDialog.new()


func _ready() -> void:
	_hide.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_hide.set_meta("pad_key", "skin_hide")
	for node: Node in [_title, _rows, _hide, _confirm]:
		add_child(node)
	for slot: String in WalletStore.SLOTS:
		_add_row(slot)
	_hide.toggled.connect(_on_hide_toggled)
	_confirm.confirmed.connect(func() -> void: _send(_pending))
	# 전투·대화로 상태 창이 닫히면 확인 창도 누르지 않고 닫는다
	visibility_changed.connect(func() -> void: if not is_visible_in_tree(): _confirm.hide())


func bind(state: GameStateStore, translator: TranslatorService, config: ClientConfig) -> void:
	_state = state
	_translator = translator
	_config = config
	Appearance.hidden = config.hide_skins
	_hide.set_pressed_no_signal(config.hide_skins)
	_state.wallet.skins_changed.connect(_refresh)
	_state.wallet.catalog_changed.connect(_refresh)
	_state.event_received.connect(_on_event)
	_translator.locale_changed.connect(func(_locale: String) -> void: _refresh())
	_refresh()


## 입은 치장을 붙인 내 엔티티. 서버는 내 치장을 `player_state` 가 아니라 `skin_state` 로만 보낸다
static func worn_entity(state: GameStateStore) -> Dictionary:
	var me := EntityGroups.self_entity(state.player)
	me["appearance"] = state.wallet.equipped
	return me


## 이름 라벨에 입은 이름 색을 칠한다. 없으면 원래 색
static func paint(control: Control, colour: Variant) -> void:
	for item: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color",
			"font_focus_color"]:
		if colour is Color:
			control.add_theme_color_override(item, colour)
		else:
			control.remove_theme_color_override(item)


## 비용이 바뀌어 거절됐으면 새 비용으로 다시 확인받는다. 안내 문장은 상태 창이 보인다
func on_rejected(payload: Dictionary) -> void:
	if Protocol.as_string(payload.get("verb")) != VERB_EQUIP or _pending.is_empty() \
			or Protocol.as_string(payload.get("reason_code")) != Protocol.COST_CHANGED:
		return
	var message := Protocol.as_dict(payload.get("message"))
	_pending["expected_cost"] = Protocol.as_int(Protocol.as_dict(message.get("params")).get("cost"), 0)
	_ask_or_send(_pending)


func _refresh() -> void:
	var wallet := _state.wallet
	visible = not wallet.skins_by_id.is_empty() and not wallet.equipped.is_empty()
	_title.text = _translator.t("ui.cosmetics.title")
	_hide.text = _translator.t("ui.cosmetics.hide_others")
	for slot: String in WalletStore.SLOTS:
		_refresh_slot(slot)


func _add_row(slot: String) -> void:
	var label := Label.new()
	label.custom_minimum_size.x = LABEL_WIDTH
	var note := Label.new()
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_color_override("font_color", DIM)
	var cell := VBoxContainer.new()
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var choices := HFlowContainer.new()
	cell.add_child(choices)
	cell.add_child(note)
	var row := HBoxContainer.new()
	row.add_child(label)
	row.add_child(cell)
	_rows.add_child(row)
	_labels[slot] = label
	_choices[slot] = choices
	_notes[slot] = note


func _refresh_slot(slot: String) -> void:
	_labels[slot].text = _translator.t("ui.cosmetics.slot." + slot)
	var choices := _choices[slot]
	for child: Node in choices.get_children():
		choices.remove_child(child)
		child.queue_free()
	# 가진 치장 id → 입을 수 있는가. 사본이 모두 경매에 올라 있으면 입을 수 없다
	var usable: Dictionary[String, bool] = {}
	for raw: Variant in _state.wallet.owned:
		var copy := Protocol.as_dict(raw)
		var id := Protocol.as_string(copy.get("id"))
		if Protocol.as_string(_skin(id).get("slot")) == slot:
			usable[id] = usable.get(id, false) or Protocol.as_string(copy.get("status")) != "listed"
	choices.visible = not usable.is_empty()
	if choices.visible:
		choices.add_child(_choice(slot, "", true))
	for id: String in usable:
		choices.add_child(_choice(slot, id, usable[id]))
	_notes[slot].text = _note_text(slot, usable.is_empty())
	_notes[slot].visible = not _notes[slot].text.is_empty()


## 줄 아래 글. 가진 것이 없으면 구할 곳, 입장·퇴장 문구를 입었으면 내 이름을 붙인 문장
func _note_text(slot: String, empty: bool) -> String:
	if empty:
		return _translator.t("ui.cosmetics.empty")
	if slot != "arrive" or _state.wallet.equipped_id(slot).is_empty():
		return ""
	var me := StatusCosmetics.worn_entity(_state)
	var lines: Array[String] = []
	for which: String in ["arrive", "leave"]:
		lines.append(_translator.render(Appearance.room_change_message(me, "", which, _translator)))
	return " · ".join(lines)


func _skin(skin_id: String) -> Dictionary:
	return Protocol.as_dict(_state.wallet.skins_by_id.get(skin_id))


## 한 자리의 고르기 단추. 빈 `skin_id` 는 [없음] 이다. 지금 입은 것은 눌려 있고 다시 눌러도 보내지 않는다
func _choice(slot: String, skin_id: String, usable: bool) -> Button:
	var skin := _skin(skin_id)
	var worn := _state.wallet.equipped_id(slot) == skin_id
	var button := Button.new()
	button.name = "Skin_%s_%s" % [slot, "none" if skin_id.is_empty() else skin_id]
	button.toggle_mode = true
	button.button_pressed = worn
	button.text = _translator.t("ui.status.none") if skin_id.is_empty() else _translator.pick(skin.get("name"))
	button.set_meta("pad_key", KEY + slot + ":" + skin_id)
	var colour := Protocol.as_string(skin.get("value")) if slot in ["name_color", "tint"] else ""
	if Color.html_is_valid(colour):
		StatusCosmetics.paint(button, Color.html(colour))
	if not usable:
		button.text = _translator.t("ui.cosmetics.listed", {"name": button.text})
		button.disabled = true
	# 눌린 모양은 서버가 받아들인 뒤(`skin_state`)에만 바뀐다
	button.pressed.connect(func() -> void:
		button.set_pressed_no_signal(worn)
		if not worn:
			_choose(slot, skin_id))
	return button


func _choose(slot: String, skin_id: String) -> void:
	if skin_id.is_empty():
		_send({"slot": slot, "id": null})
	else:
		_ask_or_send({"slot": slot, "id": skin_id, "expected_cost": _state.wallet.swap_cost(slot, skin_id)})


func _ask_or_send(params: Dictionary) -> void:
	var cost := Protocol.as_int(params.get("expected_cost"))
	if cost <= 0:
		_send(params)
		return
	_pending = params
	_confirm.title = _translator.t("ui.cosmetics.confirm_title")
	_confirm.ok_button_text = _translator.t("ui.cosmetics.confirm_ok")
	_confirm.cancel_button_text = _translator.t("ui.cosmetics.confirm_cancel")
	_confirm.dialog_text = _translator.t("ui.cosmetics.confirm_swap", {"name": _translator.pick(_skin(Protocol.as_string(params.get("id"))).get("name")),
		"cost": cost, "currency": _translator.t("premium.name"), "money": _state.wallet.money_text(cost)})
	if is_inside_tree():
		_confirm.popup_centered()


func _send(params: Dictionary) -> void:
	_pending = params
	action_requested.emit(VERB_EQUIP, "", params)


func _on_event(entry: Dictionary) -> void:
	var message := Protocol.as_dict(entry.get("message"))
	if not Protocol.as_string(message.get("key")).begins_with("wallet.skin_"):
		return
	var params := Protocol.as_dict(message.get("params"))
	if Protocol.as_int(params.get("cost")) > 0:
		_state.wallet.note_paid_swap(Protocol.as_string(params.get("slot")))
	_pending = {}


func _on_hide_toggled(on: bool) -> void:
	Appearance.hidden = on
	_config.hide_skins = on
	_config.save()
	# 방 목록과 아이소 이름표를 다시 그린다
	_state.entities_changed.emit()
