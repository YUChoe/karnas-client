class_name OfferScreen
extends Control

## 재물 바치기 모달(instance-dungeon R9.2·R9.3, design 10장, item 173 C2). 소지품 모달처럼 탐험
## 화면 가운데 영역 위에 막을 덮고 돌 판 창을 띄운다. HUD·로그·말하기 줄은 가리지 않는다.
##
## 제단 엔티티의 [재물 바치기]로 연다(`OfferEntry`). 두 쪽이다.
## - 고르기: 바칠 수 있는(`offerable`) 소지품을 종류별 한 줄로 보이고 줄마다 수량을 고른다
##   (0 ~ 보유·99). 고른 종류 수를 "n/12" 로 보이며 12종을 고르면 나머지 줄은 잠근다.
##   바칠 것이 없으면 장착을 풀거나 상인에게서 구할 수 있다는 안내를 보인다.
## - 확인: 고른 것과 "바친 물건은 돌아오지 않는다" 를 보이고 [올린다]로 `offer` 를 보낸다.
##
## 보정값·결과는 미리 보이지 않는다(N4). 보상은 "무작위" 라고만 쓴다.
##
## 성공 응답은 따로 없다. 입구 방 `room_info` 가 오면 제단이 엔티티에서 빠지므로 닫는다
## (`dungeon.entered` 이벤트도 닫는다). 거절은 이 창 아래 안내 줄에만 남기고 고르기 쪽으로
## 돌아가 소지품을 다시 받는다(`RejectionPolicy.handled_by_offer`).

## 열리거나 닫혔다. 탐험 화면이 뒤 화면의 키 입력을 막고 푼다
signal open_changed(open: bool)

## 이 이벤트가 오면 닫는다(입장 성공)
const ENTERED_KEY := "dungeon.entered"
## 거절에 서버 문장이 없을 때의 안내
const REFUSED_KEY := "ui.offer.refused"
const NO_ANSWER_KEY := "ui.offer.no_answer"
## 줄 머리 아이템 칸 한 변
const CELL_EDGE := 36
const MUTED_COLOR := Color(0.62, 0.6, 0.56)
## 거절·무응답 안내 색. 기다림 안내는 `MUTED_COLOR` 다
const WARN_COLOR := Color(0.86, 0.55, 0.45)
const WAITING_KEY := "ui.offer.waiting"

@onready var _title: Label = %OfferTitle
@onready var _close: Button = %OfferClose
@onready var _intro: Label = %OfferIntro
@onready var _pick_page: VBoxContainer = %PickPage
@onready var _scroll: ScrollContainer = %KindScroll
@onready var _list: VBoxContainer = %KindList
@onready var _empty: Label = %OfferEmpty
@onready var _count: Label = %KindCount
@onready var _offer: Button = %OfferButton
@onready var _confirm_page: VBoxContainer = %ConfirmPage
@onready var _lead: Label = %ConfirmLead
@onready var _confirm_list: VBoxContainer = %ConfirmList
@onready var _warning: Label = %ConfirmWarning
@onready var _back: Button = %ConfirmBack
@onready var _confirm: Button = %ConfirmOffer
@onready var _notice: Label = %OfferNotice

var _state: GameStateStore = null
var _translator: TranslatorService = null
var _sender: ActionSender = null
var _altar_id := ""
var _kinds: Array[Dictionary] = []
## 종류 열쇠 → 고른 수량. 0 은 담지 않는다
var _chosen: Dictionary = {}
## 종류 열쇠 → 수량 상자
var _spins: Dictionary = {}
var _confirming := false
## 보낸 `offer` 의 seq. 답을 기다리지 않으면 0
var _sent_seq := 0
## 안내 줄 메시지(`{key, params}`). 언어가 바뀌면 다시 그린다
var _notice_message: Dictionary = {}


func _ready() -> void:
	visible = false
	add_to_group(MainArea.OVERLAY_GROUP)
	_close.pressed.connect(close)
	_offer.pressed.connect(_show_confirm)
	_back.pressed.connect(_show_pick)
	_confirm.pressed.connect(_send)


func bind(state: GameStateStore, translator: TranslatorService, sender: ActionSender) -> void:
	_state = state
	_translator = translator
	_sender = sender
	_state.inventory_changed.connect(_refresh)
	_state.entities_changed.connect(_on_entities_changed)
	_state.event_received.connect(_on_event)
	_translator.locale_changed.connect(func(_locale: String) -> void: apply_texts())
	if _sender != null:
		_sender.request_rejected.connect(_on_rejected)
		_sender.request_timed_out.connect(_on_timed_out)
	apply_texts()


func apply_texts() -> void:
	if _translator == null:
		return
	_title.text = _translator.t("ui.offer.title", {"dungeon": _dungeon_name()}).to_upper()
	_close.text = _translator.t("ui.offer.close")
	_intro.text = _translator.t("ui.offer.intro")
	_empty.text = _translator.t("ui.offer.empty")
	_offer.text = _translator.t("ui.offer.next")
	_lead.text = _translator.t("ui.offer.confirm_lead")
	_warning.text = _translator.t("ui.offer.warning")
	_back.text = _translator.t("ui.offer.back")
	_confirm.text = _translator.t("ui.offer.confirm")
	_render_notice()
	_refresh()


func is_open() -> bool:
	return visible


func altar_id() -> String:
	return _altar_id


func is_confirming() -> bool:
	return _confirming


## 고른 수량(종류 열쇠 → 수량). 시험과 캡처가 읽는다.
func chosen() -> Dictionary:
	return _chosen.duplicate()


## 그 제단으로 연다. 고른 것은 비우고 최신 소지품을 요청한다(`offerable` 이 바뀌었을 수 있다).
func open_for(altar_id: String) -> void:
	if altar_id.is_empty() or _state == null or not OfferRules.is_altar(_altar_entity(altar_id)):
		return
	_altar_id = altar_id
	_chosen = {}
	_sent_seq = 0
	_set_notice({})
	_confirming = false
	apply_texts()
	_apply_page()
	if not visible:
		visible = true
		open_changed.emit(true)
	if _sender != null:
		_sender.send_action("request_inventory")


func close() -> void:
	if not visible:
		return
	visible = false
	_confirming = false
	_sent_seq = 0
	open_changed.emit(false)


## Esc. 확인 쪽이면 고르기로 돌아가고, 고르기 쪽이면 닫는다.
func handle_escape() -> bool:
	if not visible:
		return false
	if _confirming and _sent_seq == 0:
		_show_pick()
	else:
		close()
	return true


## 게임패드 처음 포커스(`FocusKeeper`): 확인 쪽이면 [뒤로], 고르기 쪽이면 첫 수량 상자, 없으면 [닫기].
func pad_first() -> Control:
	if _confirming:
		return _back
	for child: Node in _list.get_children():
		for spin: Node in child.get_children():
			if spin is SpinBox and not spin.is_queued_for_deletion():
				return (spin as SpinBox).get_line_edit()
	return _close


func pad_hint() -> String:
	return "" if _translator == null else _translator.t("ui.pad.hint.offer")


## 그 종류의 수량을 고친다. 수량 상자와 시험이 함께 쓴다.
func set_quantity(key: String, quantity: int) -> void:
	if quantity > 0 and OfferRules.can_choose(_chosen, key):
		_chosen[key] = quantity
	else:
		_chosen.erase(key)
	_chosen = OfferRules.clamp_chosen(_chosen, _kinds)
	_refresh_footer()


func _altar_entity(altar_id: String) -> Dictionary:
	return Protocol.as_dict(_state.entities.get(altar_id))


func _dungeon_name() -> String:
	if _state == null or _translator == null:
		return ""
	var altar := OfferRules.altar_of(_altar_entity(_altar_id))
	return "" if altar.is_empty() else _translator.text_of(DungeonView.name_of(altar))


func _refresh() -> void:
	if _state == null or _translator == null:
		return
	_kinds = OfferRules.kinds(Protocol.as_array(_state.inventory.get("items")))
	_chosen = OfferRules.clamp_chosen(_chosen, _kinds)
	_render_rows()
	_refresh_footer()
	if _confirming:
		_render_confirm()


func _render_rows() -> void:
	for child: Node in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	_spins = {}
	for kind: Dictionary in _kinds:
		_list.add_child(_row(kind))
	_scroll.visible = not _kinds.is_empty()
	_empty.visible = _kinds.is_empty()


func _row(kind: Dictionary) -> HBoxContainer:
	var key := Protocol.as_string(kind.get("key"))
	var item: Dictionary = Protocol.as_dict(kind.get("item"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)

	var cell := ItemCell.make(Vector2(CELL_EDGE, CELL_EDGE))
	cell.disabled = true
	ItemCell.fill(cell, item, _translator)
	row.add_child(cell)

	var label := Label.new()
	label.text = _translator.pick(item.get("name"))
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.clip_text = true
	row.add_child(label)

	var held := Label.new()
	held.text = _translator.t("ui.offer.held", {"count": Protocol.as_int(kind.get("count"))})
	held.add_theme_color_override("font_color", MUTED_COLOR)
	row.add_child(held)

	var spin := SpinBox.new()
	# 캡처 도구의 `spin` 단계가 이름으로 찾는다
	spin.name = "OfferQty_" + key.validate_node_name()
	spin.min_value = 0
	spin.max_value = Protocol.as_int(kind.get("max"))
	spin.step = 1
	spin.rounded = true
	spin.set_value_no_signal(Protocol.as_int(_chosen.get(key)))
	spin.value_changed.connect(func(value: float) -> void: set_quantity(key, int(value)))
	spin.get_line_edit().set_meta("pad_key", "qty:" + key)
	row.add_child(spin)
	_spins[key] = spin
	return row


## 고른 종류 수, [바치기] 활성, 12종이면 고르지 않은 줄 잠금.
func _refresh_footer() -> void:
	if _translator == null:
		return
	_count.text = _translator.t("ui.offer.kinds",
		{"count": _chosen.size(), "max": OfferRules.MAX_KINDS})
	_offer.disabled = _chosen.is_empty()
	for key: Variant in _spins:
		var spin: SpinBox = _spins[key]
		spin.set_value_no_signal(Protocol.as_int(_chosen.get(key)))
		spin.editable = OfferRules.can_choose(_chosen, Protocol.as_string(key))


func _show_confirm() -> void:
	if _chosen.is_empty():
		return
	_confirming = true
	_set_notice({})
	_render_confirm()
	_apply_page()


func _show_pick() -> void:
	_confirming = false
	_apply_page()


func _apply_page() -> void:
	_pick_page.visible = not _confirming
	_confirm_page.visible = _confirming
	_confirm.disabled = _sent_seq != 0
	_back.disabled = _sent_seq != 0


func _render_confirm() -> void:
	for child: Node in _confirm_list.get_children():
		_confirm_list.remove_child(child)
		child.queue_free()
	for kind: Dictionary in _kinds:
		var key := Protocol.as_string(kind.get("key"))
		if not _chosen.has(key):
			continue
		var line := Label.new()
		line.text = _translator.t("ui.offer.confirm_row", {
			"name": _translator.pick(Protocol.as_dict(kind.get("item")).get("name")),
			"quantity": Protocol.as_int(_chosen[key])})
		_confirm_list.add_child(line)
	if _chosen.is_empty():
		_show_pick()


func _send() -> void:
	var params := OfferRules.params_for(_chosen, _kinds)
	if params.is_empty() or _sent_seq != 0 or _sender == null:
		return
	_sent_seq = _sender.send_action(OfferRules.VERB, _altar_id, params)
	if _sent_seq != 0:
		_set_notice({"key": WAITING_KEY, "params": {}})
	_apply_page()


## 제단이 방에서 빠졌다(입장해 방이 바뀌었거나 다른 곳으로 옮겨졌다).
func _on_entities_changed() -> void:
	if visible and not _state.entities.has(_altar_id):
		close()


func _on_event(entry: Dictionary) -> void:
	var key := Protocol.as_string(Protocol.as_dict(entry.get("message")).get("key"))
	if visible and key == ENTERED_KEY:
		close()


func _on_rejected(seq: int, payload: Dictionary) -> void:
	if seq == 0 or seq != _sent_seq:
		return
	_sent_seq = 0
	var notice := RejectionPolicy.notice_message(payload)
	_set_notice(notice if not notice.is_empty() else {"key": REFUSED_KEY, "params": {}})
	_show_pick()
	# 보유 수·`offerable` 이 바뀌었을 수 있다(`dungeon.offer_*`)
	_sender.send_action("request_inventory")


func _on_timed_out(seq: int, _label: String) -> void:
	if seq == 0 or seq != _sent_seq:
		return
	_sent_seq = 0
	_set_notice({"key": NO_ANSWER_KEY, "params": {}})
	_show_pick()


func _set_notice(message: Dictionary) -> void:
	_notice_message = message
	_render_notice()


func _render_notice() -> void:
	if _translator == null:
		return
	_notice.visible = not _notice_message.is_empty()
	var waiting := Protocol.as_string(_notice_message.get("key")) == WAITING_KEY
	_notice.add_theme_color_override("font_color", MUTED_COLOR if waiting else WARN_COLOR)
	_notice.text = "" if _notice_message.is_empty() else _translator.render(_notice_message)
