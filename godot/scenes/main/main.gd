class_name MainScreen
extends VBoxContainer

## 탐험 화면. HUD / MainArea / 로그 / 말하기 줄 넷으로 나눈다(UI/UX tasks 3.2).
##
## MainArea 는 아이소 화면과 목록 패널, 또는 옛 서버용 목록형 화면을 담는다. 대화 모달은 그 아래쪽과
## 로그를 덮는다(`DialogueLayout`). 방 이름은 표시하지 않는다. `rooms` 테이블에 이름 컬럼이 없다.
##
## 하위 패널은 각자 자기 표시만 담당하고 송신은 이 화면이 모아서 한다. 패널이
## 네트워크 계층을 알지 않게 한다. 아이소 화면과 대화 모달은 `move_to`·대화 선택을
## 직접 보낸다(그 거절을 스스로 받는다).

signal settings_requested()
signal inventory_requested()
signal status_requested()
## 치장 상점(서버 wallet spec)
signal shop_requested()
## 조립 지점의 알림 영역에 문구를 띄운다
signal notice_requested(key: String, params: Dictionary)
## 제단의 "재물 바치기" 를 눌렀다. 바치기 모달(`OfferEntry`)이 연다
signal offer_requested(altar_id: String)
## 나가는 빛의 "굴에서 나가기" 를 눌렀다. 던전 표시줄(`DungeonBar`)이 보내고 확인을 묻는다
signal leave_requested()

const VERB_MOVE := ExitsPad.VERB_MOVE
const VERB_ENTER := ExitsPad.VERB_ENTER
const VERB_EMOTE := "emote"
const LABEL_CHAT := "chat"
## 입장 때 방 설명을 남기는 로그 분류. "전체" 탭에만 보인다
const CHANNEL_ROOM := "room"
## 이동 안내·거절을 남기는 로그 분류. "전체" 탭에만 보인다
const CHANNEL_MOVEMENT := "movement"

@onready var _description: Label = %DescriptionLabel
@onready var _settings: Button = %SettingsButton
@onready var _inventory: Button = %InventoryButton
@onready var _status: Button = %StatusButton
@onready var _shop: Button = %ShopButton
@onready var _area: MainArea = %MainArea
@onready var _minimap: Minimap = %Minimap
@onready var _exits: ExitsPad = %ExitsPad
## 휴식 토글. 쉬는 중이면 일어서기, 아니면 쉬기. 대화 중에는 끈다. 출구 버튼과 함께
## 미니맵 아래에 둔다(이슈 #46). 자리는 `MainArea` 가 배치마다 옮긴다
@onready var _rest: Button = %RestButton
## HP·기력 막대와 Condition_Text 꼬리표
@onready var _vitals: HudVitals = %HudVitals
## 방의 생물 전부. 사람·동물·적·다른 플레이어를 한 목록에 쌓는다. 종류는
## 버튼 아이콘이 알려준다
@onready var _creatures: EntityZone = %CreatureZone
@onready var _objects: EntityZone = %ObjectsZone
## 생물 묶음과 물건 묶음 사이의 구분선. 둘 다 보일 때만 그린다(목록형 화면)
@onready var _group_separator: HSeparator = %GroupSeparator
@onready var _popover: ActionPopover = %ActionPopover
@onready var _modal: DialogueModal = %DialogueModal
@onready var _social: SocialBar = %SocialBar
@onready var _log: EventLog = %EventLog
@onready var _chat: ChatBar = %ChatBar
## 방을 옮길 때 가운데 영역을 덮었다 걷는다
@onready var _wipe: RoomWipe = %RoomWipe
## 9x9 아이소 화면. 서버가 `room_cells` 를 알리고 레이아웃이 있을 때만 보인다
@onready var _room_view: RoomView = %RoomView

var _state: GameStateStore = null
var _translator: TranslatorService = null
var _sender: ActionSender = null
var _nav_busy := false
## 화면 전체를 덮는 상태 모달이 열려 있다(`StatusEntry`). 뒤 화면의 키 입력을 막는다
var status_open := false
## 화면 전체를 덮는 기록 모달이 열려 있다(`JournalEntry`). 같은 이유로 키 입력을 막는다
var journal_open := false
## 선택한 대상. 비어 있으면 선택 없음. 목록과 아이소가 함께 쓴다
var _selected_id := ""
## 마지막으로 그린 자신의 휴식 여부
var _self_resting := false
## 방 설명을 로그에 남긴 방. 같은 방의 `look` 재동기화에 다시 남기지 않는다
var _described_room := ""
## 보낸 행동을 로그 줄로 바꾼다
var _action_log := ActionLog.new()


func _ready() -> void:
	_settings.pressed.connect(func() -> void: settings_requested.emit())
	_inventory.pressed.connect(func() -> void: inventory_requested.emit())
	_status.pressed.connect(func() -> void: status_requested.emit())
	_shop.pressed.connect(func() -> void: shop_requested.emit())
	_exits.move_requested.connect(_send_move)
	_wipe.target = _area
	_rest.pressed.connect(func() -> void: _sender.send_action(RestRules.verb_for(_state.player)))
	# 두 줄이 된 감정 표현과 대화 중의 채팅 줄 몫은 로그 본문이 내준다. 가운데 영역 높이는 그대로다
	_log.yield_height_to(_social, _chat, _modal)


## map_scope: 접속 프로파일. 지도 기억을 프로파일별로 나눠 개발 서버(DB 사본)의
## 기억이 상용 서버 기억에 섞이지 않게 한다.
func bind(
	state: GameStateStore, translator: TranslatorService, sender: ActionSender,
	map_scope: String = "", config: ClientConfig = null
) -> void:
	_wipe.config = config
	_state = state
	_translator = translator
	_sender = sender

	_state.account_changed.connect(_on_account_changed)
	_state.player_changed.connect(_on_player_changed)
	_state.room_changed.connect(_on_room_changed)
	_state.time_of_day_changed.connect(func() -> void: _minimap.show_time(_state.time_of_day))
	_state.self_walk_stopped.connect(_on_self_stopped)
	_state.entities_changed.connect(_on_entities_changed)
	_state.chat_received.connect(_log.add_chat)
	_state.event_received.connect(_log.add_event)
	_state.entity_entered.connect(_on_entity_entered)
	_state.entity_left.connect(_on_entity_left)
	_translator.locale_changed.connect(_on_locale_changed)
	_sender.request_settled.connect(_on_request_settled)
	_sender.request_timed_out.connect(_on_request_timed_out)
	_sender.action_sent.connect(_on_action_sent)

	_area.bind(_translator)
	_minimap.bind(_translator)
	_minimap.set_scope(map_scope)
	# 제목을 달지 않는다. 종류는 버튼 아이콘으로 갈린다
	_creatures.bind("", _translator)
	_objects.bind("", _translator)
	_popover.bind(_translator)
	_social.bind(_translator)
	_log.bind(_translator)
	_chat.bind(_translator)
	_modal.bind(_state, _translator, _sender)
	DialogueLayout.attach(self, _translator)
	_vitals.bind(_state, _translator)
	_vitals.condition_logged.connect(_on_condition_logged)

	for zone: EntityZone in [_creatures, _objects]:
		zone.entity_selected.connect(_on_entity_selected)
		zone.entity_activated.connect(_on_entity_activated)
	_room_view.bind(_state, _translator, _sender)
	(%TorchButton as TorchButton).bind(_state, _translator, _sender, func() -> bool: return _room_view.keys_enabled)
	_room_view.sight.changed.connect(_refresh_lists)
	_room_view.notice_requested.connect(log_movement_notice)
	_room_view.entity_selected.connect(_on_entity_selected)
	_room_view.entity_activated.connect(_on_entity_activated)
	_room_view.exit_requested.connect(func(direction: String) -> void: _send_move(VERB_MOVE, {"direction": direction}))
	_room_view.passage_requested.connect(_send_move.bind(VERB_ENTER, {}))

	_popover.action_requested.connect(_on_popover_action)
	_popover.item_required.connect(_on_popover_item_required)
	_popover.closed.connect(_clear_selection)
	_modal.open_changed.connect(on_overlay_changed)
	_modal.transcript_opened.connect(_log.begin_transcript)
	_modal.transcript_closed.connect(_log.add_transcript)
	_social.verb_requested.connect(_on_social_verb)
	_social.emote_requested.connect(_on_emote_requested)
	_log.filter_changed.connect(func(channel: String) -> void: _chat.set_active(EventLog.allows_chat(channel)))
	_chat.set_active(EventLog.allows_chat(_log.current_filter()))
	_chat.message_submitted.connect(_on_chat_submitted)
	_chat.target_missing.connect(func() -> void: notice_requested.emit("ui.chat.pick_target", {}))

	apply_texts()
	_on_player_changed()
	_show_room()
	_on_entities_changed()


func apply_texts() -> void:
	if _translator == null:
		return
	_settings.text = _translator.t("ui.settings.title")
	_inventory.text = _translator.t("ui.inventory.open")
	_status.text = _translator.t("ui.status.open")
	_shop.text = _translator.t("ui.shop.open")
	_exits.apply_texts(_translator)
	_area.apply_texts()
	_refresh_rest()
	_minimap.apply_texts()
	_creatures.apply_texts()
	_objects.apply_texts()


## 미니맵 현재 칸의 맥박. 설정 화면이 바꾼다.
func set_minimap_pulse(enabled: bool) -> void:
	_minimap.set_pulse(enabled)


## Esc. 가장 위에 있는 것부터 닫는다: 대화 모달 → 팝오버 → 목록 패널.
## 닫은 것이 있으면 참이다. 없으면 화면 라우터가 다음을 정한다.
func handle_escape() -> bool:
	if _modal.handle_escape():
		return true
	if _popover.visible:
		_clear_selection()
		return true
	if _area.is_panel_open():
		_area.set_panel_open(false)
		return true
	return false


## 말하기를 연다. 채팅은 로그 "대화" 탭에서만 받으므로 그 탭으로 바꾸고 입력 칸에
## 초점을 둔다.
func open_speak() -> void:
	_log.select_filter(EventLog.CHANNEL_CHAT)
	_chat.focus_message()


## V 는 목록 패널(아이소, 모달이 닫혀 있을 때), Enter 는 말하기. 문자 입력 중에는 받지 않는다.
func _unhandled_key_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or KeyBindings.is_typing(get_viewport()):
		return
	if event.is_action_pressed(KeyBindings.TOGGLE_LIST):
		if not _area.is_iso() or _area.overlay_open():
			return
		_area.toggle_panel()
	elif event.is_action_pressed(KeyBindings.SPEAK):
		open_speak()
	else:
		return
	get_viewport().set_input_as_handled()


## 모달(대화·소지품)이 열리면 팝오버를 닫고 뒤 화면의 키 입력(방향키, 지도 M)을 막는다.
## 마우스는 모달의 막이 막는다. 소지품 모달은 `InventoryEntry` 가 잇는다.
func on_overlay_changed(open: bool) -> void:
	if open:
		_clear_selection()
	_room_view.keys_enabled = not _area.overlay_open() and not status_open and not journal_open
	_minimap.keys_enabled = _room_view.keys_enabled
	_modal.set_covered(_area.overlay_open(_modal) or status_open or journal_open)


## 다른 계정으로 들어왔다. 앞 계정의 기록, 쓰다 만 채팅, 도착을 기다리던 이동을 버린다.
func _on_account_changed() -> void:
	_log.clear()
	_chat.reset()
	_action_log.forget_moves()
	_described_room = ""


func _on_player_changed() -> void:
	if _state == null:
		return

	_social.set_following(not Protocol.as_string(_state.player.get("following")).is_empty())
	_minimap.set_account(Protocol.as_string(_state.player.get("id")))
	_refresh_rest()
	# 자신의 칸은 room_info 와 player_state 가 바꾼다
	_room_view.refresh_entities()
	# 자신의 "쉬는 중" 표시는 player_state 에서 온다. 휴식 틱마다 오므로 바뀔 때만 다시 그린다
	var resting := Protocol.as_bool(_state.player.get("resting"))
	if resting != _self_resting:
		_self_resting = resting
		_on_entities_changed()


## 휴식 버튼 글자와 활성. 결과는 서버의 `player_state.resting` 으로만 바뀐다.
func _refresh_rest() -> void:
	if _state == null or _translator == null:
		return
	_rest.text = _translator.t(RestRules.label_key(_state.player))
	_rest.disabled = RestRules.disabled(_state.player)


## 문턱을 넘나든 상태 서술. 수치 없이 `system` 분류로 남긴다(design 상태 표시 절).
func _on_condition_logged(key: String) -> void:
	_log.add_event({"category": "system", "message": {"key": key}})


func _refresh_room() -> void:
	if _state == null or _translator == null:
		return

	if _state.room.is_empty():
		_description.text = ""
		_minimap.clear_room()
		_refresh_exits()
		return

	var description := _translator.pick(_state.room.get("description"))
	_description.text = (description if not description.is_empty()
		else _translator.t("ui.room.no_description"))

	_refresh_exits()
	_minimap.show_room(_state.room, _state.nearby_rooms, _state.nearby_radius,
		_state.time_of_day)


func _refresh_exits() -> void:
	_exits.refresh(_state.room, _nav_busy)


func _on_entities_changed() -> void:
	if _state == null:
		return
	_room_view.refresh_entities()
	_refresh_lists()


## 두 목록과 선택. 어두워서 보이지 않는 것은 뺀다(`RoomSight`)
func _refresh_lists() -> void:
	var seen := _room_view.sight.seen_entities()
	var groups := EntityGroups.list_order(seen, _state.player)
	_creatures.set_entities(groups["creatures"], Protocol.as_string(_state.player.get("id")), _state.market_enabled())
	_objects.set_entities(groups["objects"])
	# 두 묶음이 모두 보일 때만 구분선을 그린다. 한쪽이 비면 묶음째 숨어 선만 남는다
	_group_separator.visible = _creatures.visible and _objects.visible
	_area.panel().set_counts(_creatures.entity_count(), _objects.entity_count())
	_chat.set_targets(ChatBar.room_targets(_state, _translator))

	# 대상이 방에서 사라지거나 어둠에 묻히면 선택을 푼다
	if not _selected_id.is_empty() and not seen.has(_selected_id):
		_clear_selection()
	else:
		_apply_selection()
		if _popover.visible:
			var entity: Dictionary = Protocol.as_dict(_state.entities.get(_selected_id))
			_popover.refresh_target(entity, verbs_for(entity))
			_area.keep_popover(_selected_id)


## 방에 누가 들어왔다. 플레이어만 남긴다. 몬스터 로밍까지 남기면 읽을 수 없다.
func _on_entity_entered(entity: Dictionary) -> void:
	_log_room_change(entity, "ui.room.player_entered", "arrive")


func _on_entity_left(entity: Dictionary) -> void:
	_log_room_change(entity, "ui.room.player_left", "leave")


## 입장·퇴장 문구 스킨이 있으면 그 문장이다(서버 wallet R5.1)
func _log_room_change(entity: Dictionary, key: String, which: String) -> void:
	if Protocol.as_string(entity.get("kind")) != ActionRules.KIND_PLAYER or _translator == null:
		return
	# 이동이므로 `movement` 로 분류한다. 대화 탭에 섞이지 않는다
	_log.add_event({"category": CHANNEL_MOVEMENT,
		"message": Appearance.room_change_message(entity, key, which, _translator)})


func _on_room_changed() -> void:
	# 새 방 정보가 곧 이동 완료 신호다. 성공한 액션에는 seq 가 실려 오지 않는다.
	_nav_busy = false
	_log_action(_action_log.on_room_changed(_state.room))
	# 방이 바뀌었으면 다 덮인 뒤에 새 방을 그린다. 따라가기·부활도 같다
	_wipe.show_room(Protocol.as_string(_state.room.get("id")), _show_room)


## 새 방을 그리고 배치를 정한다. 아이소에서는 방 설명이 접힌 패널 안에 있으므로
## 입장 때 로그에 한 줄 남긴다(아이소 design 9.4).
func _show_room() -> void:
	_clear_selection()
	_refresh_room()
	_room_view.show_room()
	_area.set_iso(_room_view.visible)
	var room_id := Protocol.as_string(_state.room.get("id")) if _state != null else ""
	if _area.is_iso() and not room_id.is_empty() and room_id != _described_room:
		_described_room = room_id
		_log.add_text(CHANNEL_ROOM, _state.room.get("description"))


func _on_entity_selected(entity_id: String) -> void:
	var entity: Dictionary = Protocol.as_dict(_state.entities.get(entity_id))
	if entity.is_empty():
		return

	_selected_id = entity_id
	_apply_selection()
	_popover.show_target(entity, verbs_for(entity))
	_area.place_popover(entity_id)


## 더블클릭. 고르고 그 대상의 기본 동작을 팝오버 버튼과 같은 길로 누른다(확인 창 포함).
func _on_entity_activated(entity_id: String) -> void:
	_on_entity_selected(entity_id)
	if _selected_id == entity_id:
		_popover.activate()


func verbs_for(entity: Dictionary) -> Array[String]:
	var items := Protocol.as_array(_state.inventory.get("items"))
	return ActionRules.for_room_entity(entity, {"has_inventory_items": not items.is_empty(),
		"self_id": Protocol.as_string(_state.player.get("id")), "market_enabled": _state.market_enabled()})


func _apply_selection() -> void:
	for zone: EntityZone in [_creatures, _objects]:
		zone.set_selected(_selected_id)
	_room_view.set_selected(_selected_id)


func _clear_selection() -> void:
	_selected_id = ""
	_popover.clear()
	_apply_selection()


func _on_popover_action(verb: String, target_id: String) -> void:
	if verb == ActionRules.DUNGEON_LEAVE:
		leave_requested.emit()
	elif _sender != null:
		_sender.send_action(verb, target_id)


func _on_popover_item_required(verb: String) -> void:
	if verb == ActionRules.OFFER:
		offer_requested.emit(_popover.target_id())
		return
	notice_requested.emit("ui.action.needs_item", {})


## 갈 수 없는 칸 안내를 로그 "전체" 에 남긴다. 알림 줄은 화면 맨 아래 따로 떠서 이동
## 결과를 읽는 로그와 눈이 갈린다(이슈 #45).
func log_movement_notice(key: String, params: Dictionary = {}) -> void:
	_log.add_event({"category": CHANNEL_MOVEMENT, "message": {"key": key, "params": params}})


## 게임 행동의 거절·안내를 로그 "전체" 에 남긴다(item 79). 조립 지점이 탐험 화면이 떠
## 있을 때 부른다(`RejectionPolicy.sink_for`).
func log_notice(key: String, params: Dictionary = {}) -> void:
	_log.add_event({"category": "system", "message": {"key": key, "params": params}})


## 서버가 적용 불가라고 답한 동사를 팝오버에서 지운다. 오류로 표시하지 않는다.
func on_not_applicable(verb: String, target_id: String) -> void:
	if target_id.is_empty() or target_id != _popover.target_id():
		return
	_popover.remove_verb(verb)


## 이동을 보내고 출구 버튼을 막는다. 옛 방을 덮기 시작한다.
func _send_move(verb: String, params: Dictionary) -> void:
	if _sender == null:
		return
	_nav_busy = true
	_refresh_exits()
	# 아이소에서는 출구 칸까지 걸어간다(2단계 서버). 방이 바뀔 때 덮는다
	if not _room_view.visible:
		_wipe.cover()
	_wipe.track(_sender.send_action(verb, "", params))


func _on_social_verb(verb: String) -> void:
	if _sender != null:
		_sender.send_action(verb)


func _on_emote_requested(emote_id: String) -> void:
	if _sender != null:
		_sender.send_action(VERB_EMOTE, "", {"emote_id": emote_id})


func _on_chat_submitted(channel: String, message: String, to: String) -> void:
	if _sender == null:
		return
	var fields: Dictionary = {"channel": channel, "message": message}
	if channel == Protocol.CHAT_WHISPER:
		fields["to"] = to
	_sender.send_request(Protocol.CHAT, fields, LABEL_CHAT)


func _on_request_settled(seq: int, label: String, _message_type: String) -> void:
	_action_log.forget(seq)
	_release_nav(seq, label)


func _on_request_timed_out(seq: int, label: String) -> void:
	_action_log.forget(seq)
	_release_nav(seq, label)


func _on_action_sent(seq: int, verb: String, target: String, params: Dictionary) -> void:
	_log_action(_action_log.on_sent(seq, verb, target, params, _state))


## 내가 한 행동을 "전체" 탭에 남긴다. 거절 사유는 조립 지점이 `log_notice` 로 남긴다.
func _log_action(message: Dictionary) -> void:
	if not message.is_empty():
		_log.add_event({"category": ActionLog.CHANNEL, "message": message})


## 출구까지 걷다 멈췄다(막힘·기력 부족). 출구 버튼을 바로 되살린다.
func _on_self_stopped() -> void:
	_action_log.forget_moves()
	_release_nav(0, VERB_MOVE)


## 거절이나 무응답으로 끝난 이동은 버튼을 되살린다.
func _release_nav(seq: int, label: String) -> void:
	if label != VERB_MOVE and label != VERB_ENTER:
		return
	_wipe.settle(seq)
	_nav_busy = false
	if _state != null and not _state.room.is_empty():
		_refresh_exits()


func _on_locale_changed(_locale: String) -> void:
	apply_texts()
	_on_player_changed()
	_refresh_room()
	_on_entities_changed()
