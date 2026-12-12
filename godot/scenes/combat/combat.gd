class_name CombatScreen
extends VBoxContainer

## 전용 전투 화면(spec.client.combat-ui.design, owner item 133).
##
## 위는 무대(`CombatStage`: 흐린 방 배경, 적 왼쪽·우리 편 오른쪽, 차례 띠, 안내 띠, 전투
## 기록), 아래는 3칸 창(적 목록 · 명령 · 우리 편 목록)이다. 입력은 모두 `CombatFlow`
## 상태 기계로 보낸다. 행동을 먼저 고르고 대상을 고른다(D2). 이 파일은 조립과 그리기만 한다.
##
## 단축키의 숫자는 서버로 가지 않는다. `CombatKeys` 가 verb 로 바꾼다. 전투 참가자는
## `Combatant` 구조이며 방 정보의 monster 엔티티와 필드가 다르다(`armor_class` 대신
## `defense`). 무대 그림은 같은 id 의 방 엔티티에서 가져온다(참가자 id = 엔티티 id).

signal action_requested(verb: String, target_id: String, params: Dictionary)
signal notice_requested(key: String, params: Dictionary)

const STRIP_ENEMY := Color("e8a39c")
const STRIP_TEXT := Color("b9a98c")
const STRIP_NOW := Color("fff3cf")
const STRIP_BORDER := Color("5c4a33")
const STRIP_BORDER_NOW := Color("f2c14e")
const FALLEN := Color(1, 1, 1, 0.45)
const LOG_COLLAPSED := Vector4(-250, -150, 250, -8)

@onready var _stage: CombatStage = %Stage
@onready var _strip: HBoxContainer = %TurnStrip
@onready var _band_panel: PanelContainer = %BandPanel
@onready var _band: Label = %Band
@onready var _log_toggle: Button = %LogToggle
@onready var _log_panel: PanelContainer = %LogPanel
@onready var _log: EventLog = %CombatLog
@onready var _enemies_title: Label = %EnemiesTitle
@onready var _allies_title: Label = %AlliesTitle
@onready var _enemies: CombatRoster = %EnemyRows
@onready var _allies: CombatRoster = %AllyRows
@onready var _commands: CombatCommands = %Commands

var _state: GameStateStore = null
var _translator: TranslatorService = null
var _flow := CombatFlow.new()
var _rounds := CombatRounds.new()
var _round := 1
## 참가자 id → 보이는 이름(같은 이름 A/B)
var _names: Dictionary = {}
## 전투에서 쓸 수 있는 아이템 묶음(`Items.group`)
var _item_groups: Array[Dictionary] = []
var _log_open := false


func bind(state: GameStateStore, translator: TranslatorService) -> void:
	_state = state
	_translator = translator

	_state.combat_changed.connect(_on_combat_changed)
	_state.inventory_changed.connect(_refresh_items)
	_state.event_received.connect(_on_event_received)
	_translator.locale_changed.connect(_on_locale_changed)

	_stage.actor_pressed.connect(_on_actor_pressed)
	_stage.actor_hovered.connect(_on_actor_hovered)
	_stage.back_requested.connect(_back)
	for roster: CombatRoster in [_enemies, _allies]:
		roster.row_pressed.connect(_on_actor_pressed)
		roster.row_hovered.connect(_on_actor_hovered)
	_commands.command_pressed.connect(func(index: int) -> void: _apply(_flow.pick_command(index)))
	_commands.item_pressed.connect(func(index: int) -> void: _apply(_flow.pick_item(index)))
	_log_toggle.pressed.connect(toggle_log)

	_log.bind(_translator)
	_log.set_fixed_filter("combat")
	_set_log_open(false)

	_refresh_items()
	_on_combat_changed()
	apply_texts()


## 전투 기록에 한 줄 남긴다. `message` 는 `{"key", "params"}` 다.
func add_log_message(message: Dictionary) -> void:
	_log.add_event({"category": "combat", "message": message})


## 서버 이벤트를 전투 기록에 넣을지 정한다.
##
## 전투 화면이 떠 있을 때의 `combat` 이벤트만 받는다. 굴림 줄도 늘 받는다(D3). 탐험 화면의
## 로그는 따로 모든 이벤트를 받으므로 그쪽 표시는 이것과 무관하다.
static func accepts_event(payload: Dictionary, screen_visible: bool) -> bool:
	return (screen_visible
		and Protocol.as_string(payload.get("category")) == "combat")


## 전투 직전 방 화면을 흐리게 한 배경. null 이면 단색이다.
func set_backdrop(texture: Texture2D) -> void:
	_stage.set_backdrop(texture)


## 거절·시간 초과로 보낸 행동이 끝났다. 잠금을 푼다.
func release_lock() -> void:
	_flow.release()
	_render()


## 서버가 대상을 찾지 못했다(`NOT_FOUND`, 조립 지점이 부른다). 공격 대상이면 이 전투에서
## 다시 고르지 않는다.
func forget_target(verb: String, target_id: String) -> void:
	if verb != CombatKeys.ATTACK:
		return
	_flow.forget(target_id)
	_render()


## 직전에 공격한 적. 전투가 바뀌거나 끝나면 비어 있다.
func selected_enemy() -> String:
	return _flow.last_target()


## 명령 상태 기계. 시험과 캡처가 쓴다.
func flow() -> CombatFlow:
	return _flow


## 클라이언트가 센 라운드. 시험이 쓴다.
func current_round() -> int:
	return _round


## Esc. 한 단계 뒤로 갔으면 참이다(라우터가 이 화면이 보일 때 안쪽 닫기로 부른다).
func handle_escape() -> bool:
	var moved := _flow.back()
	_render()
	return moved


func toggle_log() -> void:
	_set_log_open(not _log_open)


func apply_texts() -> void:
	if _translator == null:
		return
	_enemies_title.text = _translator.t("ui.combat.enemies")
	_allies_title.text = _translator.t("ui.combat.allies")
	_log_toggle.text = _translator.t("ui.combat.log")
	_names = CombatRounds.display_names(_state.combat, _translator)
	_render()


## 키보드(design 4.3). Esc 는 라우터가 `handle_escape` 로 넘긴다.
func _unhandled_key_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not (event is InputEventKey) or KeyBindings.is_typing(get_viewport()):
		return
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	var handled := true
	match key_event.physical_keycode if key_event.physical_keycode != KEY_NONE else key_event.keycode:
		KEY_UP, KEY_LEFT:
			_flow.move(-1)
			_render()
		KEY_DOWN, KEY_RIGHT:
			_flow.move(1)
			_render()
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			_apply(_flow.confirm())
		KEY_L:
			toggle_log()
		_:
			var verb := CombatKeys.verb_of_keycode(key_event.keycode)
			handled = not verb.is_empty()
			if handled:
				_apply(_flow.choose(verb))
	if handled:
		get_viewport().set_input_as_handled()


## 오른쪽 클릭은 어디서든 한 단계 뒤로.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var button: InputEventMouseButton = event
		if button.pressed and button.button_index == MOUSE_BUTTON_RIGHT:
			_back()
			accept_event()


func _back() -> void:
	_flow.back()
	_render()


func _apply(result: Dictionary) -> void:
	if result.has("send"):
		var pair := Protocol.as_array(result.get("send"))
		action_requested.emit(Protocol.as_string(pair[0]), Protocol.as_string(pair[1]), {})
	elif result.has("notice"):
		notice_requested.emit(Protocol.as_string(result.get("notice")), {})
	_render()


func _on_actor_pressed(combatant_id: String) -> void:
	_apply(_flow.pick_target(combatant_id))


func _on_actor_hovered(combatant_id: String) -> void:
	if _flow.hover_target(combatant_id):
		_render()


func _on_combat_changed() -> void:
	if _state == null:
		return
	_flow.apply_state(_state.combat, _my_id())
	if not _state.combat.is_empty():
		_round = _rounds.update(_state.combat)
	_names = CombatRounds.display_names(_state.combat, _translator)
	_render()


## 전투 중 쓸 수 있는 아이템만 같은 것끼리 묶어 담는다.
func _refresh_items() -> void:
	if _state == null:
		return
	var usable: Array = []
	for value: Variant in Protocol.as_array(_state.inventory.get("items")):
		var item: Dictionary = Protocol.as_dict(value)
		if Protocol.as_bool(item.get("is_usable")) and not Protocol.as_string(item.get("id")).is_empty():
			usable.append(item)
	_item_groups = Items.group(usable)
	var ids: Array[String] = []
	for group: Dictionary in _item_groups:
		ids.append(Protocol.as_string(Protocol.as_dict(group.get("item")).get("id")))
	_flow.set_items(ids)
	_render()


func _my_id() -> String:
	return Protocol.as_string(_state.player.get("id"))


func _render() -> void:
	if _state == null or _translator == null or _stage == null:
		return
	var combat := _state.combat
	var turn := Protocol.as_string(combat.get("current_turn"))
	var targets := _flow.targets()
	var cursor := _flow.current_target()
	_render_strip(combat, turn)
	_render_band(turn)
	_stage.show_actors(_stage_actors(combat), turn)
	_stage.show_cursor(cursor, targets)
	_enemies.show_rows(_rows(Protocol.as_array(combat.get("enemies")), turn, cursor, false), false)
	_allies.show_rows(_rows(Protocol.as_array(combat.get("allies")), turn, cursor, true), true)
	_commands.render(_flow, _item_groups, _translator, _name_of(turn))


func _render_strip(combat: Dictionary, turn: String) -> void:
	for child: Node in _strip.get_children():
		_strip.remove_child(child)
		child.queue_free()
	if combat.is_empty():
		return
	_strip.add_child(_chip(_translator.t("ui.combat.round", {"round": _round}), STRIP_NOW, false, true))
	var enemy_ids := _ids(Protocol.as_array(combat.get("enemies")))
	for value: Variant in Protocol.as_array(combat.get("turn_order")):
		var id := Protocol.as_string(value)
		var now := id == turn
		var colour := STRIP_ENEMY if enemy_ids.has(id) else STRIP_TEXT
		var chip := _chip(("▶ " if now else "") + _name_of(id), STRIP_NOW if now else colour, now, false)
		if not _is_alive(combat, id):
			chip.modulate = FALLEN
		_strip.add_child(chip)


func _chip(text: String, colour: Color, now: bool, plain: bool) -> Label:
	var chip := Label.new()
	chip.text = text
	chip.add_theme_color_override("font_color", colour)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.066, 0.05, 0.88)
	style.border_color = STRIP_BORDER_NOW if now else STRIP_BORDER
	style.set_border_width_all(2 if now else 1)
	style.set_corner_radius_all(12)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 2
	style.content_margin_bottom = 2
	if plain:
		style.border_color = STRIP_BORDER
	chip.add_theme_stylebox_override("normal", style)
	return chip


func _render_band(turn: String) -> void:
	var text := ""
	match _flow.stage:
		CombatFlow.Stage.WAIT:
			if not turn.is_empty() and not _state.combat.is_empty():
				text = _translator.t("ui.combat.turn_of", {"name": _name_of(turn)})
		CombatFlow.Stage.COMMAND:
			text = _translator.t("ui.combat.guide.command")
		CombatFlow.Stage.ITEMS:
			text = _translator.t("ui.combat.guide.item")
		CombatFlow.Stage.TARGET:
			text = _translator.t("ui.combat.guide.target",
				{"action": _translator.t("ui.combat.%s" % _flow.verb)})
	_band.text = text
	_band_panel.visible = not text.is_empty()


## 무대에 세울 참가자. 적 먼저, 그다음 우리 편.
func _stage_actors(combat: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var me := _my_id()
	for side: String in ["enemies", "allies"]:
		for value: Variant in Protocol.as_array(combat.get(side)):
			var combatant: Dictionary = Protocol.as_dict(value)
			var id := Protocol.as_string(combatant.get("id"))
			out.append({
				"id": id, "name": _name_of(id), "enemy": side == "enemies", "is_me": id == me,
				"alive": Protocol.as_bool(combatant.get("is_alive"), true),
				"entity": _entity_of(combatant, side == "enemies", id == me),
			})
	return out


## 그림을 고를 엔티티. 방 엔티티, 나, 참가자 종류 순으로 찾는다.
func _entity_of(combatant: Dictionary, enemy: bool, is_me: bool) -> Dictionary:
	var id := Protocol.as_string(combatant.get("id"))
	if is_me:
		return EntityGroups.self_entity(_state.player)
	var entity: Dictionary = Protocol.as_dict(_state.entities.get(id))
	if not entity.is_empty():
		return entity
	return {
		"id": id, "kind": Protocol.as_string(combatant.get("combatant_type"), ActionRules.KIND_MONSTER),
		"disposition": "hostile" if enemy else "", "name": combatant.get("name"),
	}


func _rows(combatants: Array, turn: String, cursor: String, allies: bool) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var me := _my_id()
	for value: Variant in combatants:
		var combatant: Dictionary = Protocol.as_dict(value)
		var id := Protocol.as_string(combatant.get("id"))
		var alive := Protocol.as_bool(combatant.get("is_alive"), true)
		var status := ""
		if not alive:
			status = _translator.t("ui.combat.fallen")
		elif Protocol.as_bool(combatant.get("is_defending")):
			status = _translator.t("ui.combat.defending")
		var stamina: Variant = null
		if allies and id == me:
			stamina = [Protocol.as_int(_state.player.get("stamina")), Protocol.as_int(_state.player.get("max_stamina"))]
		rows.append({
			"id": id, "name": _name_of(id), "alive": alive, "status": status, "stamina": stamina,
			"hp": Protocol.as_int(combatant.get("hp")), "max_hp": Protocol.as_int(combatant.get("max_hp"), 1),
			"cursor": id == cursor, "current": id == turn,
		})
	return rows


func _ids(combatants: Array) -> Array[String]:
	var ids: Array[String] = []
	for value: Variant in combatants:
		ids.append(Protocol.as_string(Protocol.as_dict(value).get("id")))
	return ids


func _is_alive(combat: Dictionary, combatant_id: String) -> bool:
	for side: String in ["enemies", "allies"]:
		for value: Variant in Protocol.as_array(combat.get(side)):
			var combatant: Dictionary = Protocol.as_dict(value)
			if Protocol.as_string(combatant.get("id")) == combatant_id:
				return Protocol.as_bool(combatant.get("is_alive"), true)
	return true


func _name_of(combatant_id: String) -> String:
	return Protocol.as_string(_names.get(combatant_id))


func _set_log_open(open: bool) -> void:
	_log_open = open
	# 펼치면 무대를 가리고 읽는다. 접힌 동안만 바탕이 비친다
	_log_panel.self_modulate.a = 1.0 if open else 0.88
	if open:
		_log_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
		_log_panel.offset_left = 8
		_log_panel.offset_top = 48
		_log_panel.offset_right = -8
		_log_panel.offset_bottom = -8
	else:
		_log_panel.anchor_left = 0.5
		_log_panel.anchor_right = 0.5
		_log_panel.anchor_top = 1.0
		_log_panel.anchor_bottom = 1.0
		_log_panel.offset_left = LOG_COLLAPSED.x
		_log_panel.offset_top = LOG_COLLAPSED.y
		_log_panel.offset_right = LOG_COLLAPSED.z
		_log_panel.offset_bottom = LOG_COLLAPSED.w


func _on_event_received(entry: Dictionary) -> void:
	if CombatScreen.accepts_event(entry, is_visible_in_tree()):
		_log.add_event(entry)


func _on_locale_changed(_locale: String) -> void:
	apply_texts()
