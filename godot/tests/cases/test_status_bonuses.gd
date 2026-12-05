extends TestCase

## 상태 화면 장비 보너스 줄(item 114 후속). 장신구가 올리는 기본 스탯 키는 스탯 이름으로,
## 숫자는 부호 붙은 정수로 보인다.

const STATUS_SCENE := preload("res://scenes/status/status.tscn")

var _translator: TranslatorService = null
var _state: GameStateStore = null
var _status: StatusScreen = null


func before_each() -> void:
	for node: Node in [_status, _state, _translator]:
		if node != null:
			node.free()
	_translator = TranslatorService.new()
	_translator.load_translations()
	_translator.set_locale("ko")
	_state = GameStateStore.new()
	_status = STATUS_SCENE.instantiate()
	_notify_ready(_status)
	_status.bind(_state, _translator)


func _notify_ready(node: Node) -> void:
	for child: Node in node.get_children():
		_notify_ready(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)


func test_장비_보너스는_스탯_이름과_부호_붙은_정수() -> void:
	_state.apply_player_state({"player": {
		"hp": 20, "max_hp": 20,
		"equipment_bonuses": {"constitution": 1.0, "strength": 2.0, "DEF": 3.0},
	}})
	var label := _status.get_node("%BonusesLabel") as Label
	assert_eq(label.text, "체력 +1  힘 +2  DEF +3")


func test_장비_보너스가_없으면_없음() -> void:
	_state.apply_player_state({"player": {"hp": 15, "max_hp": 15, "equipment_bonuses": {}}})
	var label := _status.get_node("%BonusesLabel") as Label
	assert_eq(label.text, _translator.t("ui.status.none"))
