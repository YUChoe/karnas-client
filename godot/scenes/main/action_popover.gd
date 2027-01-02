class_name ActionPopover
extends PanelContainer

## 대상 이름과 동사 버튼. 살펴보기를 누르면 상세를 그 아래에 펼친다.
##
## 고르면 이름과 동사만 보인다(owner item 128). 살펴보기(`examine`)를 누르면 서버에
## 보내고 지금 사본으로 상세(세력·평판, 다친 정도, 설명, 사물 성질)를 펼친다. 서버의
## `entity_update` 가 사본을 갱신하면 `refresh_target` 이 다시 그린다. 닫거나 다른 대상을
## 고르면 접힌다. 상세는 `DETAILS_MAX_HEIGHT` 를 넘으면 스크롤한다. 내용 규칙은
## `TargetDetails` 다.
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
## 경매장을 연다(경매인을 눌렀거나 [경매장 열기]). `MarketOpener` 가 `market_open` 을 보내고 곁에 닿으면 창을 연다
signal market_requested(npc_id: String)
## 상인의 [거래] 를 눌렀다. `TradeOpener` 가 `trade_open` 을 보내고 곁에 닿으면 창을 연다
signal trade_requested(npc_id: String)
signal closed()

## 대상만으로는 보낼 수 없는 동사. `give` 는 건넬 아이템이 있어야 한다.
## 아이템 선택은 인벤토리 화면의 일이며 Task 7 에서 이어 붙인다. `offer` 는 바치기 화면이 고른다.
const VERBS_NEEDING_ITEM: Array[String] = ["give", ActionRules.OFFER]
## 펼친 상세의 최대 높이(px). 넘으면 스크롤한다. 방을 지나치게 덮지 않게 한다
const DETAILS_MAX_HEIGHT := 168.0

@onready var _name: Label = %TargetName
@onready var _details_scroll: ScrollContainer = %DetailsScroll
## 펼친 상세 줄들. 오른쪽 여백이 스크롤 막대 자리다
@onready var _details: MarginContainer = %DetailsMargin
@onready var _meta: Label = %TargetMeta
@onready var _condition: Label = %TargetCondition
@onready var _description: Label = %TargetDescription
@onready var _traits: Label = %TargetTraits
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
## 살펴보기로 상세를 펼쳤는가. 대상이 바뀌거나 닫으면 접는다
var _expanded := false
## 마지막으로 그린 내용(`_wanted`). 사본이 제자리에서 바뀌므로 이것과 비교한다
var _drawn: Array = []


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
	_expanded = false
	_render()
	visible = true


## 고른 대상이 바뀌었다(`entity_update` 의 `disposition`·`standing`·`can_talk`·`hp`).
## 사본은 제자리에서 병합되므로 그려 둔 글자·동사와 비교해 달라졌을 때만 다시 그린다.
## 관계 줄이 바뀌면 지운 동사도 다시 넣는다.
func refresh_target(entity: Dictionary, verbs: Array[String]) -> void:
	if not visible or entity.is_empty() or _translator == null:
		return
	_entity = entity
	if _drawn.is_empty() or TargetDetails.meta_text(_entity, _translator) != str(_drawn[1]):
		_removed.clear()
	_verb_list = []
	for verb: String in verbs:
		if not _removed.has(verb):
			_verb_list.append(verb)
	if _wanted() != _drawn:
		_render()


func clear() -> void:
	_drop_pending()
	_entity = {}
	_verb_list.clear()
	_removed.clear()
	_expanded = false
	_drawn = []
	visible = false


## 확인 창이 묻고 있는 동사. 없으면 빈 문자열이다.
func pending_verb() -> String:
	return _pending_verb


## 살펴보기로 상세를 펼쳤는가.
func is_expanded() -> bool:
	return _expanded


## 더블클릭. 그 대상의 기본 동작(`ActionRules.default_verb`)을 버튼과 같은 길로 누른다.
## 확인 창이 필요한 공격이면 묻는다. 패드 A 는 `verb` 로 다른 동사를 줄 수 있다(목록에 있을 때만).
func activate(verb: String = "") -> void:
	if verb.is_empty() or not _verb_list.has(verb):
		verb = ActionRules.default_verb(_verb_list)
	if not verb.is_empty() and not _entity.is_empty():
		_on_verb_pressed(verb)


## 첫 동사 버튼에 포커스를 준다(패드 X). 없으면 거짓이다.
func focus_first_verb() -> bool:
	for child: Node in _verbs.get_children():
		if child is Button and not child.is_queued_for_deletion():
			var button: Button = child
			button.grab_focus()
			return true
	return false


## 서버가 적용 불가라고 답한 동사를 지운다. 오류로 표시하지 않는다.
func remove_verb(verb: String) -> void:
	_verb_list.erase(verb)
	_removed.append(verb)
	_render()


func _render() -> void:
	if _translator == null or _entity.is_empty():
		return

	_drawn = _wanted()
	_name.text = TargetDetails.name_text(_entity, _translator)
	_render_details()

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


## 지금 사본으로 그릴 내용. 둘째가 관계 줄이다
func _wanted() -> Array:
	return [TargetDetails.name_text(_entity, _translator), TargetDetails.meta_text(_entity, _translator),
		TargetDetails.condition_key(_entity), TargetDetails.description_text(_entity, _translator),
		TargetDetails.traits_text(_entity, _translator), _verb_list.duplicate(), _expanded,
		_translator.get_locale()]


## 상세 줄. 펼치지 않았으면 숨긴다. 빈 줄은 숨긴다.
func _render_details() -> void:
	_details_scroll.visible = _expanded
	if not _expanded:
		for label: Label in [_meta, _condition, _description, _traits]:
			label.text = ""
		return
	_meta.text = TargetDetails.meta_text(_entity, _translator)
	var condition := TargetDetails.condition_key(_entity)
	_condition.text = "" if condition.is_empty() else _translator.t(condition)
	_description.text = TargetDetails.description_text(_entity, _translator)
	_traits.text = TargetDetails.traits_text(_entity, _translator)
	for label: Label in [_meta, _condition, _description, _traits]:
		label.visible = not label.text.is_empty()
	_fit_details.call_deferred()


## 펼친 상세의 높이를 내용에 맞추되 `DETAILS_MAX_HEIGHT` 를 넘지 않게 한다. 줄바꿈 높이는
## 폭이 정해진 뒤에 알 수 있어 한 프레임 미룬다.
func _fit_details() -> void:
	if not _details_scroll.visible or not is_inside_tree():
		return
	await get_tree().process_frame
	if not _details_scroll.visible:
		return
	var want := _details.get_combined_minimum_size().y
	_details_scroll.custom_minimum_size.y = minf(want, DETAILS_MAX_HEIGHT)
	reset_size()


func _on_verb_pressed(verb: String) -> void:
	if verb == ActionRules.EXAMINE:
		# 지금 사본으로 펼치고 서버에 묻는다. 갱신은 `refresh_target` 이 다시 그린다
		_expanded = true
		_render()
		action_requested.emit(verb, target_id())
		return
	if ActionRules.needs_confirm(_entity, verb):
		_ask(verb)
		return
	if verb == ActionRules.MARKET_OPEN or verb == ActionRules.TRADE_OPEN:
		(market_requested if verb == ActionRules.MARKET_OPEN else trade_requested).emit(target_id())
		# 곁까지 걷는 동안 메뉴가 남지 않게 닫는다
		closed.emit()
		return
	if VERBS_NEEDING_ITEM.has(verb):
		item_required.emit(verb)
		return
	action_requested.emit(verb, target_id())
	# 따라가면 걷는 길을 봐야 한다. 메뉴가 화면을 가리지 않게 닫는다
	if verb == ActionRules.FOLLOW:
		closed.emit()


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
