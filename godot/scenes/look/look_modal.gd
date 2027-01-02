class_name LookModal
extends Control

## 외형 만들기·바꾸기 화면(spec.client.char-appearance design 3장, 목업 1·2).
##
## 화면 전체를 덮는 막이다. 만들기는 `player_state.look_confirmed` 가 거짓이면 열리고 정할 때까지
## 닫히지 않는다(Esc 도 받지 않는다). 바꾸기는 튜토리얼 전 상태 화면 단추(무료) 또는 재단사 대화의
## `input.kind = "look"` 로 열린다. 보낸 `look_set` 의 응답이 올 때까지 단추를 잠근다. 거절은 화면
## 안 안내 줄에 보이고, `COST_CHANGED` 면 서버가 알린 비용으로 다시 확인받는다.
##
## 탐험 화면이 보일 때만 보인다(`set_gate`). 연결이 끊겨 로그인 화면으로 가면 숨는다. 열려 있는 동안
## 마우스와 키를 모두 받아 뒤의 탐험 화면을 조작하지 못하게 한다.

signal open_changed(open: bool)
## 재단사 대화의 돌아가기 선택지를 보내 달라(바꾸기 취소)
signal back_requested()

const VERB := "look_set"
const VERB_STATE := "request_state"

var _state: GameStateStore = null
var _translator: TranslatorService = null
var _sender: ActionSender = null
var _edit: LookEdit = null
var _refs: Dictionary = {}
var _tab := "head"
var _seq := 0
## 응답이 오지 않는 보내기(바뀐 것 없음, 서버가 seq 응답을 보내지 않는다)를 기다리는 중
var _waiting_state := false
## 그때 함께 보낸 상태 요청
var _state_seq := 0
var _gate := false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_rng.randomize()


func bind(state: GameStateStore, translator: TranslatorService, sender: ActionSender) -> void:
	_state = state
	_translator = translator
	_sender = sender
	_translator.locale_changed.connect(func(_locale: String) -> void: _apply_texts())
	_state.inventory_changed.connect(refresh)
	if _sender != null:
		_sender.request_rejected.connect(_on_rejected)
		_sender.request_settled.connect(_on_settled)
		_sender.request_timed_out.connect(_on_timed_out)


func is_active() -> bool:
	return _edit != null


func mode() -> int:
	return _edit.mode if _edit != null else -1


func edit() -> LookEdit:
	return _edit


## 탐험 화면이 보이는가. 거짓이면 열려 있어도 숨긴다
func set_gate(open: bool) -> void:
	_gate = open
	_update_visible()


func open_create(look: Variant) -> void:
	_open(LookEdit.new(look, LookEdit.Mode.CREATE))


## 바꾸기. per_item: 바뀐 항목 하나의 은화(재단사 대화의 `cost_per_item.silver`)
func open_change(look: Variant, edit_mode: LookEdit.Mode, per_item: int = 0) -> void:
	_open(LookEdit.new(look, edit_mode, per_item))


func close() -> void:
	if _edit == null:
		return
	_edit = null
	_seq = 0
	_state_seq = 0
	_waiting_state = false
	_update_visible()


## Esc. 만들기는 닫지 않고 삼킨다. 바꾸기는 취소다
func handle_escape() -> bool:
	if not visible:
		return false
	if _edit.mode != LookEdit.Mode.CREATE:
		cancel()
	return true


## 뒤 화면(방 이동·감정 표현 숫자키)에 키가 가지 않게 막는다. 조립 지점 맨 뒤 자식이라 먼저 받는다
func _unhandled_key_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed(KeyBindings.CLOSE):
		handle_escape()
	get_viewport().set_input_as_handled()


func cancel() -> void:
	if _edit == null or _edit.mode == LookEdit.Mode.CREATE:
		return
	var npc := _edit.mode == LookEdit.Mode.NPC
	close()
	if npc:
		back_requested.emit()


func revert() -> void:
	if _edit != null and not _busy():
		_edit.revert()
		refresh()


func randomize_look() -> void:
	if _edit != null and not _busy():
		_edit.randomize_draft(_rng)
		refresh()


## 이 서버에서 그린 초상화를 고를 수 있는가
func can_pick_portrait() -> bool:
	return _state != null and _state.has_feature(Protocol.FEATURE_PORTRAITS)


func pick_portrait(id: String) -> void:
	if _edit != null and not _busy():
		_edit.set_portrait(id)
	refresh()


func show_tab(tab: String) -> void:
	_tab = tab if tab != "portrait" or can_pick_portrait() else "head"
	var rows: LookRows = _refs.get("rows")
	if rows == null:
		return
	var tabs: Dictionary = _refs.get("tabs")
	for name: Variant in tabs:
		var node: Button = tabs[name]
		node.set_pressed_no_signal(name == _tab)
	var keys: Array[String] = []
	keys.assign(LookLayout.TABS[_tab])
	var picker: LookPortraits = _refs.get("portraits")
	if picker != null:
		picker.visible = _tab == "portrait"
		var scroll: ScrollContainer = _refs.get("rows_scroll")
		scroll.visible = not picker.visible
	rows.trait_hints = BodyTraits.has_traits(_state.player)
	rows.setup(keys, _translator, true)
	refresh()


## 보낸다. keep: 받은 외형 그대로(만들기의 "지금 모습 그대로")
func submit(keep: bool) -> void:
	if _edit == null or _busy() or _sender == null:
		return
	var unchanged := keep or _edit.changed().is_empty()
	if unchanged and _edit.mode == LookEdit.Mode.FREE:
		close()
		return
	_set_notice("")
	_seq = _sender.send_action(VERB, "", _edit.params(keep))
	if _seq == 0:
		return
	if unchanged:
		# 바뀐 키가 없으면 서버는 seq 응답(`player_state`)을 보내지 않는다. 만들기는 상태를 다시 받아
		# `look_confirmed` 로 닫고, 재단사는 다음 대사가 닫는다
		_seq = 0
		_waiting_state = true
		if _edit.mode == LookEdit.Mode.CREATE:
			_state_seq = _sender.send_action(VERB_STATE)
	refresh()


## 서버 상태가 바뀌었다(`LookEntry`). 만들기는 정해졌으면 닫는다
func on_player_changed() -> void:
	if _edit != null and _edit.mode == LookEdit.Mode.CREATE \
			and Protocol.as_bool(_state.player.get("look_confirmed"), true):
		close()


func refresh() -> void:
	if _edit == null or _refs.is_empty():
		return
	# 옷은 받은 `look` 에 이미 있다. 투구·사슬 등 재질 겉모습만 따로 얹는다
	var gear := Protocol.as_dict(_state.player.get("gear_look"))
	var tint: Variant = null
	var next: Dictionary = {}
	var preview: LookPreview = _refs.get("preview")
	if _edit.mode == LookEdit.Mode.CREATE:
		var shapes: LookRows = _refs.get("shapes")
		var colours: LookRows = _refs.get("colours")
		shapes.refresh(_edit)
		colours.refresh(_edit)
		next = LookLayers.figure(_edit.draft, gear)
		preview.show_figures({}, next, "", _edit.portrait)
	else:
		var skin_toggle: CheckButton = _refs.get("skin")
		if skin_toggle.button_pressed:
			tint = Appearance.tint_colour(EntityGroups.self_entity(_state.player))
		var rows: LookRows = _refs.get("rows")
		rows.refresh(_edit)
		next = LookLayers.figure(_edit.draft, gear, tint)
		preview.show_figures(LookLayers.figure(_edit.original, gear, tint), next, _edit.original_portrait, _edit.portrait)
		_refresh_cost()
	var picker: LookPortraits = _refs.get("portraits")
	if picker != null:
		picker.refresh(_edit, next, preview.live_face())
	_refresh_trait()
	var busy := _busy()
	for key: String in ["random", "keep", "confirm", "revert", "apply"]:
		var node: Button = _refs.get(key)
		if node != null:
			node.disabled = busy or (key == "apply" and _edit.changed().is_empty())
	if busy:
		_set_notice(_translator.t("ui.look.waiting"))


func _open(next: LookEdit) -> void:
	_edit = next
	if can_pick_portrait():
		_edit.start_portrait(Protocol.as_string(_state.player.get("portrait")))
	_seq = 0
	_state_seq = 0
	_waiting_state = false
	for child: Node in get_children():
		if child is FocusKeeper:
			continue  # 게임패드 포커스(4단계)는 다시 그려도 남긴다
		remove_child(child)
		child.queue_free()
	_refs = LookLayout.build_create(self) if next.mode == LookEdit.Mode.CREATE else LookLayout.build_change(self)
	if next.mode == LookEdit.Mode.CREATE:
		var shapes: LookRows = _refs.get("shapes")
		var colours: LookRows = _refs.get("colours")
		_wire_rows(shapes)
		_wire_rows(colours)
	else:
		_wire_rows(_refs.get("rows"))
	_apply_texts()
	_update_visible()


func _wire_rows(rows: LookRows) -> void:
	rows.value_changed.connect(func(key: String, id: String) -> void:
		if not _busy():
			_edit.set_value(key, id)
			refresh())
	rows.stepped.connect(func(key: String, delta: int) -> void:
		if not _busy():
			_edit.step(key, delta)
			refresh())


func _apply_texts() -> void:
	if _edit == null or _translator == null:
		return
	var t := _translator
	var texts: Dictionary = {}
	if _edit.mode == LookEdit.Mode.CREATE:
		texts = {
			"title": "ui.look.create.title", "subtitle": "ui.look.create.subtitle", "shape_title": "ui.look.shape",
			"colour_title": "ui.look.colour", "note": "ui.look.outfit_note", "footnote": "ui.look.footnote",
			"random": "ui.look.random", "keep": "ui.look.keep", "confirm": "ui.look.confirm",
			"portrait_title": "ui.look.tab.portrait",
		}
		var shapes: LookRows = _refs.get("shapes")
		var colours: LookRows = _refs.get("colours")
		shapes.trait_hints = BodyTraits.has_traits(_state.player)
		shapes.setup(LookLayout.CREATE_SHAPES, t, false)
		colours.setup(LookLayout.CREATE_COLOURS, t, false)
		var preview: LookPreview = _refs.get("preview")
		preview.captions = {"turn": t.t("ui.look.preview.turn")}
	else:
		var npc := _edit.mode == LookEdit.Mode.NPC
		texts = {
			"title": "ui.look.change.title" if npc else "ui.look.free.title", "close": "ui.look.close",
			"skin": "ui.look.overlay.skin", "revert": "ui.look.revert",
			"cancel": "ui.look.cancel",
		}
		var speaker: Label = _refs.get("speaker")
		var line: Label = _refs.get("line")
		speaker.text = t.pick(Protocol.as_dict(_state.dialogue.get("speaker")).get("name")) if npc else ""
		line.text = _npc_line() if npc else ""
		line.visible = npc
		var tabs: Dictionary = _refs.get("tabs")
		for tab: Variant in tabs:
			var node: Button = tabs[tab]
			node.text = t.t("ui.look.tab." + Protocol.as_string(tab))
		var preview: LookPreview = _refs.get("preview")
		preview.captions = {"before": t.t("ui.look.preview.before"), "after": t.t("ui.look.preview.after"),
			"turn": t.t("ui.look.preview.turn")}
	for key: String in texts:
		var node: Variant = _refs.get(key)
		if node is Label:
			var text_label: Label = node
			text_label.text = t.t(texts[key])
		elif node is Button:
			var text_button: Button = node
			text_button.text = t.t(texts[key])
	var picker: LookPortraits = _refs.get("portraits")
	if picker != null:
		picker.set_own_name(t.t("ui.look.portrait.own"))
	if _edit.mode != LookEdit.Mode.CREATE:
		show_tab(_tab)
	else:
		refresh()


## 재단사의 마지막 대사
func _npc_line() -> String:
	var lines := Protocol.as_array(_state.dialogue.get("lines"))
	if lines.is_empty():
		return ""
	return DialogueModal.line_text({"who": DialogueTranscript.WHO_NPC, "text": lines[lines.size() - 1]},
		Protocol.as_dict(_state.dialogue.get("speaker")).get("name"), _translator)


func _refresh_cost() -> void:
	var count := _edit.changed().size()
	var cost: Label = _refs.get("cost")
	var apply: Button = _refs.get("apply")
	if _edit.per_item > 0:
		cost.text = _translator.t("ui.look.cost", {"count": count, "cost": _edit.cost(), "each": _edit.per_item,
			"have": _state.silver()})
		apply.text = _translator.t("ui.look.apply", {"cost": _edit.cost()})
	else:
		cost.text = _translator.t("ui.look.cost_free", {"count": count})
		apply.text = _translator.t("ui.look.apply_free")


## 화면 아래 기준 체형 안내(item 178). 서버가 보내지 않으면 만들기는 예전 각주, 바꾸기는 빈 줄이다
func _refresh_trait() -> void:
	var player := _state.player
	var shown := BodyTraits.has_traits(player)
	var footnote: Label = _refs.get("footnote")
	if footnote != null:
		footnote.text = (_translator.render(BodyTraits.footnote(player)) if shown
			else _translator.t("ui.look.footnote"))
	var trait_line: Label = _refs.get("trait")
	if trait_line != null:
		trait_line.visible = shown
		trait_line.text = _translator.render(BodyTraits.footnote(player)) if shown else ""


func _busy() -> bool:
	return _seq != 0 or _waiting_state


func _set_notice(text: String) -> void:
	var notice: Label = _refs.get("notice")
	if notice != null:
		notice.text = text


func _update_visible() -> void:
	var open := _edit != null and _gate
	if open != visible:
		visible = open
		open_changed.emit(open)


func _on_settled(seq: int, _label: String, message_type: String) -> void:
	# 상태를 다시 받았는데 아직 정해지지 않았다(`on_player_changed` 가 닫지 않았다). 잠금만 푼다
	if seq != 0 and seq == _state_seq:
		_state_seq = 0
		_waiting_state = false
		refresh()
		return
	if seq == 0 or seq != _seq or message_type == Protocol.ACTION_REJECTED:
		return
	_seq = 0
	close()


func _on_rejected(seq: int, payload: Dictionary) -> void:
	if seq == 0 or seq != _seq:
		return
	_seq = 0
	var code := Protocol.as_string(payload.get("reason_code"))
	var message := Protocol.as_dict(payload.get("message"))
	if code == Protocol.COST_CHANGED:
		_edit.server_cost = Protocol.as_int(Protocol.as_dict(message.get("params")).get("cost"), _edit.cost())
	elif code == Protocol.INVALID_LOOK:
		push_warning("외형 값이 서버 카탈로그와 다릅니다: %s" % message)
		_edit.draft = Looks.normalize(_edit.draft)
		if Protocol.as_string(Protocol.as_dict(message.get("params")).get("key")) == LookEdit.PORTRAIT:
			_edit.set_portrait(_edit.original_portrait)
	var notice := RejectionPolicy.notice_message(payload)
	refresh()
	_set_notice(_translator.render(notice) if not notice.is_empty() else "")


func _on_timed_out(seq: int, _label: String) -> void:
	if seq == 0 or seq != _seq:
		return
	_seq = 0
	refresh()
	_set_notice(_translator.t("ui.look.timeout"))
