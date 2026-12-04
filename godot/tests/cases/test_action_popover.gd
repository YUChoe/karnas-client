extends TestCase

## 동작 팝오버의 우호 대상 공격 재확인(item 67).
##
## 첫 클릭은 문구만 바꾸고 보내지 않는다. 같은 버튼을 다시 누르면 보낸다. 시간이
## 지나거나 다른 곳을 누르면 원래 문구로 돌아간다.

const POPOVER_SCENE := preload("res://scenes/main/action_popover.tscn")

var _translator: TranslatorService = null
var _popover: ActionPopover = null
var _sent: Array[String] = []


func before_each() -> void:
	for node: Node in [_popover, _translator]:
		if node != null:
			node.free()
	_translator = TranslatorService.new()
	_translator.load_translations()
	_translator.set_locale("ko")
	_popover = POPOVER_SCENE.instantiate()
	for child: Node in _popover.get_children():
		_notify_ready(child)
	_popover.notification(Node.NOTIFICATION_READY)
	_popover.bind(_translator)
	_sent = []
	_popover.action_requested.connect(
		func(verb: String, _target: String) -> void: _sent.append(verb))


func _notify_ready(node: Node) -> void:
	for child: Node in node.get_children():
		_notify_ready(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)


func _show(disposition: String) -> void:
	var entity := {"id": "m1", "kind": "monster", "is_alive": true,
		"disposition": disposition, "name": {"ko": "경장 경비병"}}
	_popover.show_target(entity, ActionRules.for_room_entity(entity))


func _button(text: String) -> Button:
	for child: Node in _popover.get_node("%VerbButtons").get_children():
		var button := child as Button
		if button != null and button.text == text:
			return button
	return null


func test_우호_대상은_대화가_앞이고_공격은_두_번_눌러야_보낸다() -> void:
	_show("friendly")
	var buttons := _popover.get_node("%VerbButtons").get_children()
	assert_eq((buttons[0] as Button).text, "대화")
	var attack := _button("공격")
	attack.pressed.emit()
	assert_eq(_sent, [] as Array[String], "첫 클릭은 보내지 않는다")
	assert_eq(attack.text, "한 번 더 누르면 공격")
	assert_eq(_popover.armed_verb(), "attack")
	attack.pressed.emit()
	assert_eq(_sent, ["attack"] as Array[String])
	assert_eq(attack.text, "공격")


func test_시간이_지나면_원래대로_돌아간다() -> void:
	_show("friendly")
	var attack := _button("공격")
	attack.pressed.emit()
	_popover.tick(ActionPopover.CONFIRM_SECONDS + 0.1)
	assert_eq(attack.text, "공격")
	attack.pressed.emit()
	assert_eq(_sent, [] as Array[String], "다시 첫 클릭이다")


func test_다른_곳을_누르면_원래대로_돌아간다() -> void:
	_show("friendly")
	var attack := _button("공격")
	attack.pressed.emit()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Vector2(-500, -500)
	_popover._input(click)
	assert_eq(attack.text, "공격")
	assert_eq(_popover.armed_verb(), "")


func test_다른_동사를_누르면_재확인을_풀고_그_동사를_보낸다() -> void:
	_show("friendly")
	var attack := _button("공격")
	attack.pressed.emit()
	_button("대화").pressed.emit()
	assert_eq(_sent, ["talk"] as Array[String])
	assert_eq(attack.text, "공격")


func test_적과_동물은_한_번에_공격한다() -> void:
	for disposition: String in ["hostile", "neutral"]:
		_sent = []
		_show(disposition)
		var first := _popover.get_node("%VerbButtons").get_children()[0] as Button
		assert_eq(first.text, "공격")
		first.pressed.emit()
		assert_eq(_sent, ["attack"] as Array[String], disposition)


# 평판 단계가 바뀌어 고른 대상이 `entity_update` 로 바뀐다

func _monster(disposition: String, standing: String, can_talk: bool) -> Dictionary:
	return {"id": "m1", "kind": "monster", "is_alive": true, "name": {"ko": "경장 경비병"},
		"disposition": disposition, "standing": standing, "can_talk": can_talk}


func _first_verb() -> String:
	return (_popover.get_node("%VerbButtons").get_children()[0] as Button).text


func test_관계가_바뀌면_동사와_단계를_다시_그린다() -> void:
	var entity := _monster("friendly", "friendly", true)
	_popover.show_target(entity, ActionRules.for_room_entity(entity))
	assert_contains((_popover.get_node("%TargetMeta") as Label).text, "우호")
	# 같은 사본이 제자리에서 바뀐다(GameStateStore.apply_entity_update)
	entity.merge({"disposition": "neutral", "standing": "unfriendly", "can_talk": false}, true)
	_popover.refresh_target(entity, ActionRules.for_room_entity(entity))
	assert_eq(_first_verb(), "공격")
	assert_contains((_popover.get_node("%TargetMeta") as Label).text, "비우호")


func test_바뀐_것이_없으면_공격_재확인을_지킨다() -> void:
	var entity := _monster("friendly", "friendly", true)
	_popover.show_target(entity, ActionRules.for_room_entity(entity))
	_button("공격").pressed.emit()
	_popover.refresh_target(entity, ActionRules.for_room_entity(entity))
	assert_eq(_popover.armed_verb(), "attack")


func test_거절로_지운_동사는_관계가_바뀔_때까지_돌아오지_않는다() -> void:
	var entity := _monster("neutral", "unfriendly", false)
	_popover.show_target(entity, ActionRules.for_room_entity(entity))
	_popover.remove_verb("talk")
	_popover.refresh_target(entity, ActionRules.for_room_entity(entity))
	assert_eq(_button("대화"), null, "다른 엔티티 변화로 되살리지 않는다")
	entity.merge({"standing": "neutral", "can_talk": true}, true)
	_popover.refresh_target(entity, ActionRules.for_room_entity(entity))
	assert_eq(_first_verb(), "대화")


func test_관계_줄의_세력은_id_가_아니라_이름이다() -> void:
	var entity := _monster("friendly", "friendly", true)
	entity["faction_id"] = "ash_knights"
	_popover.show_target(entity, ActionRules.for_room_entity(entity))
	assert_eq((_popover.get_node("%TargetMeta") as Label).text, "잿빛 기사단  우호")
