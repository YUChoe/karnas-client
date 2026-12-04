class_name ActionPopover
extends PanelContainer

## 대상 상세와 동사 버튼.
##
## 엔티티 버튼 아래에 인라인으로 나타난다. 시선 이동이 적은 대신 레이아웃이
## 흔들린다. 대안인 우측 고정 패널은 흔들림이 없지만 엔티티 목록에서 시선이
## 멀어지고, 오른쪽 열이 이미 미니맵과 출구로 차 있다. design.md 의 기본안대로
## 팝오버를 택했다.
##
## Entity_UUID 를 화면에 적지 않는다. 팝오버가 내부적으로 들고 전송에만 쓴다.
##
## 우호 대상 공격(`ActionRules.needs_confirm`)은 한 번 더 눌러야 보낸다. 첫 클릭은
## 버튼 문구만 "한 번 더 누르면 공격" 으로 바꾼다. `CONFIRM_SECONDS` 가 지나거나
## 다른 곳을 누르면 원래 문구로 돌아간다. 다시 그리지 않고 문구만 바꾼다. 누른
## 순간 버튼을 새로 만들면 그 누름이 다른 버튼에서 끝나 사라진다.

signal action_requested(verb: String, target_id: String)
## 아이템을 골라야 보낼 수 있는 동사를 눌렀다
signal item_required(verb: String)
signal closed()

## 대상만으로는 보낼 수 없는 동사. `give` 는 건넬 아이템이 있어야 한다.
## 아이템 선택은 인벤토리 화면의 일이며 Task 7 에서 이어 붙인다.
const VERBS_NEEDING_ITEM: Array[String] = ["give"]
## 재확인 대기 시간
const CONFIRM_SECONDS := 3.0
const CONFIRM_KEY_PREFIX := "ui.verb.confirm."

@onready var _name: Label = %TargetName
@onready var _meta: Label = %TargetMeta
@onready var _hp: Label = %TargetHp
@onready var _description: Label = %TargetDescription
@onready var _verbs: HFlowContainer = %VerbButtons
@onready var _close: Button = %PopoverClose

var _translator: TranslatorService = null
var _entity: Dictionary = {}
var _verb_list: Array[String] = []
## 서버가 적용 불가라고 답해 지운 동사. 대상의 관계가 바뀔 때까지 다시 넣지 않는다
var _removed: Array[String] = []
## 재확인을 기다리는 동사와 그 버튼. 없으면 빈 문자열과 null 이다
var _armed_verb := ""
var _armed_button: Button = null
var _armed_left := 0.0


func _ready() -> void:
	_close.pressed.connect(func() -> void: closed.emit())
	visible = false
	set_process(false)
	set_process_input(false)


func bind(translator: TranslatorService) -> void:
	_translator = translator
	_translator.locale_changed.connect(_on_locale_changed)


func target_id() -> String:
	return Protocol.as_string(_entity.get("id"))


func show_target(entity: Dictionary, verbs: Array[String]) -> void:
	_entity = entity
	_verb_list = verbs.duplicate()
	_removed.clear()
	_render()
	visible = true


## 고른 대상이 바뀌었다(`entity_update` 의 `disposition`·`standing`·`can_talk`·`hp`).
## 사본은 제자리에서 병합되므로 그려 둔 글자·동사와 비교해 달라졌을 때만 다시 그린다.
## 같으면 공격 재확인 대기를 지킨다. 관계 줄이 바뀌면 지운 동사도 다시 넣는다.
func refresh_target(entity: Dictionary, verbs: Array[String]) -> void:
	if not visible or entity.is_empty() or _translator == null:
		return
	var shown := [_name.text, _meta.text, _hp.text, _verb_list]
	_entity = entity
	if _meta_text() != _meta.text:
		_removed.clear()
	_verb_list = []
	for verb: String in verbs:
		if not _removed.has(verb):
			_verb_list.append(verb)
	if shown != [_translator.pick(_entity.get("name")), _meta_text(), _hp_text(), _verb_list]:
		_render()


func clear() -> void:
	_disarm()
	_entity = {}
	_verb_list.clear()
	_removed.clear()
	visible = false


## 재확인을 기다리는 동사. 없으면 빈 문자열이다.
func armed_verb() -> String:
	return _armed_verb


## 재확인 대기 시간을 줄인다. `_process` 가 부르고 테스트가 직접 부른다.
func tick(delta: float) -> void:
	if _armed_verb.is_empty():
		return
	_armed_left -= delta
	if _armed_left <= 0.0:
		_disarm()


func _process(delta: float) -> void:
	tick(delta)


## 대기 중에 다른 곳을 누르면 원래대로 돌린다. 입력은 소비하지 않는다.
func _input(event: InputEvent) -> void:
	var press := event as InputEventMouseButton
	if press == null or not press.pressed or _armed_button == null:
		return
	if not _armed_button.get_global_rect().has_point(press.position):
		_disarm()


## 서버가 적용 불가라고 답한 동사를 지운다. 오류로 표시하지 않는다.
func remove_verb(verb: String) -> void:
	_verb_list.erase(verb)
	_removed.append(verb)
	_render()


func _render() -> void:
	if _translator == null or _entity.is_empty():
		return

	_name.text = _translator.pick(_entity.get("name"))
	_meta.text = _meta_text()

	_hp.text = _hp_text()
	_hp.visible = not _hp.text.is_empty()

	var description := _translator.pick(_entity.get("description"))
	_description.text = (description if not description.is_empty()
		else _translator.t("ui.target.no_description"))

	_disarm()
	for child: Node in _verbs.get_children():
		_verbs.remove_child(child)
		child.queue_free()

	for verb: String in _verb_list:
		var button := Button.new()
		button.text = _translator.t("ui.verb.%s" % verb)
		button.pressed.connect(_on_verb_pressed.bind(verb, button))
		_verbs.add_child(button)

	_close.text = _translator.t("ui.container.close")


## HP 줄. 최대 HP 가 없는 대상(오브젝트)은 빈 문자열이다.
func _hp_text() -> String:
	var max_hp := Protocol.as_int(_entity.get("max_hp"), 0)
	if max_hp <= 0:
		return ""
	return _translator.t("ui.target.hp", {"hp": Protocol.as_int(_entity.get("hp")), "max_hp": max_hp})


## 종족과 관계, 스택 수량을 한 줄에 담는다.
func _meta_text() -> String:
	var parts: Array[String] = []

	var faction := Protocol.as_string(_entity.get("faction_id"))
	if not faction.is_empty():
		parts.append(ReputationView.faction_name(_translator, faction))

	# 평판 단계가 오면 그것을, 없으면(옛 서버) 관계 묶음을 보인다
	var stage := ReputationView.stage_key(_entity.get("standing"))
	var disposition := Protocol.as_string(_entity.get("disposition"))
	if not stage.is_empty():
		parts.append(_translator.t(stage))
	elif not disposition.is_empty():
		parts.append(_translator.t("ui.disposition.%s" % disposition))

	var stack := Protocol.as_int(_entity.get("stack_count"), 1)
	if stack > 1:
		parts.append(_translator.t("ui.target.stack", {"count": stack}))

	return "  ".join(parts)


func _on_verb_pressed(verb: String, button: Button = null) -> void:
	if ActionRules.needs_confirm(_entity, verb) and _armed_verb != verb:
		_arm(verb, button)
		return
	_disarm()
	if VERBS_NEEDING_ITEM.has(verb):
		item_required.emit(verb)
		return
	action_requested.emit(verb, target_id())


func _arm(verb: String, button: Button) -> void:
	_disarm()
	_armed_verb = verb
	_armed_button = button
	_armed_left = CONFIRM_SECONDS
	if button != null:
		button.text = _translator.t(CONFIRM_KEY_PREFIX + verb)
	set_process(true)
	set_process_input(true)


func _disarm() -> void:
	if _armed_button != null and is_instance_valid(_armed_button):
		_armed_button.text = _translator.t("ui.verb.%s" % _armed_verb)
	_armed_verb = ""
	_armed_button = null
	_armed_left = 0.0
	set_process(false)
	set_process_input(false)


func _on_locale_changed(_locale: String) -> void:
	if visible:
		_render()
