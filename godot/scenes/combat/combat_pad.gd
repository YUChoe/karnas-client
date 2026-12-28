class_name CombatPad
extends Node

## 전투 화면의 게임패드 조작(게임패드 design 2.4, 9.1, 12절 2단계).
##
## 키보드와 같은 `CombatFlow` 길을 부른다. 규칙을 새로 두지 않으므로 대상이 쓰러진 뒤의 400ms
## 유예(`CombatFlow.HOLD_MS`)가 A 에도 그대로 걸린다.
##   방향 패드·왼쪽 스틱: 커서 이동(위·왼쪽 -1, 아래·오른쪽 +1), LB·RB: 대상 넘기기
##   A: 확정. 다만 명령 단계에서 커서가 도주·턴 넘기기에 있으면 누르지 않는다(한 번 누름으로 되지 않게)
##   X: 공격, Y: 아이템, B: 한 단계 뒤로(화면 라우터의 Esc 길), View: 전투 기록
##   LT 를 누른 채 B: 도주, Menu 를 1초 누르고 있기: 턴 넘기기(남은 정도를 안내 줄에 보인다)
## 전투 화면이 열린 직후와 내 차례가 막 시작된 직후 `GUARD_MS` 동안은 A·X·Y 를 받지 않는다. 방 화면에서
## 공격하려고 연달아 누른 A 가 첫 명령을 저절로 고르지 않게 한다. 전투 끝 알림도 뜬 뒤 같은 동안은
## 패드로 넘기지 않는다.
##
## 패드 표기와 안내는 패드를 쓰고 있을 때만 보인다. 마우스·키보드 화면은 그대로다.

const GUARD_MS := 500
const HOLD_END_MS := 1000

## 지금 시각(ms). 테스트가 바꾼다
var now_ms: Callable = Callable(Time, "get_ticks_msec")

var _combat: CombatScreen = null
var _shown := false
var _stage := CombatFlow.Stage.WAIT
var _guard_until := 0
var _notice_since := -1
## Menu 를 누르기 시작한 시각. 안 누르면 -1
var _menu_since := -1
var _pad_drawn := false
## 전투 화면이 뜰 때 이미 누르고 있던 LT. 놓을 때까지 도주(LT+B)에 쓰지 않는다
var _lt_stale := false


static func attach(combat: CombatScreen) -> CombatPad:
	var pad := CombatPad.new()
	pad.name = "CombatPad"
	pad._combat = combat
	combat.add_child(pad)
	return pad


func bind(combat: CombatScreen) -> void:
	_combat = combat


func _ready() -> void:
	Input.joy_connection_changed.connect(_on_joy_connection)


func _active() -> bool:
	return _combat != null and _combat.is_visible_in_tree()


func _input(event: InputEvent) -> void:
	if not _active() or not PadInput.is_pad_event(event):
		return
	PadInput.note(event)
	if handle(event):
		get_viewport().set_input_as_handled()


## 패드 입력 하나. 처리(삼킴)했으면 참이다. B 는 LT 를 누르지 않았으면 라우터에 넘긴다. 테스트가 직접 부른다.
func handle(event: InputEvent) -> bool:
	var flow: CombatFlow = _combat.flow()
	if _combat.end_notice().is_playing():
		if event is InputEventJoypadButton and event.is_pressed() and _now() >= _guard_until:
			_combat.end_notice().skip()
		return true
	if event.is_action(PadInput.MENU):
		_menu_since = _now() if event.is_pressed() else -1
		if not event.is_pressed():
			_combat._render()
		return true
	if not event.is_pressed() or not (event is InputEventJoypadButton):
		return not event.is_action(KeyBindings.CLOSE)
	if event.is_action_pressed(KeyBindings.CLOSE):
		if Input.is_action_pressed(PadInput.TRIGGER_LEFT) and not _lt_stale:
			_combat._apply(flow.choose(CombatKeys.FLEE))
			return true
		return false  # 라우터의 Esc 길: 한 단계 뒤로
	var guarded := _now() < _guard_until
	if event.is_action_pressed(PadInput.CONFIRM):
		if guarded:
			return true
		var at_command := flow.stage == CombatFlow.Stage.COMMAND
		var command: String = CombatKeys.ORDER[flow.command_index] if at_command else ""
		if command == CombatKeys.FLEE or command == CombatKeys.END_TURN:
			_combat._commands.set_hint(PadGlyphs.text(_combat._translator.t("ui.combat.pad_flee_hint")))
			return true
		_combat._apply(flow.confirm())
	elif event.is_action_pressed(PadInput.MORE):
		if not guarded:
			_combat._apply(flow.choose(CombatKeys.ATTACK))
	elif event.is_action_pressed(KeyBindings.TOGGLE_INVENTORY):
		if not guarded:
			_combat._apply(flow.choose(CombatKeys.USE_ITEM))
	elif event.is_action_pressed(PadInput.NEXT):
		_move(1)
	elif event.is_action_pressed(PadInput.PREV):
		_move(-1)
	elif event.is_action_pressed(PadInput.MAP):
		_combat.toggle_log()
	elif event.is_action_pressed(PadInput.CELL_NORTH) or event.is_action_pressed(PadInput.CELL_WEST):
		_move(-1)
	elif event.is_action_pressed(PadInput.CELL_SOUTH) or event.is_action_pressed(PadInput.CELL_EAST):
		_move(1)
	_render_after()
	return true


func _process(_delta: float) -> void:
	if not _active():
		_shown = false
		_menu_since = -1
		return
	tick()


## 한 프레임. 화면이 열림·내 차례 시작·끝 알림을 보고 유예를 걸고, 스틱과 Menu 누르고 있기를 본다.
func tick() -> void:
	var flow: CombatFlow = _combat.flow()
	if not _shown:
		_shown = true
		_guard_until = _now() + GUARD_MS
		# 방 화면의 동작 바퀴를 열던 LT 를 누른 채 전투가 시작됐으면, 놓을 때까지 LT+B 도주에 쓰지 않는다
		_lt_stale = Input.is_action_pressed(PadInput.TRIGGER_LEFT)
	if _lt_stale and not Input.is_action_pressed(PadInput.TRIGGER_LEFT):
		_lt_stale = false
	if flow.stage == CombatFlow.Stage.COMMAND and _stage != CombatFlow.Stage.COMMAND \
			and (_stage == CombatFlow.Stage.WAIT or _stage == CombatFlow.Stage.LOCKED):
		_guard_until = maxi(_guard_until, _now() + GUARD_MS)
		PadInput.rumble(0.4, 0.12)  # 내 차례가 왔다
	_stage = flow.stage
	var playing := _combat.end_notice().is_playing()
	if playing and _notice_since < 0:
		_notice_since = _now()
		_guard_until = maxi(_guard_until, _now() + GUARD_MS)
	elif not playing:
		_notice_since = -1
	if PadInput.using_pad != _pad_drawn:
		_render_after()
	if not PadInput.using_pad:
		return
	for action: String in [PadInput.STICK_UP, PadInput.STICK_LEFT]:
		if Input.is_action_just_pressed(action):
			_move(-1)
	for action: String in [PadInput.STICK_DOWN, PadInput.STICK_RIGHT]:
		if Input.is_action_just_pressed(action):
			_move(1)
	_tick_menu()


func _tick_menu() -> void:
	if _menu_since < 0:
		return
	var flow: CombatFlow = _combat.flow()
	if flow.stage == CombatFlow.Stage.WAIT or flow.stage == CombatFlow.Stage.LOCKED:
		return
	var held := _now() - _menu_since
	if held >= HOLD_END_MS:
		_menu_since = -1
		_combat._apply(flow.choose(CombatKeys.END_TURN))
		_combat._render()
		return
	var percent := int(100.0 * held / HOLD_END_MS)
	_combat._commands.set_hint(PadGlyphs.text(_combat._translator.t("ui.combat.pad_hold_end", {"percent": percent})))


func _move(step: int) -> void:
	_combat.flow().move(step)
	_render_after()


func _render_after() -> void:
	_pad_drawn = PadInput.using_pad
	_combat._commands.pad = PadInput.using_pad
	_combat._render()


## 전투 중 패드가 끊기면 알린다. 누르고 있던 것은 놓은 것으로 친다. 키보드·마우스는 그대로 된다.
func _on_joy_connection(_device: int, connected: bool) -> void:
	if not _active():
		return
	_menu_since = -1
	if not connected:
		PadInput.using_pad = false
	_render_after()
	_combat.notice_requested.emit("ui.pad.connected" if connected else "ui.pad.disconnected", {})


func _now() -> int:
	return Protocol.as_int(now_ms.call())
