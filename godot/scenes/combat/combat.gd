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

const LOG_COLLAPSED := Vector4(-250, -150, 250, -8)
const POP_DAMAGE := Color("ffe1d9")
const POP_CRITICAL := Color("ffd166")
const POP_HEAL := Color("9be39b")
const POP_MISS := Color("c9d6e3")
const BAND_ACTION_SECONDS := 1.4
const BAND_START_SECONDS := 0.8

@onready var _stage: CombatStage = %Stage
@onready var _strip: CombatTurnStrip = %TurnStrip
@onready var _banner: CombatBanner = %BandPanel
@onready var _end_notice: CombatEndNotice = %EndNotice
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
## 피드백(데미지 숫자, 빗나감)과 끝 판정
var _feedback := CombatFeedback.new()
## 직전 `combat_state`. HP 차이를 낸다
var _previous: Dictionary = {}
## 마지막으로 보낸 행동. 도주로 끝났는지 본다
var _last_verb := ""
## 그리는 상태. 보통은 `combat_state` 그대로이고 끝 상태만 `_ended_view` 다
var _view: Dictionary = {}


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


## 전투가 끝났다(`is_over`, boot 가 부른다). "전투 종료" 알림을 짧게 띄우고 `done` 을 부른다(D4).
func play_end(done: Callable) -> void:
	_banner.clear_flash()
	_end_notice.play(_translator.t("ui.combat.end.%s" % _feedback.outcome(_last_verb)), done)


## "전투 종료" 알림. 시험이 쓴다.
func end_notice() -> CombatEndNotice:
	return _end_notice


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
	_names = CombatRounds.display_names(_view, _translator)
	_render()


## "전투 종료" 알림 중에는 아무 키나 클릭으로 바로 넘긴다.
func _input(event: InputEvent) -> void:
	if not _end_notice.is_playing() or not is_visible_in_tree():
		return
	if (event is InputEventKey or event is InputEventMouseButton) and event.is_pressed() and not event.is_echo():
		_end_notice.skip()
		get_viewport().set_input_as_handled()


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
		_last_verb = Protocol.as_string(pair[0])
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
	var snapshot := _state.combat
	var over := Protocol.as_bool(snapshot.get("is_over"))
	_flow.apply_state(snapshot, _my_id())
	# 끝 상태는 떠난 사람이 빠지고 순서가 줄어 라운드를 세지 않는다
	if not snapshot.is_empty() and not over:
		var counted := _rounds.update(snapshot)
		var server := CombatRounds.server_round(snapshot)
		_round = server if server > 0 else counted
	var combat_id := Protocol.as_string(snapshot.get("combat_id"))
	var started := not over and not combat_id.is_empty() and combat_id != Protocol.as_string(_previous.get("combat_id"))
	_view = _ended_view(snapshot) if over else snapshot
	_strip.sync_clock(_view)
	_names = CombatRounds.display_names(_view, _translator)
	if started:
		_on_combat_started(snapshot)
	_pop_hp_changes(snapshot)
	_previous = snapshot.duplicate(true)
	_render()


## 끝 상태(`is_over`)의 보이는 모습. 떠나는 사람(나)은 참가자 목록에서 빠져 오므로 직전 상태의
## 참가자로 채우고, 차례는 비운다. "전투 종료" 알림 동안 무대가 비지 않게 한다.
func _ended_view(snapshot: Dictionary) -> Dictionary:
	var view := snapshot.duplicate(true)
	view["current_turn"] = ""
	if Protocol.as_string(_previous.get("combat_id")) != Protocol.as_string(snapshot.get("combat_id")):
		return view
	for side: String in ["enemies", "allies"]:
		var listed: Array = Protocol.as_array(view.get(side)).duplicate()
		var ids: Array[String] = []
		for value: Variant in listed:
			ids.append(Protocol.as_string(Protocol.as_dict(value).get("id")))
		for value: Variant in Protocol.as_array(_previous.get(side)):
			if not ids.has(Protocol.as_string(Protocol.as_dict(value).get("id"))):
				listed.append(value)
		view[side] = listed
	return view


## 새 전투. 끝 알림이 떠 있었으면 거두고 시작 띠를 띄운다.
func _on_combat_started(snapshot: Dictionary) -> void:
	_feedback.begin(snapshot)
	_end_notice.cancel()
	_banner.clear_flash()
	_last_verb = ""
	var enemies := Protocol.as_array(snapshot.get("enemies"))
	if not enemies.is_empty():
		var first := Protocol.as_string(Protocol.as_dict(enemies[0]).get("id"))
		_banner.flash(_translator.t("ui.combat.band.start", {"name": _name_of(first)}), BAND_START_SECONDS, true)


## 직전 상태와 HP 가 달라진 참가자 위에 숫자를 띄운다. 이벤트(`target_id`)로 이미 띄운 피해는
## 빼고, 회복(초록)과 id 없는 피해만 여기서 띄운다.
func _pop_hp_changes(snapshot: Dictionary) -> void:
	for change: Dictionary in CombatFeedback.hp_changes(_previous, snapshot):
		var id := Protocol.as_string(change.get("id"))
		var amount := Protocol.as_int(change.get("amount"))
		if amount < 0 and _feedback.covered(id):
			continue
		if amount > 0:
			_stage.pop(id, "+%d" % amount, POP_HEAL)
		else:
			var hit := _feedback.take_hit(-amount, Protocol.as_bool(change.get("dead")))
			var critical := Protocol.as_bool(hit.get("critical"))
			_stage.pop(id, str(Protocol.as_int(hit.get("damage"))), POP_CRITICAL if critical else POP_DAMAGE, critical)
	_feedback.clear_hits()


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
	var combat := _view
	var turn := Protocol.as_string(combat.get("current_turn"))
	var targets := _flow.targets()
	var cursor := _flow.current_target()
	_strip.show_turns(combat, turn, _round, _names, _translator)
	_render_band(turn)
	_stage.show_actors(_stage_actors(combat), turn)
	_stage.show_cursor(cursor, targets)
	_enemies.show_rows(_rows(Protocol.as_array(combat.get("enemies")), turn, cursor, false), false)
	_allies.show_rows(_rows(Protocol.as_array(combat.get("allies")), turn, cursor, true), true)
	_commands.render(_flow, _item_groups, _translator, _name_of(turn))


func _render_band(turn: String) -> void:
	var text := ""
	match _flow.stage:
		CombatFlow.Stage.WAIT:
			if not turn.is_empty() and not _view.is_empty():
				text = _translator.t("ui.combat.turn_of", {"name": _name_of(turn)})
		CombatFlow.Stage.COMMAND:
			text = _translator.t("ui.combat.guide.command")
		CombatFlow.Stage.ITEMS:
			text = _translator.t("ui.combat.guide.item")
		CombatFlow.Stage.TARGET:
			text = _translator.t("ui.combat.guide.target",
				{"action": _translator.t("ui.combat.%s" % _flow.verb)})
	_banner.show_guide(text)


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


## 그림을 고를 엔티티. 나, 방 엔티티, 참가자 종류 순으로 찾는다. 외형은 참가자 `look`·`gear_look` 을 먼저 쓴다.
## 먼저 전투에 들어가 방 목록에서 빠진 동료도 외형으로 그리기 위해서다. 옛 서버면 방 엔티티의 것이다
func _entity_of(combatant: Dictionary, enemy: bool, is_me: bool) -> Dictionary:
	var id := Protocol.as_string(combatant.get("id"))
	if is_me:
		return EntityGroups.self_entity(_state.player)
	var entity: Dictionary = Protocol.as_dict(_state.entities.get(id))
	if entity.is_empty():
		entity = {
			"id": id, "kind": Protocol.as_string(combatant.get("combatant_type"), ActionRules.KIND_MONSTER),
			"disposition": "hostile" if enemy else "", "name": combatant.get("name"),
		}
	if combatant.get("look") is Dictionary:
		entity = entity.duplicate()
		entity["look"] = combatant.get("look")
	if combatant.get("gear_look") is Dictionary:
		entity = entity.duplicate()
		entity["gear_look"] = combatant.get("gear_look")
	return entity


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
		rows.append(_row(combatant, id, alive, status, allies and id == me, turn, cursor))
	return rows


## 한 행. 기력은 우리 편만이고, 나는 자주 오는 `player_state` 값을, 동료는 참가자의
## `stamina`·`max_stamina`(D6)를 쓴다. 값이 없으면(몬스터, 접속 끊김, 옛 서버) 비운다.
func _row(combatant: Dictionary, id: String, alive: bool, status: String, is_me: bool, turn: String,
		cursor: String) -> Dictionary:
	var source := _state.player if is_me else combatant
	var player := Protocol.as_string(combatant.get("combatant_type"), "player") == "player"
	var stamina: Variant = null
	if player and source.get("stamina") != null and source.get("max_stamina") != null:
		stamina = [Protocol.as_float(source.get("stamina")), Protocol.as_float(source.get("max_stamina"))]
	return {
		"id": id, "name": _name_of(id), "alive": alive, "status": status, "stamina": stamina,
		"hp": Protocol.as_int(combatant.get("hp")), "max_hp": Protocol.as_int(combatant.get("max_hp"), 1),
		"cursor": id == cursor, "current": id == turn,
	}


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
	if Protocol.as_string(entry.get("category")) == "combat":
		_on_combat_event(entry)


## 행동 이름 띠와 빗나감 글자(design 6장). 로그 줄은 서버 문구 그대로다.
func _on_combat_event(entry: Dictionary) -> void:
	var message := Protocol.as_dict(entry.get("message"))
	var key := Protocol.as_string(message.get("key"))
	var params := Protocol.as_dict(message.get("params"))
	_feedback.note_event(key, params)
	_stage.note_event(key, params)
	var pop := CombatFeedback.event_pop(key, params)
	if not pop.is_empty():
		_pop_event(pop)
		return
	match key:
		"combat.attack_swing":
			_banner.flash(_translator.t("ui.combat.band.action", {
				"actor": _translator.pick(params.get("actor")), "weapon": _translator.pick(params.get("weapon")),
			}), BAND_ACTION_SECONDS)
		"combat.miss", "combat.miss.self":
			var target := CombatFeedback.miss_target(_state.combat, _translator.pick(params.get("actor")),
				key == "combat.miss.self", _flow.last_target(), _translator.pick)
			if not target.is_empty():
				_stage.pop(target, _translator.t("ui.combat.miss"), POP_MISS)


## 이벤트의 `target_id` 위에 숫자나 "빗나감" 을 띄운다.
func _pop_event(pop: Dictionary) -> void:
	var id := Protocol.as_string(pop.get("id"))
	match Protocol.as_string(pop.get("kind")):
		"miss":
			_stage.pop(id, _translator.t("ui.combat.miss"), POP_MISS)
		"critical":
			_stage.pop(id, str(Protocol.as_int(pop.get("damage"))), POP_CRITICAL, true)
		_:
			_stage.pop(id, str(Protocol.as_int(pop.get("damage"))), POP_DAMAGE)


func _on_locale_changed(_locale: String) -> void:
	apply_texts()
