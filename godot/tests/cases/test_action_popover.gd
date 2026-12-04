extends TestCase

## 동작 팝오버의 우호 대상 공격 확인 창(owner item 74).
##
## 공격을 누르면 확인 창이 묻고 보내지 않는다. "공격한다" 를 눌러야 보낸다. 취소하거나
## 대상이 바뀌거나 사라지면 보내지 않는다. 적은 바로 보낸다.

const POPOVER_SCENE := preload("res://scenes/main/action_popover.tscn")

var _translator: TranslatorService = null
var _popover: ActionPopover = null
var _sent: Array[String] = []
var _targets: Array[String] = []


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
	_targets = []
	_popover.action_requested.connect(
		func(verb: String, target: String) -> void:
			_sent.append(verb)
			_targets.append(target))


func _notify_ready(node: Node) -> void:
	for child: Node in node.get_children():
		_notify_ready(child)
	if node.get_script() != null:
		node.notification(Node.NOTIFICATION_READY)


func _show(disposition: String, id: String = "m1", faction: String = "") -> void:
	var entity := {"id": id, "kind": "monster", "is_alive": true,
		"disposition": disposition, "name": {"ko": "경장 경비병"}, "faction_id": faction}
	_popover.show_target(entity, ActionRules.for_room_entity(entity))


func _confirm() -> ConfirmationDialog:
	return _popover.get_node("%AttackConfirm") as ConfirmationDialog


func _button(text: String) -> Button:
	for child: Node in _popover.get_node("%VerbButtons").get_children():
		var button := child as Button
		if button != null and button.text == text:
			return button
	return null


func test_우호_대상은_확인_창에서_공격한다를_눌러야_보낸다() -> void:
	_show("friendly")
	var buttons := _popover.get_node("%VerbButtons").get_children()
	assert_eq((buttons[0] as Button).text, "대화")
	_button("공격").pressed.emit()
	assert_eq(_sent, [] as Array[String], "누르기만 해서는 보내지 않는다")
	assert_eq(_popover.pending_verb(), "attack")
	assert_contains(_confirm().dialog_text, "경장 경비병")
	assert_contains(_confirm().dialog_text, "평판")
	assert_eq(_confirm().ok_button_text, "공격한다")
	_confirm().confirmed.emit()
	assert_eq(_sent, ["attack"] as Array[String])
	assert_eq(_targets, ["m1"] as Array[String])
	assert_eq(_popover.pending_verb(), "")


func test_취소하면_보내지_않는다() -> void:
	_show("friendly")
	_button("공격").pressed.emit()
	_confirm().canceled.emit()
	_confirm().confirmed.emit()
	assert_eq(_sent, [] as Array[String])


func test_비우호로_떨어진_기사단원도_묻는다() -> void:
	_show("neutral", "m1", "ash_knights")
	_button("공격").pressed.emit()
	assert_eq(_sent, [] as Array[String])
	assert_eq(_popover.pending_verb(), "attack")


func test_묻는_사이_대상이_바뀌거나_사라지면_보내지_않는다() -> void:
	_show("friendly")
	_button("공격").pressed.emit()
	_show("friendly", "m2")
	_confirm().confirmed.emit()
	assert_eq(_sent, [] as Array[String], "다른 대상을 골랐다")
	_button("공격").pressed.emit()
	_popover.clear()
	_confirm().confirmed.emit()
	assert_eq(_sent, [] as Array[String], "대상이 방에서 사라졌다")


func test_확인_창_문구는_영어도_있다() -> void:
	_translator.set_locale("en")
	_show("friendly")
	_button("Attack").pressed.emit()
	assert_contains(_confirm().dialog_text, "standing")
	assert_eq(_confirm().title, "Attack?")


func test_적과_동물은_묻지_않고_바로_공격한다() -> void:
	for pair: Array in [["hostile", "goblins"], ["neutral", "animals"], ["hostile", ""]]:
		_sent = []
		_show(pair[0], "m1", pair[1])
		var first := _popover.get_node("%VerbButtons").get_children()[0] as Button
		assert_eq(first.text, "공격")
		first.pressed.emit()
		assert_eq(_sent, ["attack"] as Array[String], str(pair))
		assert_eq(_popover.pending_verb(), "", str(pair))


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


func test_바뀐_것이_없으면_묻는_상태를_지킨다() -> void:
	var entity := _monster("friendly", "friendly", true)
	_popover.show_target(entity, ActionRules.for_room_entity(entity))
	_button("공격").pressed.emit()
	_popover.refresh_target(entity, ActionRules.for_room_entity(entity))
	assert_eq(_popover.pending_verb(), "attack")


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
