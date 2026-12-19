class_name DungeonBar
extends HBoxContainer

## 던전 표시줄(spec.server.instance-dungeon R9.4, design 6.1·10장, item 173 C3).
##
## 던전 인스턴스 방(`room_info.room.instance`)에 있는 동안 탐험 화면 HUD 가운데에 던전 이름과
## 방 순서("코볼드 굴 · 방 2/5"), 남은 시간, 나가기 버튼을 보인다. 세계 미니맵은 `Minimap` 이
## 스스로 숨긴다. 옛 서버(필드 없음)와 세계 방에서는 숨어 있고 HUD 빈칸(`HudSpacer`)이 돌아온다.
##
## 남은 시간은 받은 `expires_in` 에서 로컬로 센다. 방을 옮길 때(`room.instance`)와
## `player_state.player.dungeon` 이 올 때 다시 맞춘다.
##
## 나가기는 표시줄 버튼과 나가는 빛(새벽빛 기둥)의 팝오버(`MainScreen.leave_requested`)가 같은
## 길이다. 대상 없이 `dungeon_leave` 를 보내고, 클리어 전이면 서버가 `dungeon.leave_confirm` 으로
## 거절한다. 그 문구로 확인 창을 띄우고(회차 획득물이 있으면 사라진다는 줄을 덧붙인다) 확인하면
## `confirm: true` 로 다시 보낸다. 클리어 뒤에는 서버가 묻지 않고 내보낸다.
##
## 클리어하거나 실패하면(`state` 가 `cleared`·`failed`) 남은 시간은 제단 방으로 옮겨지기까지의
## 초라 "돌상 앞으로 m:ss" 로 적는다(item 173 C4). 클리어 뒤 상태는 `player.dungeon` 과
## `dungeon.cleared`(`eject_in`)로만 온다. 다시 접속해 이어 하면(`dungeon.resumed`) 그 `expires_in` 으로 맞춘다.

## 나가기 확인 창을 띄웠다. 탐험 화면이 열린 팝오버를 닫는다
signal confirm_shown()

const TICK_SECONDS := 1.0
const CONFIRM_SIZE := Vector2i(440, 120)

var _translator: TranslatorService = null
var _sender: ActionSender = null
var _state: GameStateStore = null
## 표시줄이 보이는 동안 숨기는 HUD 빈칸
var _spacer: Control = null
## 지금 방의 `room.instance`. 비어 있으면 던전 인스턴스 밖이다
var _instance: Dictionary = {}
## 남은 시간이 0 이 되는 `Time.get_ticks_msec()` 시각
var _deadline_msec := 0
## 클리어·실패로 곧 제단 방으로 옮겨진다. 남은 시간 문구가 바뀐다
var _closing := false

var _place := Label.new()
var _clock := Label.new()
var _leave := Button.new()
var _confirm := ConfirmationDialog.new()
var _tick := Timer.new()


func _init() -> void:
	name = "DungeonBar"
	visible = false
	alignment = BoxContainer.ALIGNMENT_CENTER
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 16)
	_place.name = "DungeonPlace"
	_clock.name = "DungeonClock"
	_leave.name = "DungeonLeaveButton"
	_confirm.name = "DungeonLeaveConfirm"
	_confirm.size = CONFIRM_SIZE
	_confirm.dialog_autowrap = true
	# 숨어 있는 동안에도 돈다. 한 줄을 다시 쓰는 일이라 멈추고 켜는 상태를 두지 않는다
	_tick.wait_time = TICK_SECONDS
	_tick.autostart = true
	for node: Node in [_place, _clock, _leave, _confirm, _tick]:
		add_child(node)
	_leave.pressed.connect(request_leave)
	_confirm.confirmed.connect(_send_confirmed)
	_tick.timeout.connect(_render_clock)
	visibility_changed.connect(_on_visibility_changed)


## HUD 의 빈칸 뒤에 붙이고 묶는다. 조립 지점(`boot.gd`)이 한 줄로 부른다.
static func attach(
	main: MainScreen, state: GameStateStore, translator: TranslatorService, sender: ActionSender
) -> DungeonBar:
	var bar := DungeonBar.new()
	var spacer: Control = main.get_node("%Hud/HudSpacer")
	spacer.add_sibling(bar)
	bar.bind(state, translator, sender, spacer)
	main.leave_requested.connect(bar.request_leave)
	# 확인 창이 뜨면 열린 팝오버(새벽빛 기둥 메뉴 등)를 닫는다. 막이 열릴 때와 같은 길이다
	bar.confirm_shown.connect(main.on_overlay_changed.bind(true))
	return bar


func bind(
	state: GameStateStore, translator: TranslatorService, sender: ActionSender,
	spacer: Control = null
) -> void:
	_state = state
	_translator = translator
	_sender = sender
	_spacer = spacer
	_state.room_changed.connect(_on_room_changed)
	_state.player_changed.connect(_on_player_changed)
	_state.event_received.connect(_on_event)
	_translator.locale_changed.connect(func(_locale: String) -> void: _render())
	_on_room_changed()


## 남은 초. 던전 인스턴스 밖이면 0.
func seconds_left() -> int:
	if _instance.is_empty():
		return 0
	return maxi(0, ceili((_deadline_msec - Time.get_ticks_msec()) / 1000.0))


## 나가기를 보낸다. 확인은 서버가 거절로 묻는다.
func request_leave() -> void:
	if _sender != null:
		_sender.send_action(DungeonView.LEAVE_VERB)


## 나가기 확인을 묻는 거절이면 확인 창을 띄우고 참을 돌려준다. 그러면 조립 지점은 안내를
## 남기지 않는다. 그 밖의 거절(전투 중 등)은 거짓이고 공통 경로가 안내한다.
func handle_rejected(payload: Dictionary) -> bool:
	if not DungeonView.asks_leave_confirm(payload):
		return false
	_confirm.dialog_text = confirm_text(payload)
	if _confirm.is_inside_tree():
		_confirm.popup_centered(CONFIRM_SIZE)
	confirm_shown.emit()
	return true


## 확인 창 본문. 서버 문구(`dungeon.leave_confirm`)에 회차 획득물이 있으면 사라진다는 줄을 잇는다.
func confirm_text(payload: Dictionary) -> String:
	var text := _translator.render(Protocol.as_dict(payload.get("message")))
	var loot := DungeonView.run_loot_count(Protocol.as_array(_state.inventory.get("items")))
	if loot > 0:
		text += "\n" + _translator.t("ui.dungeon.leave_loot", {"count": loot})
	return text


func is_confirm_open() -> bool:
	return _confirm.visible


## 클리어·실패로 곧 제단 방으로 옮겨지는가.
func is_closing() -> bool:
	return _closing


func _send_confirmed() -> void:
	if _sender != null and not _instance.is_empty():
		_sender.send_action(DungeonView.LEAVE_VERB, "", {"confirm": true})


func _on_room_changed() -> void:
	_instance = DungeonView.instance_of(_state.room)
	_closing = DungeonView.is_closing(_instance)
	visible = not _instance.is_empty()
	if _instance.is_empty():
		_confirm.hide()
	else:
		_anchor(_instance)
	_render()


## `player_state` 의 요약이 같은 던전 인스턴스면 남은 시간과 상태를 맞춘다.
func _on_player_changed() -> void:
	var summary := DungeonView.active_of(_state.player)
	if _instance.is_empty() or summary.is_empty():
		return
	if not _is_current(summary):
		return
	_closing = DungeonView.is_closing(summary)
	_anchor(summary)
	_render_clock()


## 클리어는 `eject_in`, 이어 하기는 `expires_in` 으로 남은 시간을 맞춘다. 같은 던전 인스턴스만.
func _on_event(entry: Dictionary) -> void:
	var params := Protocol.as_dict(Protocol.as_dict(entry.get("message")).get("params"))
	if _instance.is_empty() or not _is_current(params):
		return
	match DungeonView.message_key(entry):
		DungeonView.CLEARED_KEY:
			_closing = true
			if params.has("eject_in"):
				_deadline_msec = Time.get_ticks_msec() + maxi(0, Protocol.as_int(params.get("eject_in"))) * 1000
		DungeonView.RESUMED_KEY:
			if params.has("expires_in"):
				_anchor(params)
		_:
			return
	_render_clock()


func _is_current(summary: Dictionary) -> bool:
	return Protocol.as_string(summary.get("instance_id")) == Protocol.as_string(_instance.get("instance_id"))


func _anchor(summary: Dictionary) -> void:
	_deadline_msec = Time.get_ticks_msec() + DungeonView.expires_in(summary) * 1000


func _render() -> void:
	if _translator == null:
		return
	_place.text = _translator.render(DungeonView.position_value(_state.room))
	_leave.text = _translator.t("ui.dungeon.leave")
	_leave.tooltip_text = _translator.t("ui.dungeon.leave_hint")
	_confirm.title = _translator.t("ui.dungeon.leave_title")
	_confirm.ok_button_text = _translator.t("ui.dungeon.leave_ok")
	_confirm.cancel_button_text = _translator.t("ui.dungeon.leave_cancel")
	_render_clock()


func _render_clock() -> void:
	if _translator != null:
		_clock.text = _translator.t("ui.dungeon.eject_in" if _closing else "ui.dungeon.time_left",
			{"time": DungeonView.clock_text(seconds_left())})


## 표시줄이 보이면 HUD 빈칸을 숨겨 표시줄이 가운데를 차지하게 한다.
func _on_visibility_changed() -> void:
	if _spacer != null:
		_spacer.visible = not visible
