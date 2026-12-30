class_name MainPad
extends Node

## 탐험 화면의 게임패드 조작(게임패드 design 12절 1단계: 2.1, 2.2, 3, 4절).
##
## 방 화면에서는 패드 입력을 GUI 보다 먼저 받는다(`_input`). 방향은 늘 걷기이고 HUD 버튼에
## 포커스를 두지 않는다(감정 표현 버튼을 `FOCUS_NONE` 으로 둔 것과 같은 이유). B 는 고르기를
## 풀 것이 없으면 화면 라우터의 Esc 길로 넘긴다. 대화와 동작 목록이 열리면 그 안의 첫 버튼에
## 포커스를 주고 나머지는 엔진 포커스 이동(`ui_*`)에 맡긴다.
##
## 저절로 고르기와 안내는 패드를 쓰고 있을 때만 한다(`PadInput.using_pad`). 마우스·키보드
## 화면과 동작은 그대로다. Menu 는 메뉴 창(PadMenu, 4단계)을, LT·RT 누르고 있기는 동작·감정 표현 바퀴(PadWheel)를
## 연다. 맞거나 막힌 칸에 부딪히면 짧게 떤다.

## 저절로 대상이 바뀐 직후 A 를 받지 않는 시간(ms). 바뀐 줄 모르고 누른 A 가 새 대상에게 가지 않게 한다
const HOLD_MS := 400
const RETURN_MS := 500

## 지금 시각(ms). 테스트가 바꾼다
var now_ms: Callable = Callable(Time, "get_ticks_msec")
var walker := PadWalker.new()

var _main: MainScreen = null
var _state: GameStateStore = null
var _translator: TranslatorService = null
var _router: ScreenRouter = null
var _room_view: RoomView = null
var _popover: ActionPopover = null
var _modal: DialogueModal = null
var _minimap: Minimap = null
var _area: MainArea = null
var _wipe: RoomWipe = null
var _world: WorldMapWindow = null
var _hint := PadHint.new()
## 화면 전체 모달(외형, 경매장 등)이 열려 있는가
var _blocked: Callable = Callable()
var _inventory_open: Callable = Callable()
var _layout: RoomLayout = null
var _layout_room := ""
## 걸음을 보내기 시작한 방. 바뀌면 새 방에 들어온 것이다
var _entered_room := ""
## 패드가 고른 대상. 엔티티 id 또는 `RoomTargets.EXIT_PREFIX` + 방향, `RoomTargets.PASSAGE_ID`
var _target := ""
## LB·RB 로 고른 대상은 걸어도 남는다
var _manual := false
## B 로 풀었다. 다시 걸을 때까지 저절로 고르지 않는다
var _suppressed := false
var _was_moving := true
var _hold_until := 0
## 다른 화면(전투 등)에서 돌아온 직후. 스틱을 한 번 놓을 때까지 걷지 않고 `RETURN_MS` 동안 A 를 받지 않는다
var _need_neutral := false
var _on_main := false
var _menu: PadMenu = null
var _wheel: PadWheel = null
## 진동을 줄지 보려고 지난 프레임의 내 HP 를 둔다
var _last_hp := -1


## 조립 지점(`boot.gd`)이 한 줄로 부른다.
static func attach(
	host: Node, main: MainScreen, state: GameStateStore, translator: TranslatorService,
	router: ScreenRouter, blocked: Callable, inventory_open: Callable, menu: PadMenu = null
) -> MainPad:
	var pad := MainPad.new()
	pad.name = "MainPad"
	pad.bind(main, state, translator, router, blocked, inventory_open)
	pad._menu = menu
	pad._wheel = PadWheel.attach(main, state, translator)
	host.add_child(pad)
	# 떠 있는 엔진 창(지도, 확인 창)의 패드 조작은 화면과 상관없이 하나가 맡는다
	host.add_child(PadDialogs.new())
	return pad


func bind(
	main: MainScreen, state: GameStateStore, translator: TranslatorService,
	router: ScreenRouter, blocked: Callable, inventory_open: Callable
) -> void:
	_main = main
	_state = state
	_translator = translator
	_router = router
	_blocked = blocked
	_inventory_open = inventory_open
	_room_view = main.get_node("%RoomView")
	_popover = main.get_node("%ActionPopover")
	_modal = main.get_node("%DialogueModal")
	_minimap = main.get_node("%Minimap")
	_area = main.get_node("%MainArea")
	_wipe = main.get_node("%RoomWipe")
	_world = _minimap.get_node("%WorldMapWindow")
	_room_view.add_child(_hint)


func _ready() -> void:
	get_viewport().gui_focus_changed.connect(_on_focus_changed)
	Input.joy_connection_changed.connect(_on_joy_connection)


## 패드가 고른 대상 id. 테스트와 캡처가 쓴다.
func target() -> String:
	return _target


func hint() -> PadHint:
	return _hint


## 방 화면에서 패드가 걷고 고르는가. 대화·창·동작 목록·지도가 열려 있거나 글자를 치는 중이면 아니다.
func room_mode() -> bool:
	return _main.is_visible_in_tree() and _router.current() == _main and _room_view.visible \
		and _room_view.keys_enabled and not _popover.visible and not _world.visible and PadDialogs.top(get_viewport()) == null \
		and not _is_blocked() and not KeyBindings.is_typing(get_viewport()) and not (_menu != null and _menu.visible) and not (_wheel != null and _wheel.visible)


func _input(event: InputEvent) -> void:
	PadInput.note(event)
	if not PadInput.is_pad_event(event):
		return
	if PadDialogs.top(get_viewport()) != null:
		return  # `PadDialogs` 가 맡는다
	if room_mode():
		_room_input(event)
	elif event.is_pressed() and not event.is_action_pressed(KeyBindings.CLOSE) and _snap_focus():
		# 포커스가 없던 창에 처음 누른 패드 입력은 포커스를 주는 데만 쓴다
		get_viewport().set_input_as_handled()


func _room_input(event: InputEvent) -> void:
	if get_viewport().gui_get_focus_owner() != null:
		get_viewport().gui_release_focus()
	if event.is_action_pressed(KeyBindings.CLOSE):
		if _target.is_empty() or _state.approach.is_active() or _area.is_panel_open():
			return  # 라우터의 Esc 길(목록 패널 닫기, 접근 취소)
		_set_target("", false)
		_manual = false
		_suppressed = true
	elif event.is_action_pressed(PadInput.CONFIRM):
		confirm()
	elif event.is_action_pressed(PadInput.MORE):
		_more()
	elif event.is_action_pressed(PadInput.NEXT):
		cycle(1)
	elif event.is_action_pressed(PadInput.PREV):
		cycle(-1)
	elif event.is_action_pressed(KeyBindings.TOGGLE_INVENTORY):
		_main.inventory_requested.emit()
	elif event.is_action_pressed(PadInput.MAP):
		_minimap.open_world_map()
	elif event.is_action_pressed(PadInput.MENU) and _menu != null:
		_menu.open()
	elif event.is_action_pressed(PadInput.TRIGGER_LEFT) and _wheel != null:
		_wheel.open(PadWheel.ACTION, PadInput.TRIGGER_LEFT)
	elif event.is_action_pressed(PadInput.TRIGGER_RIGHT) and _wheel != null:
		_wheel.open(PadWheel.EMOTE, PadInput.TRIGGER_RIGHT)
	get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	screen_check()
	_check_hp()
	close_covered_map()
	if not PadInput.using_pad or not room_mode():
		walker.update(null, [], false, _passable)
		_hint.clear()
		if PadInput.using_pad:
			_snap_focus()
		return
	tick(PadWalker.screen_steps(PadInput.stick()), PadInput.cell_direction())


## 탐험 화면으로 돌아왔는지 본다. 돌아왔으면 스틱 중립과 A 유예를 건다. 테스트가 직접 부른다.
func screen_check(held: bool = _held()) -> void:
	var on_main := _router.current() == _main
	if on_main and not _on_main:
		_need_neutral = held
		_hold_until = maxi(_hold_until, _now() + RETURN_MS)
	_on_main = on_main


## 한 프레임의 걷기와 고르기. 테스트가 직접 부른다.
func tick(steps: Array[Vector2i], cell_direction: Vector2i = Vector2i.ZERO) -> void:
	_refresh_layout()
	if steps.is_empty() and cell_direction != Vector2i.ZERO:
		steps = [cell_direction]
	if _need_neutral:
		if not steps.is_empty():
			steps = []
		else:
			_need_neutral = false
	var ready := walk_ready()
	if ready and _entered_room != Protocol.as_string(_state.room.get("id")):
		_entered_room = Protocol.as_string(_state.room.get("id"))
		walker.entered_room(_state.self_cell, _layout)
		_target = ""
		_manual = false
		_suppressed = false
	var result := walker.update(_state.self_cell, steps, ready, _passable, _occupied)
	if result.has("send"):
		var cell: Vector2i = result.get("send")
		_room_view.step_to(cell)
	elif result.has("refuse"):
		var blocked_cell: Vector2i = result.get("refuse")
		_room_view.refuse(blocked_cell)
		PadInput.rumble(0.35, 0.1)
	_update_target(not steps.is_empty())
	_update_hint()


## 걸음을 보내도 되는가. 방 전환 효과가 도는 동안이나 새 방의 내 칸을 받기 전에는 아니다.
func walk_ready() -> bool:
	return _layout != null and _state.self_cell is Vector2i and not _wipe.is_active() \
		and _layout_room == Protocol.as_string(_state.room.get("id"))


## A. 고른 대상의 기본 동작(적이 아닌 생물은 말 걸기), 출구면 나가기, 통로면 들어가기.
func confirm() -> void:
	if _now() < _hold_until:
		return
	var candidate := RoomTargets.find(RoomTargets.candidates(_state, _layout, _room_view.sight), _target)
	match Protocol.as_string(candidate.get("kind")):
		RoomTargets.KIND_EXIT:
			_room_view.exit_requested.emit(Protocol.as_string(candidate.get("direction")))
		RoomTargets.KIND_PASSAGE:
			_room_view.passage_requested.emit()
		RoomTargets.KIND_CREATURE, RoomTargets.KIND_OBJECT:
			var entity := Protocol.as_dict(_state.entities.get(_target))
			var verb := RoomTargets.a_verb(entity, _main.verbs_for(entity))
			_room_view.entity_selected.emit(_target)
			_popover.activate(verb)


## LB·RB. 화면 시계 방향으로 넘긴다. 넘긴 대상은 걸어도 남는다.
func cycle(step: int) -> void:
	if not (_state.self_cell is Vector2i):
		return
	var next := RoomTargets.cycle(RoomTargets.candidates(_state, _layout, _room_view.sight), _state.self_cell, _target, step)
	_set_target(next, false)
	_manual = not next.is_empty()
	_suppressed = false


## X. 엔티티면 동작 목록(팝오버)을 연다. 첫 동사 포커스는 다음 프레임 `_snap_focus` 가 준다.
func _more() -> void:
	if not _target.is_empty() and _state.entities.has(_target):
		_room_view.entity_selected.emit(_target)


func _update_target(stick_held: bool) -> void:
	var candidates_list := RoomTargets.candidates(_state, _layout, _room_view.sight)
	if not _target.is_empty() and RoomTargets.find(candidates_list, _target).is_empty():
		_set_target("", false)
		_manual = false
	var me := EntityGroups.self_entity(_state.player)
	var moving := stick_held or _state.approach.is_active() \
		or _room_view.is_walking(Protocol.as_string(me.get("id")))
	if moving:
		_was_moving = true
		_suppressed = false
		return
	if _manual or _suppressed or not (_state.self_cell is Vector2i):
		return
	if _was_moving or _target.is_empty():
		_was_moving = false
		var best := RoomTargets.auto_pick(candidates_list, _state.self_cell, walker.facing)
		if best != _target:
			_set_target(best, true)


func _set_target(id: String, auto: bool) -> void:
	_target = id
	_hold_until = maxi(_hold_until, _now() + HOLD_MS) if auto and not id.is_empty() else 0
	_select(id if _state.entities.has(id) else "")
	_update_hint()


## 고리와 이름표만 보이고 팝오버는 닫는다. 빈 id 는 풀기다. 탐험 화면의 선택을 그대로 쓴다
## (`main.gd` 가 500행 상한이라 그 안에 함수를 더하지 않았다).
func _select(entity_id: String) -> void:
	_main._clear_selection()
	_main._selected_id = entity_id
	_main._apply_selection()


func _update_hint() -> void:
	var candidate := RoomTargets.find(RoomTargets.candidates(_state, _layout, _room_view.sight), _target)
	if candidate.is_empty() or _translator == null:
		_hint.clear()
		return
	if RoomTargets.is_place(candidate):
		var cell: Vector2i = candidate.get("cell")
		var direction := Protocol.as_string(candidate.get("direction"))
		var text := _translator.t("ui.room.enter") if direction.is_empty() else _translator.t(
			"ui.pad.leave", {"direction": _translator.t("ui.direction." + direction)})
		var centre := _room_view.cell_position(cell)
		_hint.show_hint(centre + Vector2(0, 22), [["A", text]], _diamond(cell))
		return
	var foot: Variant = _room_view.actor_position(_target)
	if not (foot is Vector2):
		_hint.clear()
		return
	var entity := Protocol.as_dict(_state.entities.get(_target))
	var verb := RoomTargets.a_verb(entity, _main.verbs_for(entity))
	var items: Array = [["X", _translator.t("ui.pad.more")]]
	if not verb.is_empty():
		items.push_front(["A", _translator.t("ui.verb." + verb)])
	var at: Vector2 = foot
	_hint.show_hint(at + Vector2(0, 12), items)


## 칸 마름모의 네 꼭짓점(화면 좌표). 이웃 칸 중심과의 반으로 잡는다.
func _diamond(cell: Vector2i) -> PackedVector2Array:
	var centre := _room_view.cell_position(cell)
	var east := (_room_view.cell_position(cell + Vector2i(1, 0)) - centre) / 2.0
	var north := (_room_view.cell_position(cell + Vector2i(0, 1)) - centre) / 2.0
	return PackedVector2Array([centre - east + north, centre + east + north,
		centre + east - north, centre - east - north])


## 패드를 쓰는데 대화·동작 목록 안에 포커스가 없으면 첫 버튼에 준다. 주었으면 참이다.
func _snap_focus() -> bool:
	if get_viewport() == null or _router.current() != _main or _is_blocked() \
			or (_inventory_open.is_valid() and _inventory_open.call()):
		return false
	var focus := get_viewport().gui_get_focus_owner()
	if _popover.visible:
		if focus == null or not _popover.is_ancestor_of(focus):
			return _popover.focus_first_verb()
	elif _modal.is_open():
		if focus == null or not _modal.is_ancestor_of(focus):
			return _modal.focus_first_choice()
	return false


## 패드로 포커스를 옮기면 그 컨트롤이 보이게 스크롤한다(대화 선택지 등). 마우스는 건드리지 않는다.
func _on_focus_changed(control: Control) -> void:
	if not PadInput.using_pad or control == null:
		return
	var parent := control.get_parent()
	while parent != null:
		if parent is ScrollContainer:
			var scroll: ScrollContainer = parent
			scroll.ensure_control_visible(control)
			return
		parent = parent.get_parent()


func _refresh_layout() -> void:
	var room_id := Protocol.as_string(_state.room.get("id"))
	if room_id != _layout_room:
		_layout_room = room_id
		_layout = RoomLayout.parse(_state.room.get("layout"))


## 다른 생물이 선 칸. 물건은 막지 않는다(`RoomView._occupied` 와 같은 규칙).
func _occupied(cell: Vector2i) -> bool:
	for entity_id: Variant in _state.entities:
		var entity := Protocol.as_dict(_state.entities[entity_id])
		if IsoGrid.parse_cell(entity.get("cell")) == cell and EntityGroups.zone_of(entity) != EntityGroups.OBJECTS:
			return true
	return false


func _passable(cell: Vector2i) -> bool:
	return _layout != null and IsoGrid.in_bounds(cell) and not _layout.is_blocked(cell)


func _is_blocked() -> bool:
	return _blocked.is_valid() and _blocked.call()


## 스틱이나 방향 패드를 밀고 있는가.
func _held() -> bool:
	return PadInput.stick() != Vector2.ZERO or PadInput.cell_direction() != Vector2i.ZERO


## 패드가 끊기면 알린다. 키보드·마우스는 그대로 된다. 전투 화면이면 `CombatPad` 가 알린다.
func _on_joy_connection(_device: int, connected: bool) -> void:
	if _router == null or _router.current() != _main:
		return
	if not connected:
		PadInput.using_pad = false
	_main.notice_requested.emit("ui.pad.connected" if connected else "ui.pad.disconnected", {})


## 패드로 연 큰 지도는 전투가 시작되거나 대화가 열리거나 탐험 화면이 가려지면 닫는다. 엔진 창이라 화면이 바뀌어도
## 혼자 남아 전투를 가리고 패드 입력을 가져간다(`PadDialogs`). 마우스·키보드로 연 지도는 지금처럼 둔다. 테스트가 부른다.
func close_covered_map() -> void:
	if not _world.visible or _world.pad == null or not _world.pad.opened_by_pad:
		return
	if not _main.is_visible_in_tree() or _modal.is_open() or CombatEntry.in_combat(_state.combat):
		_world.hide()


## 내 HP 가 줄었으면 짧게 떤다(패드를 쓰고 있을 때만).
func _check_hp() -> void:
	var hp := Protocol.as_int(_state.player.get("hp"), -1)
	if hp >= 0 and _last_hp >= 0 and hp < _last_hp:
		PadInput.rumble(0.7, 0.2)
	_last_hp = hp


func _now() -> int:
	return Protocol.as_int(now_ms.call())
