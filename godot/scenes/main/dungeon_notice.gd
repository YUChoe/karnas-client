class_name DungeonNotice
extends PanelContainer

## 던전 입장·이어 하기·실패·나옴의 짧은 중앙 알림(instance-dungeon design 10장, item 173 C4).
##
## 탐험 화면 가운데 영역 위쪽 가운데에 몇 초 떠 있다가 사라진다. 로그 줄은 그대로 남는다.
## 잇달아 온 알림(입장 문장 → 단계 문장 등)은 한 상자에 줄을 이어 붙인다. 클리어는 보상 패널
## (`DungeonReward`)이 맡는다. 던전별 긴 문장(`dungeon.<id>.enter`·`fade`)은 로그에만 둔다.
##
## 실패 사유는 상태 저장소가 사유별 문구로 바꿔 둔다(`DungeonView.event_message`). 접속이
## 끊긴 동안 끝난 던전 인스턴스(유지 시간 초과·서버 재시작·끊긴 채 사망)는 알림이 오지 않는다.
## 그래서 다시 로그인한 뒤 첫 `player_state` 에서 들어가 있던 던전 인스턴스가 사라졌으면
## "접속이 끊긴 사이 굴이 닫혔다" 를 로그와 이 알림에 남긴다. 같은 실행 안에서만 안다.

const SHOW_SECONDS := 5.0
const WIDTH := 560.0
const TOP := 12.0

var _state: GameStateStore = null
var _translator: TranslatorService = null
## 로그 줄을 남기는 곳(`MainScreen.log_notice`)
var _log := Callable()
var _messages: Array[Dictionary] = []
## 마지막으로 들어가 있던 던전 인스턴스와 그 캐릭터. 실패·나옴 알림이 오면 비운다
var _known_instance := ""
var _known_player := ""
## 로그인 뒤 첫 `player_state` 를 기다린다
var _after_login := false

var _label := Label.new()
var _timer := Timer.new()


func _init() -> void:
	name = "DungeonNotice"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_left = 0.5
	anchor_right = 0.5
	offset_left = -WIDTH / 2.0
	offset_right = WIDTH / 2.0
	offset_top = TOP
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.05, 0.045, 0.88)
	style.border_color = Color(0.48, 0.38, 0.2)
	style.set_border_width_all(1)
	style.set_content_margin_all(10)
	add_theme_stylebox_override("panel", style)
	_label.name = "DungeonNoticeText"
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)
	_timer.one_shot = true
	_timer.wait_time = SHOW_SECONDS
	add_child(_timer)
	_timer.timeout.connect(hide)


## 가운데 영역 맨 뒤(모달 위)에 붙이고 묶는다.
static func attach(main: MainScreen, state: GameStateStore, translator: TranslatorService) -> DungeonNotice:
	var notice := DungeonNotice.new()
	main.get_node("%MainArea").add_child(notice)
	notice.bind(state, translator, main.log_notice)
	return notice


func bind(state: GameStateStore, translator: TranslatorService, log_line: Callable = Callable()) -> void:
	_state = state
	_translator = translator
	_log = log_line
	_state.event_received.connect(_on_event)
	_state.room_changed.connect(_on_room_changed)
	_state.player_changed.connect(_on_player_changed)
	_state.snapshot_received.connect(_on_snapshot)
	_translator.locale_changed.connect(func(_locale: String) -> void: _render())


## 지금 떠 있는 문장들. 시험이 읽는다.
func text() -> String:
	return _label.text if visible else ""


## 중앙 알림에 올릴 키인가.
static func wants(key: String) -> bool:
	return (key in [DungeonView.ENTERED_KEY, DungeonView.RESUMED_KEY, DungeonView.LEFT_KEY,
			DungeonView.LOST_KEY]
		or key.begins_with(DungeonView.TIER_PREFIX) or DungeonView.is_failed_key(key))


func show_message(message: Dictionary) -> void:
	if not visible:
		_messages.clear()
	_messages.append(message)
	_render()
	visible = true
	if _timer.is_inside_tree():
		_timer.start()


func _on_event(entry: Dictionary) -> void:
	var key := DungeonView.message_key(entry)
	if key == DungeonView.LEFT_KEY or DungeonView.is_failed_key(key):
		_known_instance = ""
	if wants(key):
		show_message(Protocol.as_dict(entry.get("message")))


func _on_room_changed() -> void:
	var instance_id := Protocol.as_string(DungeonView.instance_of(_state.room).get("instance_id"))
	if not instance_id.is_empty():
		_known_instance = instance_id
		_known_player = Protocol.as_string(_state.player.get("id"))


func _on_player_changed() -> void:
	if not _state.authenticated:
		_after_login = true
		hide()


## 다시 로그인한 뒤 첫 `player_state`. 들어가 있던 던전 인스턴스가 없어졌으면 알린다.
## 옛 서버(`dungeon` 필드 없음)와 다른 캐릭터는 보지 않는다.
func _on_snapshot(kind: String) -> void:
	if kind != Protocol.PLAYER_STATE or not _after_login:
		return
	_after_login = false
	var known := _known_instance
	_known_instance = ""
	if known.is_empty() or not _state.player.has("dungeon"):
		return
	if Protocol.as_string(_state.player.get("id")) != _known_player:
		return
	var instance_id := Protocol.as_string(DungeonView.instance_of(_state.room).get("instance_id"))
	var summary_id := Protocol.as_string(DungeonView.active_of(_state.player).get("instance_id"))
	if known == instance_id or known == summary_id:
		_known_instance = known
		return
	show_message({"key": DungeonView.LOST_KEY, "params": {}})
	if _log.is_valid():
		_log.call(DungeonView.LOST_KEY, {})


func _render() -> void:
	if _translator == null:
		return
	var lines: Array[String] = []
	for message: Dictionary in _messages:
		lines.append(_translator.render(message))
	_label.text = "\n".join(lines)
