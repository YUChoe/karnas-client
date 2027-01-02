class_name GameStateStore
extends Node

## 클라이언트 상태 저장소. autoload 이름은 `GameState` 다.
##
## 서버 메시지는 디스패처를 거쳐 이곳에만 반영되고 화면은 신호를 관찰해 갱신한다.
## 화면이 상태를 폴링하지 않으며 화면끼리 상태를 주고받지 않는다.
##
## 모든 필드는 서버 페이로드를 그대로 담는다. 게임 규칙 판정은 하지 않는다.
##
## 클래스 이름이 autoload 이름과 다른 것은 Godot 이 둘의 충돌을 막기 때문이다.
## 다른 스크립트는 autoload 식별자를 직접 쓰지 않고 이 타입으로 주입받는다.
## autoload 식별자는 단일 파일 검사(`--check-only`)에서 해석되지 않으며, 주입이
## 서버 없이 상태 반영을 검증하는 Task 12.3 의 전제이기도 하다.

## 로그 보관 상한. 채팅과 이벤트에 각각 적용한다.
const LOG_LIMIT := 500
## 기력이 모자라 출구 앞에서 멈췄을 때 서버가 보내는 이벤트(걸음이 멈춘 신호로 쓴다)
const EVENT_STAMINA_EXHAUSTED := "system.stamina_exhausted"
## 낮밤이 바뀌는 순간 모두에게 오는 알림 → `room_info.time_of_day` 값
const TIME_EVENTS: Dictionary[String, String] = {"time.dawn": "day", "time.dusk": "night"}

signal player_changed()
## 앞에 들어왔던 계정과 다른 계정으로 로그인했다. 화면이 앞 계정의 기록을 비운다
signal account_changed()
signal room_changed()
## 방에 있는 동안 낮밤이 바뀌었다(`time.dawn`, `time.dusk`). 방 정보가 아직 없으면 내지 않는다(그 정보가 올 때 그린다)
signal time_of_day_changed()
signal entities_changed()
## 방에 누가 들어왔다. 로그에 남기려면 사본 변화만으로는 알 수 없다
signal entity_entered(entity: Dictionary)
## 방에서 누가 나갔다. 사본에서 지우기 전의 엔티티를 함께 넘긴다
signal entity_left(entity: Dictionary)
## 방 안에서 걸음을 옮겼다(`entity_move`). 칸은 이미 반영됐다. moves 는
## {entity_id, from: Vector2i, to: Vector2i, ticks} 배열이다
signal entities_moved(moves: Array, tick_ms: int)
## 몬스터가 이웃 방에서 출구로 들어왔다(`entity_enter.from_exit`). 칸은 이미 사본에 있다
signal entity_walked_in(entity_id: String, from_exit: String)
## 엔티티가 출구로 나갔다(`entity_leave.direction`). 사본에서 지우기 전의 엔티티를 넘긴다
signal entity_walked_out(entity: Dictionary, direction: String)
## 내 걸음이 목표 전에 멈췄다. 경로 포기·강제 이동(`entity_update.changes.cell`)이나
## 출구 앞 기력 부족(`system.stamina_exhausted` 이벤트)이다
signal self_walk_stopped()
signal inventory_changed()
signal combat_changed()
signal dialogue_changed()
signal container_contents_received(container_id: String, items: Array)
## 읽을 수 있는 물건의 본문이 도착했다. 화면이 이 신호로 읽기 창을 연다
signal readable_content_received(payload: Dictionary)
signal who_result_received(players: Array)
signal chat_received(entry: Dictionary)
signal event_received(entry: Dictionary)
signal connection_changed()
## `quest_log` 를 받았거나 세션이 비워졌다(journal spec R8)
signal quest_log_changed()
## `dialogue_log` 를 받았거나 세션이 비워졌다(기록의 대화 탭)
signal dialogue_log_changed()
## 스냅샷 메시지가 도착했다. 값은 `room_info`, `player_state`, `inventory`,
## `combat_state` 중 하나다. 로그인 직후 셋을 모두 받았는지 세는 데 쓴다.
signal snapshot_received(kind: String)
## `welcome` 을 받았다. 연결마다 온다
signal welcomed()

## 보유한 엔티티 사본에 없는 대상의 갱신을 받았을 때 발신한다.
## 연결 계층이 `look` verb 로 방 전체를 재요청한다.
signal resync_required(reason: String)

## `welcome.features`. 옛 서버는 보내지 않으므로 빈 배열이다
var server_features: Array = []
## `welcome.move_tick_ms`. 없으면 0
var move_tick_ms := 0

## `welcome.privacy`(`version`, `url`). 동의를 묻지 않는 서버는 보내지 않으므로 빈 사전이다
var privacy: Dictionary = {}

## `login_result` 와 `player_state` 가 채운다
var player: Dictionary = {}
var authenticated := false
## 마지막으로 로그인한 플레이어 id. 로그아웃하거나 끊겨도 남겨 같은 계정의 재접속을 가린다
var _last_player_id := ""

## `room_info.room`
var room: Dictionary = {}
var time_of_day := ""
## `player_state` 를 받은 때(ms). 켜 둔 횃불의 남은 시간을 여기서부터 줄인다
var player_received_ms := 0
## 자신의 방 안 칸(Vector2i). `room_info.self_cell` 과 `player_state.player.cell`
## 이 채운다. 칸을 모르면 null
var self_cell: Variant = null
## Entity_UUID 를 키로 하는 딕셔너리
var entities: Dictionary = {}
## 미니맵용 좌표와 지형 배열
var nearby_rooms: Array = []
## `room_info.nearby_radius`. 정사각 창의 반경이다. 지금 형식 서버는 보내지 않고,
## 현재 방에 좌표가 없으면 null 이다. 그대로 담는다
var nearby_radius: Variant = null

var inventory: Dictionary = {}
var equipped: Dictionary = {}
## 낙관적으로 감춘 소지품. uuid → {index, item}. 거절되면 되돌린다
var _hidden_items: Dictionary = {}

var combat: Dictionary = {}
var dialogue: Dictionary = {}

var chat_log: Array = []
var event_log: Array = []
## 치장 지갑: 잔액, 스킨, 상점 카탈로그(`wallet_state`·`skin_state`·`store_catalog`)
var wallet := WalletStore.new()
## 게임 안 경매장(`market_*`). 서버가 `market` 기능을 알릴 때만 화면이 쓴다
var market := MarketStore.new()
## 서버가 걷게 하는 접근(`approach`). 칸 반경을 켠 서버만 보낸다
var approach := ApproachState.new()

## 마지막 `quest_log.quests`. 서버 순서 그대로다
var quests: Array = []
## 이 세션에 `quest_log` 를 한 번이라도 받았는가. 받기 전에는 기록 진입점을 감춘다
var quest_log_received := false
## 기록의 대화 탭이 받아 둔 쪽들. 쪽 잇기·요청 규칙은 `DialogueLogModel`
var dialogue_log := DialogueLogModel.new()

var connection_state: int = 0
var reconnect_attempt := 0


func _init() -> void:
	wallet.skins_changed.connect(_on_skins_changed)


## 로그아웃과 재접속에서 게임 상태만 비운다. 연결 상태는 그대로 둔다.
func reset_session() -> void:
	player = {}
	authenticated = false
	room = {}
	time_of_day = ""
	self_cell = null
	entities = {}
	nearby_rooms = []
	nearby_radius = null
	inventory = {}
	equipped = {}
	_hidden_items.clear()
	combat = {}
	dialogue = {}
	wallet.reset()
	market.reset()
	approach.clear()
	quests = []
	quest_log_received = false
	dialogue_log.reset()
	player_changed.emit()
	room_changed.emit()
	entities_changed.emit()
	inventory_changed.emit()
	combat_changed.emit()
	dialogue_changed.emit()
	quest_log_changed.emit()
	dialogue_log_changed.emit()


func set_connection_state(state: int, attempt: int) -> void:
	connection_state = state
	reconnect_attempt = attempt
	connection_changed.emit()


## 연결마다 온다. 재연결한 서버가 옛 서버일 수 있으므로 매번 덮어쓴다.
func apply_welcome(payload: Dictionary) -> void:
	server_features = Protocol.as_array(payload.get("features")).duplicate()
	move_tick_ms = Protocol.as_int(payload.get("move_tick_ms"))
	privacy = Protocol.as_dict(payload.get("privacy"))
	welcomed.emit()


func has_feature(feature: String) -> bool:
	return server_features.has(feature)


## 게임 안 경매장을 쓸 수 있는가. 서버가 `market` 을 알리지 않으면 경매장에 관한 것은 아무것도 보이지 않는다
func market_enabled() -> bool:
	return has_feature(Protocol.FEATURE_MARKET)


## `login.features` 에 담을 이름. 서버가 알린 것 중 이 클라이언트가 쓰는 것만.
func login_features() -> Array[String]:
	var result: Array[String] = []
	for feature: String in Protocol.CLIENT_FEATURES:
		if has_feature(feature):
			result.append(feature)
	return result


func apply_login_result(payload: Dictionary) -> void:
	authenticated = Protocol.as_bool(payload.get("success"))
	if authenticated:
		player = Protocol.as_dict(payload.get("player"))
		_note_account(Protocol.as_string(player.get("id")))
		_wear_tint()
	else:
		player = {}
	player_changed.emit()


## 다른 계정이면 `reset_session` 이 남겨 둔 기록을 비운다. 같은 계정의 재접속이면 그대로 둔다.
func _note_account(id: String) -> void:
	var changed := not _last_player_id.is_empty() and id != _last_player_id
	_last_player_id = id
	if changed:
		chat_log.clear()
		event_log.clear()
		account_changed.emit()


func apply_logout_result(_payload: Dictionary) -> void:
	reset_session()


## 서버는 내가 장착한 스킨을 `player_state` 가 아니라 `skin_state` 로만 보낸다. 색조를 다른 플레이어의
## 엔티티와 같은 자리(`appearance`)에 두어 방·전투·초상·외형 고치기가 같은 규칙으로 그리게 한다
func _wear_tint() -> void:
	if not player.is_empty() and not wallet.equipped.is_empty():
		player["appearance"] = {"tint": wallet.equipped.get("tint")}


func _on_skins_changed() -> void:
	if player.is_empty():
		return
	_wear_tint()
	player_changed.emit()


func apply_player_state(payload: Dictionary) -> void:
	player = Protocol.as_dict(payload.get("player"))
	_wear_tint()
	player_received_ms = Time.get_ticks_msec()
	if player.has("cell"):
		self_cell = IsoGrid.parse_cell(player.get("cell"))
	player_changed.emit()
	snapshot_received.emit(Protocol.PLAYER_STATE)


func apply_room_info(payload: Dictionary) -> void:
	var previous := Protocol.as_string(room.get("id"))
	room = Protocol.as_dict(payload.get("room"))
	# 방이 바뀌면 접근도 끝났다. 같은 방의 재동기화(`look`)는 접근을 지우지 않는다
	if Protocol.as_string(room.get("id")) != previous:
		approach.clear()
	time_of_day = Protocol.as_string(payload.get("time_of_day"))
	nearby_rooms = Protocol.as_array(payload.get("nearby_rooms"))
	nearby_radius = payload.get("nearby_radius")
	self_cell = IsoGrid.parse_cell(payload.get("self_cell"))

	entities = {}
	for value: Variant in Protocol.as_array(payload.get("entities")):
		var entity: Dictionary = Protocol.as_dict(value)
		var id := Protocol.as_string(entity.get("id"))
		if not id.is_empty():
			entities[id] = entity
	MonsterPacks.annotate(entities)

	room_changed.emit()
	entities_changed.emit()
	snapshot_received.emit(Protocol.ROOM_INFO)


func apply_entity_enter(payload: Dictionary) -> void:
	var entity: Dictionary = Protocol.as_dict(payload.get("entity"))
	var id := Protocol.as_string(entity.get("id"))
	if id.is_empty():
		push_warning("entity_enter 에 id 가 없습니다")
		return
	var known := entities.has(id)
	entities[id] = entity
	MonsterPacks.annotate(entities)
	entities_changed.emit()

	# 이미 있던 것은 다시 들어온 것이 아니다. 방을 다시 받은 뒤의 중복 알림을
	# 로그에 남기지 않는다
	if not known:
		entity_entered.emit(entity)
		var from_exit := Protocol.as_string(payload.get("from_exit"))
		if not from_exit.is_empty():
			entity_walked_in.emit(id, from_exit)


func apply_entity_leave(payload: Dictionary) -> void:
	var id := Protocol.as_string(payload.get("entity_id"))
	if not entities.has(id):
		return
	var entity: Dictionary = Protocol.as_dict(entities[id])
	entities.erase(id)
	MonsterPacks.annotate(entities)
	var direction := Protocol.as_string(payload.get("direction"))
	# 화면이 사본에서 빠진 엔티티를 출구까지 걸려 그리려면 갱신보다 먼저 알아야 한다
	if not direction.is_empty():
		entity_walked_out.emit(entity, direction)
	entities_changed.emit()
	entity_left.emit(entity)


## 변경된 필드만 사본에 병합한다. 대상이 없으면 방 전체를 재요청한다.
func apply_entity_update(payload: Dictionary) -> void:
	var id := Protocol.as_string(payload.get("entity_id"))
	var changes_in := Protocol.as_dict(payload.get("changes"))
	# 자신은 사본에 없다. 경로 포기·강제 이동의 칸만 받는다
	if id == Protocol.as_string(player.get("id")) and not id.is_empty():
		if changes_in.has("cell"):
			self_cell = IsoGrid.parse_cell(changes_in.get("cell"))
			player_changed.emit()
			self_walk_stopped.emit()
		return
	if not entities.has(id):
		resync_required.emit("entity_update 대상 %s 가 사본에 없습니다" % id)
		return

	var entity: Dictionary = Protocol.as_dict(entities[id])
	var changes: Dictionary = Protocol.as_dict(payload.get("changes"))
	for key: Variant in changes:
		entity[key] = changes[key]
	entities[id] = entity
	MonsterPacks.annotate(entities)
	entities_changed.emit()


## 걸음 묶음을 반영한다. 다른 방 것이나 모르는 주체는 건너뛴다. 예측 이동은 없다.
func apply_entity_move(payload: Dictionary) -> void:
	if Protocol.as_string(payload.get("room_id")) != Protocol.as_string(room.get("id")):
		return
	var my_id := Protocol.as_string(player.get("id"))
	var moves: Array = []
	for value: Variant in Protocol.as_array(payload.get("moves")):
		var move := Protocol.as_dict(value)
		var id := Protocol.as_string(move.get("entity_id"))
		var parsed: Variant = IsoGrid.parse_cell(move.get("to"))
		if id.is_empty() or parsed == null:
			continue
		var to: Vector2i = parsed
		var ticks := 1
		if not my_id.is_empty() and id == my_id:
			self_cell = to
		elif entities.has(id):
			var entity: Dictionary = Protocol.as_dict(entities[id])
			entity["cell"] = [to.x, to.y]
			ticks = maxi(1, Protocol.as_int(entity.get("move_ticks"), 1))
		else:
			continue
		moves.append({"entity_id": id, "from": IsoGrid.parse_cell(move.get("from")),
			"to": to, "ticks": ticks})
	if not moves.is_empty():
		var tick_ms := Protocol.as_int(payload.get("tick_ms"), move_tick_ms)
		entities_moved.emit(moves, tick_ms if tick_ms > 0 else 300)


func apply_inventory(payload: Dictionary) -> void:
	inventory = {
		"total_weight": payload.get("total_weight", 0.0),
		"max_weight": payload.get("max_weight", 0.0),
		"items": Protocol.as_array(payload.get("items")),
	}
	# 계약 문서의 예시에는 없지만 서버가 실제로 보낸다. 없으면 담지 않아 `silver` 가 플레이어 상태를 본다
	if payload.has("silver"):
		inventory["silver"] = Protocol.as_int(payload.get("silver"))
	equipped = Protocol.as_dict(payload.get("equipped"))
	# 서버 목록이 왔으므로 낙관적으로 감춘 것들은 의미가 없다
	_hidden_items.clear()
	inventory_changed.emit()
	snapshot_received.emit(Protocol.INVENTORY)


## 내가 가진 은화. 인벤토리·대화 창·외형 창이 모두 이 값을 쓴다.
## 은화는 인벤토리와 플레이어 상태 양쪽에 온다. 인벤토리 쪽이 더 최신이다. 둘 다 없으면 0 이다.
func silver() -> int:
	return Protocol.as_int(inventory.get("silver", player.get("silver")))


## 소지품 하나를 화면에서 감춘다. 감춘 항목은 되돌릴 수 있게 들고 있는다.
##
## 소모품을 쓰면 서버는 `event` 만 보내고 `inventory` 를 다시 밀지 않는다.
## 다음 스냅샷까지 이미 없어진 물건이 목록에 남아 보이므로 여기서 지운다.
## 서버 목록이 오면 그 값이 이긴다. 정확한 동기화가 목적이 아니다.
func hide_inventory_item(object_id: String) -> bool:
	if object_id.is_empty() or _hidden_items.has(object_id):
		return false

	var items := Protocol.as_array(inventory.get("items"))
	for index: int in range(items.size()):
		var item: Dictionary = Protocol.as_dict(items[index])
		if Protocol.as_string(item.get("id")) != object_id:
			continue

		_hidden_items[object_id] = {"index": index, "item": item}
		items.remove_at(index)
		inventory["items"] = items
		inventory_changed.emit()
		return true

	return false


## 감췄던 소지품을 되돌린다. 요청이 거절됐을 때 부른다.
func unhide_inventory_item(object_id: String) -> void:
	if not _hidden_items.has(object_id):
		return

	var stashed: Dictionary = Protocol.as_dict(_hidden_items[object_id])
	_hidden_items.erase(object_id)

	var items := Protocol.as_array(inventory.get("items"))
	var index := Protocol.as_int(stashed.get("index"))
	items.insert(clampi(index, 0, items.size()), stashed.get("item"))
	inventory["items"] = items
	inventory_changed.emit()


## 본문은 언어별 dict 이며 번역 키가 아니다. 책과 두루마리의 본문은 DB 의
## 이중언어 컬럼에 담긴 콘텐츠라 번역 파일로 옮기지 않는다.
func apply_readable_content(payload: Dictionary) -> void:
	readable_content_received.emit(payload.duplicate(true))


func apply_container_contents(payload: Dictionary) -> void:
	container_contents_received.emit(
		Protocol.as_string(payload.get("container_id")),
		Protocol.as_array(payload.get("items"))
	)


func apply_combat_state(payload: Dictionary) -> void:
	combat = payload.duplicate(true)
	# 서버가 끝(`chasing` null)을 먼저 보내지만, 놓쳐도 전투가 열리면 나를 쫓던 표시를 남기지 않는다
	if not Protocol.as_bool(combat.get("is_over")) \
			and ChaseMark.clear_mine(entities, Protocol.as_string(player.get("id"))):
		entities_changed.emit()
	combat_changed.emit()
	snapshot_received.emit(Protocol.COMBAT_STATE)


func apply_dialogue(payload: Dictionary) -> void:
	if Protocol.as_bool(payload.get("is_active"), true):
		dialogue = payload.duplicate(true)
	else:
		dialogue = {}
	dialogue_changed.emit()


func apply_quest_log(payload: Dictionary) -> void:
	quests = Protocol.as_array(payload.get("quests")).duplicate(true)
	quest_log_received = true
	quest_log_changed.emit()


func apply_dialogue_log(payload: Dictionary) -> void:
	dialogue_log.apply(payload)
	dialogue_log_changed.emit()


func apply_who_result(payload: Dictionary) -> void:
	who_result_received.emit(Protocol.as_array(payload.get("players")))


func apply_chat(payload: Dictionary) -> void:
	var entry := payload.duplicate(true)
	_append_capped(chat_log, entry)
	chat_received.emit(entry)


func apply_event(payload: Dictionary) -> void:
	var entry := payload.duplicate(true)
	# 숙련 알림의 숙련 id 를 숙련 목록·소지품의 이름으로 바꿔 둔다(알림은 id 만 싣는다)
	if entry.get("message") is Dictionary:
		entry["message"] = WeaponSkills.named_message(Protocol.as_dict(entry.get("message")),
			Protocol.as_array(inventory.get("items")), Protocol.as_array(player.get("skills")))
		# 던전 실패는 사유별 문구로 그린다(서버는 사유와 상관없이 한 문장이다)
		entry["message"] = DungeonView.event_message(Protocol.as_dict(entry.get("message")))
		# 무리를 잡은 승리는 쓰러뜨린 수를 말한다(monsters, 없는 서버는 그대로)
		entry["message"] = MonsterPacks.victory_message(Protocol.as_dict(entry.get("message")))
		entry["message"] = TorchRules.event_message(Protocol.as_dict(entry.get("message")))
		entry["message"] = RoomSight.event_message(Protocol.as_dict(entry.get("message")), self)
	_append_capped(event_log, entry)
	event_received.emit(entry)
	var key := Protocol.as_string(Protocol.as_dict(entry.get("message")).get("key"))
	if key == EVENT_STAMINA_EXHAUSTED:
		self_walk_stopped.emit()
	elif TIME_EVENTS.has(key):
		time_of_day = TIME_EVENTS[key]
		if not room.is_empty():
			time_of_day_changed.emit()


func _append_capped(log_array: Array, entry: Dictionary) -> void:
	log_array.append(entry)
	if log_array.size() > LOG_LIMIT:
		log_array.remove_at(0)
