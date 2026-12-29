class_name DungeonReward
extends Control

## 던전 클리어 보상 패널(instance-dungeon R9.6·R9.11, design 10장, item 173 C4).
##
## `dungeon.cleared` 를 받으면 탐험 화면 가운데 영역 위에 돌 판 창을 띄운다. 받은 것(`rewards`,
## 같은 템플릿은 서버가 합쳐 보낸다)만 줄마다 보이고, 첫 클리어(`first_clear`)면 그 표시를
## 단다. 안내는 서버 클리어 문장("보상은 그때마다 무작위")뿐이고 확률·재물 효과는 보이지 않는다.
## 아래 줄은 제단 방으로 옮겨지기까지 남은 시간과 [닫기][나가기]다. [나가기]는 표시줄과 같은
## 길(`DungeonBar.request_leave`)이고 클리어 뒤라 서버가 확인을 묻지 않는다.
##
## 전투 중에 오면(우두머리가 쓰러져도 다른 몬스터가 남은 전투) 탐험 화면 뒤에서 열려 있다가
## 전투가 끝나면 보인다. 던전 인스턴스 방을 벗어나면(나가기·내보내기·끊김) 닫는다. 다시 접속해
## 같은 던전 인스턴스의 클리어 상태로 돌아오면 [닫기]로 닫지 않은 한 다시 연다.

## 열리거나 닫혔다. 탐험 화면이 뒤 화면의 키 입력을 막고 푼다
signal open_changed(open: bool)

const CELL_EDGE := 36
const TITLE_COLOR := Color(0.83, 0.66, 0.29)
const MUTED_COLOR := Color(0.62, 0.6, 0.56)
const TICK_SECONDS := 1.0

var _state: GameStateStore = null
var _translator: TranslatorService = null
var _bar: DungeonBar = null
## 마지막으로 받은 클리어
var _instance_id := ""
var _message: Dictionary = {}
var _name: Variant = ""
var _rewards: Array[Dictionary] = []
var _first_clear := false
## 사용자가 [닫기]·Esc 로 닫았다. 그 던전 인스턴스에서는 다시 열지 않는다
var _dismissed := false

var _title := Label.new()
var _close := Button.new()
var _lead := Label.new()
var _first := Label.new()
var _heading := Label.new()
var _list := VBoxContainer.new()
var _empty := Label.new()
var _clock := Label.new()
var _leave := Button.new()
var _tick := Timer.new()


func _init() -> void:
	name = "DungeonReward"
	visible = false
	set_anchors_preset(Control.PRESET_FULL_RECT)
	add_to_group(MainArea.OVERLAY_GROUP)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var frame := StonePanel.new()
	frame.name = "RewardFrame"
	frame.anchor_left = 0.27
	frame.anchor_right = 0.73
	frame.anchor_top = 0.1
	frame.anchor_bottom = 0.9
	add_child(frame)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	frame.add_child(box)

	var header := HBoxContainer.new()
	_title.name = "RewardTitle"
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_color_override("font_color", TITLE_COLOR)
	_close.name = "RewardClose"
	header.add_child(_title)
	header.add_child(_close)
	box.add_child(header)

	for label: Label in [_lead, _first, _empty]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lead.name = "RewardLead"
	_first.name = "RewardFirstClear"
	_first.add_theme_color_override("font_color", TITLE_COLOR)
	_heading.name = "RewardHeading"
	_heading.add_theme_color_override("font_color", MUTED_COLOR)
	_empty.name = "RewardEmpty"
	_empty.add_theme_color_override("font_color", MUTED_COLOR)
	_list.name = "RewardList"
	_list.add_theme_constant_override("separation", 4)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	for node: Control in [_lead, _first, HSeparator.new(), _heading, scroll, _empty, HSeparator.new()]:
		box.add_child(node)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	_clock.name = "RewardClock"
	_clock.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_clock.add_theme_color_override("font_color", MUTED_COLOR)
	_leave.name = "RewardLeave"
	footer.add_child(_clock)
	footer.add_child(_leave)
	box.add_child(footer)

	_tick.wait_time = TICK_SECONDS
	_tick.autostart = true
	add_child(_tick)
	_close.pressed.connect(dismiss)
	_leave.pressed.connect(_on_leave)
	_tick.timeout.connect(_render_clock)


## 가운데 영역 맨 뒤에 붙이고 묶는다. `others` 는 겹쳐 열지 않는 모달(소지품·기록·바치기)이다.
static func attach(
	main: MainScreen, state: GameStateStore, translator: TranslatorService, bar: DungeonBar,
	others: Array[Control]
) -> DungeonReward:
	var panel := DungeonReward.new()
	main.get_node("%MainArea").add_child(panel)
	panel.bind(state, translator, bar)
	panel.open_changed.connect(main.on_overlay_changed)
	for node: Control in others:
		panel.open_changed.connect(func(open: bool) -> void:
			if open:
				node.call("close"))
		node.connect("open_changed", func(open: bool) -> void:
			if open:
				panel.close())
	# 게임패드(3단계): 처음 포커스는 [닫기]
	FocusKeeper.attach(panel, func() -> Control: return panel._close,
		func() -> String: return panel._translator.t("ui.pad.hint.window") if panel._translator != null else "")
	return panel


func bind(state: GameStateStore, translator: TranslatorService, bar: DungeonBar) -> void:
	_state = state
	_translator = translator
	_bar = bar
	# 같은 던전 인스턴스에 다른 계정으로 들어와도 앞 계정이 받은 것을 다시 열지 않는다
	_state.account_changed.connect(func() -> void: _instance_id = "")
	_state.event_received.connect(_on_event)
	_state.room_changed.connect(_on_room_changed)
	_translator.locale_changed.connect(func(_locale: String) -> void: _render())


func is_open() -> bool:
	return visible


## 마지막 클리어의 보상 줄(`{template_id, quantity}`). 시험이 읽는다.
func rewards() -> Array[Dictionary]:
	return _rewards.duplicate()


func is_first_clear() -> bool:
	return _first_clear


func open() -> void:
	var was_open := visible
	visible = true
	_render()
	if not was_open:
		open_changed.emit(true)


func close() -> void:
	if not visible:
		return
	visible = false
	open_changed.emit(false)


## 사용자가 닫았다. 같은 던전 인스턴스에서 방을 옮겨도 다시 열지 않는다.
func dismiss() -> void:
	_dismissed = true
	close()


func handle_escape() -> bool:
	if not visible:
		return false
	dismiss()
	return true


func _on_event(entry: Dictionary) -> void:
	if DungeonView.message_key(entry) != DungeonView.CLEARED_KEY:
		return
	_message = Protocol.as_dict(entry.get("message"))
	var params := Protocol.as_dict(_message.get("params"))
	_instance_id = Protocol.as_string(params.get("instance_id"))
	_rewards = DungeonView.rewards_of(params)
	_first_clear = Protocol.as_bool(params.get("first_clear"))
	var instance := DungeonView.instance_of(_state.room)
	_name = DungeonView.name_of(instance if not instance.is_empty() else params)
	_dismissed = false
	open()


## 던전 인스턴스 방을 벗어나면 닫는다. 같은 던전 인스턴스의 클리어 상태로 돌아오면 다시 연다.
func _on_room_changed() -> void:
	var instance := DungeonView.instance_of(_state.room)
	var same := not _instance_id.is_empty() and Protocol.as_string(instance.get("instance_id")) == _instance_id
	if not same:
		close()
	elif not visible and not _dismissed and DungeonView.state_of(instance) == DungeonView.STATE_CLEARED:
		open()


func _on_leave() -> void:
	if _bar != null:
		_bar.request_leave()


func _render() -> void:
	if _translator == null:
		return
	_title.text = _translator.t("ui.dungeon.reward.title", {"dungeon": _name})
	_close.text = _translator.t("ui.dungeon.reward.close")
	_leave.text = _translator.t("ui.dungeon.leave")
	_leave.tooltip_text = _translator.t("ui.dungeon.leave_hint")
	_lead.text = _translator.render(_message)
	_first.text = _translator.t("ui.dungeon.reward.first_clear")
	_first.visible = _first_clear
	_heading.text = _translator.t("ui.dungeon.reward.heading")
	_empty.text = _translator.t("ui.dungeon.reward.empty")
	_empty.visible = _rewards.is_empty()
	_render_rows()
	_render_clock()


func _render_rows() -> void:
	for child: Node in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	var items := Protocol.as_array(_state.inventory.get("items"))
	for reward: Dictionary in _rewards:
		var item := DungeonView.reward_item(Protocol.as_string(reward.get("template_id")), items, _translator)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var cell := ItemCell.make(Vector2(CELL_EDGE, CELL_EDGE))
		cell.disabled = true
		ItemCell.fill(cell, item, _translator)
		row.add_child(cell)
		var label := Label.new()
		label.text = _translator.t("ui.dungeon.reward.row", {
			"name": _translator.pick(item.get("name")), "quantity": Protocol.as_int(reward.get("quantity"))})
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.clip_text = true
		row.add_child(label)
		_list.add_child(row)


func _render_clock() -> void:
	if _translator == null or not visible or _bar == null:
		return
	_clock.text = _translator.t("ui.dungeon.eject_in",
		{"time": DungeonView.clock_text(_bar.seconds_left())})
