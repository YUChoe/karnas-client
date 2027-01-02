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
@onready var _turn_banner: CombatTurnBanner = %TurnBanner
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
var _playback: CombatPlayback = null
## 재생 줄이 비면 띄울 "전투 종료" 알림 뒤에 할 일. boot 가 `play_end` 로 맡긴다
var _pending_end := Callable()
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
## 이 전투에서 본 적의 방 엔티티. 전투가 끝나면 새 `room_info` 에 쓰러진 적이 없다. 그 뒤에 다시 그려도 그림이 남게 한다
var _seen_enemies: Dictionary = {}


func bind(state: GameStateStore, translator: TranslatorService) -> void:
	_state = state
	_translator = translator
	_playback = CombatPlayback.new(_play)

	_state.account_changed.connect(_log.clear)
	_state.combat_changed.connect(_on_combat_changed)
	_state.player_changed.connect(_render)  # 전투 중에 바꾼 내 장비. 서버는 소지품 다음에 내 모습을 보낸다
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
## 전투 화면이 떠 있거나 곧 열릴 때(진행 중인 전투, item 271)의 `combat` 이벤트만 받는다. 굴림 줄도 늘
## 받는다(D3). 탐험 화면의 로그는 따로 모든 이벤트를 받으므로 그쪽 표시는 이것과 무관하다.
static func accepts_event(payload: Dictionary, screen_visible: bool, combat: Dictionary = {}) -> bool:
	var running := not combat.is_empty() and not Protocol.as_bool(combat.get("is_over"))
	return (screen_visible or running) and Protocol.as_string(payload.get("category")) == "combat"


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
	_pending_end = done
	_play_pending_end()


## 재생 줄이 비어야 끝 알림을 띄운다. 밀린 행동 결과와 차례 표시가 알림과 겹치지 않게 한다.
func _play_pending_end() -> void:
	if not _pending_end.is_valid() or not _playback.is_idle():
		return
	var done := _pending_end
	_pending_end = Callable()
	_banner.clear_flash()
	_turn_banner.cancel()
	_end_notice.play(_translator.t("ui.combat.end.%s" % _feedback.outcome(_last_verb)), done)


func _process(delta: float) -> void:
	if _playback != null:
		_playback.advance(delta)
		_play_pending_end()


## "전투 종료" 알림. 시험이 쓴다.
func end_notice() -> CombatEndNotice:
	return _end_notice


## 클라이언트가 센 라운드. 시험이 쓴다.
func current_round() -> int:
	return _round


## 밀린 재생을 기다리지 않고 모두 그린다. 시험이 쓴다.
func settle() -> void:
	_playback.flush()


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
	var item := {"kind": "state", "snapshot": snapshot.duplicate(true), "at": Time.get_ticks_msec()}
	if snapshot.is_empty():
		_playback.flush()
		_play(item)
	else:
		_playback.push(item)


## 줄에서 나온 항목 하나를 그리고 다음 항목을 붙잡을 초를 돌려준다.
func _play(item: Dictionary) -> float:
	if Protocol.as_string(item.get("kind")) == "event":
		var entry := Protocol.as_dict(item.get("entry"))
		if Protocol.as_bool(item.get("accepted")):
			_log.add_event(entry)
		_on_combat_event(entry)
		return 0.0
	return _apply_state(Protocol.as_dict(item.get("snapshot")), Time.get_ticks_msec() - Protocol.as_int(item.get("at")))


func _apply_state(snapshot: Dictionary, lag_ms: int) -> float:
	var over := Protocol.as_bool(snapshot.get("is_over"))
	var announce := CombatPlayback.turn_started(_previous, snapshot)
	_flow.apply_state(snapshot, _my_id())
	# 끝 상태는 떠난 사람이 빠지고 순서가 줄어 라운드를 세지 않는다
	if not snapshot.is_empty() and not over:
		var counted := _rounds.update(snapshot)
		var server := CombatRounds.server_round(snapshot)
		_round = server if server > 0 else counted
	var combat_id := Protocol.as_string(snapshot.get("combat_id"))
	var started := not over and not combat_id.is_empty() and combat_id != Protocol.as_string(_previous.get("combat_id"))
	_view = CombatRounds.ended_view(snapshot, _previous) if over else snapshot
	_strip.sync_clock(_view, lag_ms)
	_names = CombatRounds.display_names(_view, _translator)
	if started:
		_on_combat_started(snapshot)
	_pop_hp_changes(snapshot)
	_previous = snapshot.duplicate(true)
	_render()
	if over or snapshot.is_empty():
		_turn_banner.cancel()
	var who := _name_of(Protocol.as_string(snapshot.get("current_turn")))
	if not announce or who.is_empty():
		return 0.0
	_turn_banner.play(_translator.t("ui.combat.turn_banner", {"name": who}))
	return CombatTurnBanner.SECONDS


## 새 전투. 기록 칸은 앞 전투의 줄을 비우고(item 307), 끝 알림이 떠 있었으면 거두고 시작 띠를 띄운다.
func _on_combat_started(snapshot: Dictionary) -> void:
	if _feedback.begin(snapshot):
		_log.clear()
	_seen_enemies.clear()
	_pending_end = Callable()
	_end_notice.cancel()
	_banner.clear_flash()
	_last_verb = ""
	var enemies := Protocol.as_array(snapshot.get("enemies"))
	if not enemies.is_empty():
		var first := _translator.pick(Protocol.as_dict(enemies[0]).get("name"))
		var text := (_translator.t("ui.combat.band.start", {"name": first}) if enemies.size() == 1
			else _translator.t("ui.combat.band.start_many", {"name": first, "count": enemies.size() - 1}))
		_banner.flash(text, BAND_START_SECONDS, true)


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
	var cursor := _flow.current_target()
	var actors := _stage_actors(combat)
	_strip.show_turns(combat, turn, _round, actors, _translator)
	_render_band(turn)
	_stage.show_actors(actors, turn)
	_stage.show_cursor(cursor, _flow.targets())
	var marks := {"turn": turn, "cursor": cursor, "me": _my_id()}
	_enemies.show_rows(CombatRoster.build_rows(Protocol.as_array(combat.get("enemies")), marks, _names, {}, _translator), false)
	_allies.show_rows(CombatRoster.build_rows(Protocol.as_array(combat.get("allies")), marks, _names, _state.player, _translator), true)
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
	var entity: Dictionary = Protocol.as_dict(_state.entities.get(id, _seen_enemies.get(id)))
	if enemy and not entity.is_empty():
		_seen_enemies[id] = entity
	if entity.is_empty():
		entity = {
			"id": id, "kind": Protocol.as_string(combatant.get("combatant_type"), ActionRules.KIND_MONSTER),
			"disposition": "hostile" if enemy else "", "name": combatant.get("name"),
		}
	if combatant.get("look") is Dictionary:
		entity = entity.duplicate()
		# 서버는 빈 `gear_look`·`portrait` 를 싣지 않는다. 전투 중에는 방 알림도 오지 않아 방 엔티티의 것은 바꾸기 전 모습이다
		entity.merge({"look": combatant.get("look"), "gear_look": Protocol.as_dict(combatant.get("gear_look")),
			"portrait": combatant.get("portrait")}, true)
	return entity


func _name_of(combatant_id: String) -> String:
	return Protocol.as_string(_names.get(combatant_id))


func _set_log_open(open: bool) -> void:
	_log_open = open
	CombatStage.layout_log(_log_panel, _log, open)


func _on_event_received(entry: Dictionary) -> void:
	if Protocol.as_string(entry.get("category")) == "combat":
		_playback.push({
			"kind": "event", "entry": entry,
			"accepted": CombatScreen.accepts_event(entry, is_visible_in_tree(), _state.combat),
		})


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
			# 같은 이름 몹은 참가자 id 로 "작은 쥐 A" 처럼 구별한다. id 가 없거나 모르면 서버 이름 그대로다
			var actor := _name_of(Protocol.as_string(params.get("actor_id")))
			_banner.flash(_translator.t("ui.combat.band.action", {
				"actor": actor if not actor.is_empty() else _translator.pick(params.get("actor")),
				"weapon": _translator.pick(params.get("weapon")),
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
