class_name TorchButton
extends Button

## 방 화면의 횃불 켜기·끄기. 어두운 방이고 광원이 있을 때만 보인다. 미니맵 아래 휴식 버튼 다음 자리다.
## 키는 `KeyBindings.TOGGLE_TORCH`, 게임패드는 동작 바퀴(`PadWheel`)에서 누른다. 보일 때만 듣는다.

const KEY_LABEL := "L"

var _state: GameStateStore = null
var _translator: TranslatorService = null
var _sender: ActionSender = null
## 거짓이면 키를 받지 않는다(대화나 소지품이 열려 있다)
var _keys_open: Callable = Callable()


func _ready() -> void:
	visible = false
	focus_mode = Control.FOCUS_NONE  # 초점이 가면 방향키가 걷기 대신 버튼을 옮겨 다닌다
	pressed.connect(_toggle)
	mouse_entered.connect(refresh)  # 풍선말의 남은 시간을 지금 값으로


func bind(state: GameStateStore, translator: TranslatorService, sender: ActionSender, keys_open: Callable) -> void:
	_state = state
	_translator = translator
	_sender = sender
	_keys_open = keys_open
	for changed: Signal in [state.inventory_changed, state.player_changed, state.room_changed, state.time_of_day_changed]:
		changed.connect(refresh)
	translator.locale_changed.connect(func(_locale: String) -> void: refresh())
	refresh()


func refresh() -> void:
	var lit := TorchRules.lit_id(_state)
	var id := lit if not lit.is_empty() else TorchRules.spare_id(_state)
	visible = not id.is_empty() and RoomSight.is_dark_room(_state)
	if not visible:
		return
	text = _translator.t("ui.light.room_on" if lit.is_empty() else "ui.light.room_off")
	for value: Variant in Protocol.as_array(_state.inventory.get("items")):
		var item := Protocol.as_dict(value)
		if Protocol.as_string(item.get("id")) == id:
			tooltip_text = "%s (%s)\n%s" % [text, KEY_LABEL,
				TorchRules.left_text(TorchRules.seconds_left(item, _state, Time.get_ticks_msec()), _translator)]


func _toggle() -> void:
	var lit := TorchRules.lit_id(_state)
	if not lit.is_empty():
		_sender.send_action(ActionRules.UNEQUIP, lit)
	elif not TorchRules.spare_id(_state).is_empty():
		_sender.send_action(ActionRules.EQUIP, TorchRules.spare_id(_state))


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed(KeyBindings.TOGGLE_TORCH) and is_visible_in_tree() and _keys_open.call() \
			and not KeyBindings.is_typing(get_viewport()):
		pressed.emit()
		get_viewport().set_input_as_handled()
