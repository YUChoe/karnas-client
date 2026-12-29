extends TestCase

## HP·기력 상태 서술(Condition_Text)과 HUD 막대 검증(UI/UX tasks 1.1).
##
## 문턱(HP 30%, 기력 20%) 경계값, 같은 구간 안 변화에서 로그가 늘지 않는지,
## 탐험 화면이 넘나듦마다 일반 로그에 한 줄만 남기는지 고정한다.

const MAIN_SCENE := preload("res://scenes/main/main.tscn")
const ExploreCase := preload("res://tests/cases/test_explore_layout.gd")

var _state: GameStateStore = null
var _translator: TranslatorService = null
var _sender: ActionSender = null
var _connection: Connection = null
var _main: MainScreen = null


func before_each() -> void:
	for node: Node in [_main, _sender, _connection, _state, _translator]:
		if node != null:
			node.free()
	KeyBindings.ensure()
	_state = GameStateStore.new()
	_translator = TranslatorService.new()
	_translator.load_translations()
	_translator.set_locale("ko")
	_sender = ActionSender.new()
	_connection = ExploreCase.FakeConnection.new()
	_sender.connection = _connection
	_main = MAIN_SCENE.instantiate()
	_notify_ready(_main)
	_main.bind(_state, _translator, _sender)


func _notify_ready(node: Node) -> void:
	for child: Node in node.get_children():
		_notify_ready(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)


static func _player(hp: Variant, stamina: Variant) -> Dictionary:
	return {"id": "me", "hp": hp, "max_hp": 50, "stamina": stamina, "max_stamina": 50.0}


func _apply(hp: Variant, stamina: Variant) -> void:
	_state.apply_player_state({"type": "player_state", "player": _player(hp, stamina)})


func _log() -> EventLog:
	return _main.get_node("%EventLog") as EventLog


## HUD 막대 씬 안의 노드. 고유 이름은 그 씬 안에서만 찾힌다
func _hud(unique: String) -> Node:
	return _main.get_node("%HudVitals").get_node("%" + unique)


## 로그 본문의 마지막 줄
func _last_line() -> String:
	var view := _log().get_node("%LogView") as RichTextLabel
	var lines := view.get_parsed_text().strip_edges().split("
")
	return lines[lines.size() - 1]


func _text(unique: String) -> String:
	return (_hud(unique) as Label).text


func test_HP_문턱_경계값() -> void:
	# 50 의 30% = 15
	assert_eq(Condition.hp_band(_player(15, 50.0)), Condition.BAND_LOW)
	assert_eq(Condition.hp_band(_player(16, 50.0)), Condition.BAND_OK)
	assert_eq(Condition.hp_band(_player(0, 50.0)), Condition.BAND_LOW)


func test_기력_문턱_경계값() -> void:
	# 50 의 20% = 10. 기력은 소수다
	assert_eq(Condition.stamina_band(_player(50, 10.0)), Condition.BAND_LOW)
	assert_eq(Condition.stamina_band(_player(50, 10.1)), Condition.BAND_OK)
	assert_eq(Condition.stamina_band(_player(50, 9.9)), Condition.BAND_LOW)


func test_최대치를_모르면_판정하지_않는다() -> void:
	assert_eq(Condition.hp_band({}), Condition.BAND_UNKNOWN)
	assert_eq(Condition.hp_band({"hp": 3, "max_hp": 0}), Condition.BAND_UNKNOWN)
	assert_eq(Condition.log_keys({}, _player(1, 1.0)), [] as Array[String])


func test_넘나들_때만_키를_낸다() -> void:
	assert_eq(Condition.log_keys(_player(16, 50.0), _player(15, 50.0)),
		[Condition.KEY_WOUNDED] as Array[String])
	assert_eq(Condition.log_keys(_player(15, 50.0), _player(16, 50.0)),
		[Condition.KEY_HP_RECOVERED] as Array[String])
	assert_eq(Condition.log_keys(_player(50, 10.0), _player(50, 10.1)),
		[Condition.KEY_RECOVERED] as Array[String])
	assert_eq(Condition.log_keys(_player(50, 10.1), _player(50, 10.0)),
		[Condition.KEY_WINDED] as Array[String])
	# 같은 구간 안
	assert_eq(Condition.log_keys(_player(15, 50.0), _player(3, 50.0)), [] as Array[String])
	assert_eq(Condition.log_keys(_player(40, 30.0), _player(20, 11.0)), [] as Array[String])


func test_둘이_함께_돌아오면_HP_기력_순으로_따로_남긴다() -> void:
	assert_eq(Condition.log_keys(_player(5, 2.0), _player(40, 40.0)),
		[Condition.KEY_HP_RECOVERED, Condition.KEY_RECOVERED] as Array[String])


func test_문턱에서_오가면_그때마다_남긴다() -> void:
	# 히스테리시스 없음(owner 2026-12-03)
	assert_eq(Condition.log_keys(_player(50, 10.5), _player(50, 10.0)),
		[Condition.KEY_WINDED] as Array[String])
	assert_eq(Condition.log_keys(_player(50, 10.0), _player(50, 10.5)),
		[Condition.KEY_RECOVERED] as Array[String])


func test_꼬리표는_문턱_아래인_것만() -> void:
	assert_eq(Condition.tag_keys(_player(15, 10.0)),
		[Condition.TAG_WOUNDED, Condition.TAG_WINDED] as Array[String])
	assert_eq(Condition.tag_keys(_player(16, 10.1)), [] as Array[String])


func test_덜_찬_기력은_가득으로_보이지_않는다() -> void:
	# QA 12번. 4.5 가 5 로 반올림돼 "5/5" 로 보였다
	assert_eq(Condition.amount_text(4.5), "4.5")
	assert_eq(Condition.amount_text(5.0), "5")
	assert_eq(Condition.amount_text(4.97), "4.9")
	assert_eq(Condition.amount_text(4.3), "4.3", "이진 소수 오차로 한 단계 내려가지 않는다")
	assert_eq(Condition.amount_text(0.0), "0")


func test_HUD_막대와_수치() -> void:
	_apply(42, 12.4)
	var hp_bar := _hud("HpBar") as ProgressBar
	var stamina_bar := _hud("StaminaBar") as ProgressBar
	assert_eq(hp_bar.max_value, 50.0)
	assert_eq(hp_bar.value, 42.0)
	assert_eq(stamina_bar.value, 12.4)
	assert_eq(_text("HpValue"), "42/50")
	assert_eq(_text("StaminaValue"), "12.4/50")
	assert_eq(_text("StaminaName"), "기력")
	assert_eq(_text("ConditionTag"), "")
	assert_eq(_log().entry_count(), 0)


func test_같은_구간_안_변화는_로그를_늘리지_않는다() -> void:
	_apply(50, 50.0)
	var base := _log().entry_count()
	_apply(30, 40.0)
	_apply(16, 11.0)
	assert_eq(_log().entry_count(), base)
	_apply(15, 11.0)
	assert_eq(_log().entry_count(), base + 1)
	assert_eq(_text("ConditionTag"), "상처가 깊다.")
	# 문턱 아래에서 더 떨어지거나 조금 회복해도 그대로
	_apply(8, 11.0)
	_apply(12, 11.0)
	assert_eq(_log().entry_count(), base + 1)
	_apply(16, 11.0)
	assert_eq(_log().entry_count(), base + 2)
	assert_eq(_text("ConditionTag"), "")
	assert_eq(_last_line(), "상처를 추스른다.")


func test_첫_상태는_넘나듦이_아니다() -> void:
	var base := _log().entry_count()
	_apply(5, 2.0)
	assert_eq(_log().entry_count(), base)
	assert_eq(_text("ConditionTag"), "상처가 깊다. 숨이 차다.")
