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
## 우호 대상 공격(`ActionRules.needs_confirm`)은 확인 창에서 "공격한다" 를 눌러야
## 보낸다(owner item 74). 서버는 우호 대상 공격을 막지 않으므로 잘못 누르면 전투가
## 열리고 평판이 내려간다. 창을 띄운 사이 대상이 바뀌거나 사라지면(`show_target`,
## `clear`) 창을 닫고 보내지 않는다. 아이소 메뉴와 목록이 모두 이 팝오버를 거친다.

signal action_requested(verb: String, target_id: String)
## 아이템을 골라야 보낼 수 있는 동사를 눌렀다
signal item_required(verb: String)
signal closed()

## 대상만으로는 보낼 수 없는 동사. `give` 는 건넬 아이템이 있어야 한다.
## 아이템 선택은 인벤토리 화면의 일이며 Task 7 에서 이어 붙인다.
const VERBS_NEEDING_ITEM: Array[String] = ["give"]

@onready var _name: Label = %TargetName
@onready var _meta: Label = %TargetMeta
@onready var _hp: Label = %TargetHp
@onready var _description: Label = %TargetDescription
@onready var _verbs: HFlowContainer = %VerbButtons
@onready var _close: Button = %PopoverClose
@onready var _confirm: ConfirmationDialog = %AttackConfirm

var _translator: TranslatorService = null
var _entity: Dictionary = {}
var _verb_list: Array[String] = []
## 서버가 적용 불가라고 답해 지운 동사. 대상의 관계가 바뀔 때까지 다시 넣지 않는다
var _removed: Array[String] = []
## 확인 창이 묻고 있는 동사와 대상. 없으면 빈 문자열이다
var _pending_verb := ""
var _pending_target := ""


func _ready() -> void:
	_close.pressed.connect(func() -> void: closed.emit())
	_confirm.confirmed.connect(_on_confirmed)
	_confirm.canceled.connect(_drop_pending)
	visible = false


func bind(translator: TranslatorService) -> void:
	_translator = translator
	_translator.locale_changed.connect(_on_locale_changed)


func target_id() -> String:
	return Protocol.as_string(_entity.get("id"))


func show_target(entity: Dictionary, verbs: Array[String]) -> void:
	_drop_pending()
	_entity = entity
	_verb_list = verbs.duplicate()
	_removed.clear()
	_render()
	visible = true


## 고른 대상이 바뀌었다(`entity_update` 의 `disposition`·`standing`·`can_talk`·`hp`).
## 사본은 제자리에서 병합되므로 그려 둔 글자·동사와 비교해 달라졌을 때만 다시 그린다.
## 관계 줄이 바뀌면 지운 동사도 다시 넣는다.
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
	_drop_pending()
	_entity = {}
	_verb_list.clear()
	_removed.clear()
	visible = false


## 확인 창이 묻고 있는 동사. 없으면 빈 문자열이다.
func pending_verb() -> String:
	return _pending_verb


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

	for child: Node in _verbs.get_children():
		_verbs.remove_child(child)
		child.queue_free()

	for verb: String in _verb_list:
		var button := Button.new()
		button.text = _translator.t("ui.verb.%s" % verb)
		button.pressed.connect(_on_verb_pressed.bind(verb))
		_verbs.add_child(button)

	_close.text = _translator.t("ui.container.close")
	_confirm.title = _translator.t("ui.attack_confirm.title")
	_confirm.ok_button_text = _translator.t("ui.attack_confirm.ok")
	_confirm.cancel_button_text = _translator.t("ui.attack_confirm.cancel")
	_confirm.dialog_text = _translator.t("ui.attack_confirm.body",
		{"name": _translator.pick(_entity.get("name"))})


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


func _on_verb_pressed(verb: String) -> void:
	if ActionRules.needs_confirm(_entity, verb):
		_ask(verb)
		return
	if VERBS_NEEDING_ITEM.has(verb):
		item_required.emit(verb)
		return
	action_requested.emit(verb, target_id())


## 확인 창을 띄운다. 트리 밖(단위 테스트)에서는 묻는 상태만 남긴다.
func _ask(verb: String) -> void:
	_pending_verb = verb
	_pending_target = target_id()
	if _confirm.is_inside_tree():
		_confirm.popup_centered()


## "공격한다". 물은 대상이 아직 팝오버의 대상일 때만 보낸다.
func _on_confirmed() -> void:
	var verb := _pending_verb
	var target := _pending_target
	_drop_pending()
	if verb.is_empty() or target.is_empty() or target != target_id():
		return
	action_requested.emit(verb, target)


func _drop_pending() -> void:
	_pending_verb = ""
	_pending_target = ""
	if _confirm != null and _confirm.visible:
		_confirm.hide()


func _on_locale_changed(_locale: String) -> void:
	if visible:
		_render()
