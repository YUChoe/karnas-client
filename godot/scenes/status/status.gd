class_name StatusScreen
extends Control

## 상태 모달(item 203). 게임 화면 전체를 덮는 막 위에 돌 판 창을 띄운다(`StatusEntry`).
## 헤더의 [닫기]·`Esc`·`C` 로 닫는다. 열려 있는 동안 마우스는 막이 받고 키는 이 노드가 받아
## 뒤 탐험 화면이 움직이지 않는다. 창이 화면보다 크면 본문만 스크롤한다.
##
## `player_state` 가 필요한 값을 모두 담는다. 별도 요청 없이 상태 저장소를 본다.
## 레벨은 없다(서버에 필드가 없다). 상대적 강함은 능력치와 HP 로 나타낸다.
##
## 스탯 행은 `이름  기본값  +체형 보정(체형)  (+장비 보너스)  [흡수 (비용)]` 이다. 판정은 `EolRules` 가
## 하고 이 화면은 그리기만 한다. 방을 옮기면 성소 여부가 바뀌므로 다시 그린다.

signal closed()
## 열리거나 닫혔다. 탐험 화면이 뒤 화면의 키 입력을 막고 푼다
signal open_changed(open: bool)
signal action_requested(verb: String, target_id: String, params: Dictionary)
## "외형 고치기". 튜토리얼 전(`look_free`)에만 보이고 그 뒤에는 재단사 안내가 선다(spec.client.char-appearance requirements C2.1)
signal look_requested()

## 기본 스탯 6종. `base_stats` 는 `players.stat_*` 열, `stats` 는 장비를 더한
## 효과 스탯이다.
const STATS: Array[String] = [
	"strength", "dexterity", "constitution",
	"intelligence", "wisdom", "charisma",
]

@onready var _frame: PanelContainer = %Frame
@onready var _title: Label = %StatusTitle
@onready var _close: Button = %StatusClose
@onready var _look: Button = %LookButton
@onready var _look_guide: Label = %LookGuide
@onready var _identity: Label = %IdentityLabel
@onready var _faction: Label = %FactionLabel
@onready var _hp: Label = %HpLabel
@onready var _stamina: Label = %StaminaLabel
@onready var _resting: Label = %RestingLabel
@onready var _overweight: Label = %OverweightLabel
@onready var _stats_title: Label = %StatsTitle
@onready var _eol: Label = %EolLabel
@onready var _stats: GridContainer = %StatRows
@onready var _eol_notice: Label = %EolNotice
@onready var _bonuses_title: Label = %BonusesTitle
@onready var _bonuses: Label = %BonusesLabel
@onready var _effects_title: Label = %EffectsTitle
@onready var _effects: Label = %EffectsLabel
@onready var _reputation_title: Label = %ReputationTitle
@onready var _reputation: GridContainer = %ReputationRows
@onready var _general_title: Label = %GeneralSkillsTitle
@onready var _general: GridContainer = %GeneralSkillRows
@onready var _skills_title: Label = %SkillsTitle
@onready var _skills: GridContainer = %SkillRows
@onready var _rename_label: Label = %RenameLabel
@onready var _rename_edit: LineEdit = %RenameEdit
@onready var _rename_button: Button = %RenameButton
@onready var _rename_note: Label = %RenameNote
@onready var _notice: Label = %StatusNotice

var _state: GameStateStore = null
var _translator: TranslatorService = null
## 머리줄 왼쪽의 내 얼굴
var _portrait := FaceView.new(128.0)
## 서버만 판정하는 이름 거절(예약어·NPC·중복). 칸을 고칠 때까지 보인다
var _rename_server_key := ""

## 창 최대 크기와 화면 대비 비율
const MAX_SIZE := Vector2(960, 700)
const FILL := 0.94

## 탐험 화면이 보이는가. 거짓이면 열 수 없고 열려 있던 것도 닫는다
var _gate := false


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	resized.connect(_fit)
	_fit()
	TextSize.apply(%RenameNote as Label, 13)
	_close.pressed.connect(close)
	_look.pressed.connect(close)
	_look.pressed.connect(look_requested.emit)
	_rename_button.pressed.connect(_on_rename_pressed)
	_rename_edit.text_submitted.connect(func(_text: String) -> void: _on_rename_pressed())
	_rename_edit.text_changed.connect(_on_rename_changed)
	_title.get_parent().add_child(_portrait)
	_title.get_parent().move_child(_portrait, 0)
	# 초상이 머리줄을 높이므로 단추는 늘이지 않고 가운데에 둔다
	for child: Node in _title.get_parent().get_children():
		if child is Button:
			(child as Button).size_flags_vertical = Control.SIZE_SHRINK_CENTER


func bind(state: GameStateStore, translator: TranslatorService) -> void:
	_state = state
	_translator = translator
	_state.account_changed.connect(_rename_edit.set_text.bind(""))
	_state.account_changed.connect(_on_rename_changed.bind(""))
	_state.player_changed.connect(_refresh)
	_state.room_changed.connect(_refresh)
	_state.event_received.connect(_on_event)
	_translator.locale_changed.connect(_on_locale_changed)
	apply_texts()


func apply_texts() -> void:
	if _translator == null:
		return
	_title.text = _translator.t("ui.status.title")
	_close.text = _translator.t("ui.status.close")
	_look.text = _translator.t("ui.status.look")
	_look_guide.text = _translator.t("ui.status.look_guide")
	_stats_title.text = _translator.t("ui.status.stats")
	_bonuses_title.text = _translator.t("ui.status.bonuses")
	_effects_title.text = _translator.t("ui.status.effects")
	_reputation_title.text = _translator.t("ui.status.reputation")
	_skills_title.text = _translator.t("ui.status.skills")
	_general_title.text = _translator.t("ui.status.general_skills")
	_rename_label.text = _translator.t("ui.status.rename")
	_rename_button.text = _translator.t("ui.status.rename")
	_rename_edit.placeholder_text = _translator.t("ui.status.rename_placeholder")
	_refresh_rename_note()
	_refresh()


func set_gate(open: bool) -> void:
	_gate = open
	if not open:
		close()


## 열 때 최신 상태를 요청한다. 이미 열려 있거나 탐험 화면이 가려져 있으면 아무것도 하지 않는다.
func open() -> void:
	if visible or not _gate:
		return
	visible = true
	_fit()
	open_changed.emit(true)
	on_opened()


func close() -> void:
	if not visible:
		return
	visible = false
	open_changed.emit(false)
	closed.emit()


func toggle() -> void:
	if visible:
		close()
	else:
		open()


## Esc. 열려 있으면 닫는다.
func handle_escape() -> bool:
	if not visible:
		return false
	close()
	return true


## `C` 로 열고 닫는다. 열려 있는 동안 소지품·기록 키(I, J)만 아래로 넘기고 나머지 키는
## 뒤 화면으로 보내지 않는다. 문자 입력 중에는 받지 않는다.
func _unhandled_key_input(event: InputEvent) -> void:
	if not _gate or KeyBindings.is_typing(get_viewport()):
		return
	if event.is_action_pressed(KeyBindings.TOGGLE_STATUS):
		toggle()
	elif not visible or event.is_action_pressed(KeyBindings.TOGGLE_INVENTORY) \
			or event.is_action_pressed(KeyBindings.TOGGLE_JOURNAL):
		return
	elif event.is_action_pressed(KeyBindings.CLOSE):
		close()
	if is_inside_tree(): get_viewport().set_input_as_handled()


## 창을 화면 가운데에 둔다. 크기는 화면의 94% 와 최대 크기 중 작은 쪽이다.
func _fit() -> void:
	if _frame == null:
		return
	_frame.size = Vector2(minf(size.x * FILL, MAX_SIZE.x), minf(size.y * FILL, MAX_SIZE.y))
	_frame.position = ((size - _frame.size) / 2.0).floor()


## 화면에 들어올 때 최신 상태를 요청한다.
func on_opened() -> void:
	_notice.text = ""
	action_requested.emit("request_state", "", {})


## 이름 변경이 거절됐다. 서버가 보낸 문구를 그대로 보인다. 이름 규칙 거절은
## 이름 칸 아래에 둔다.
func show_rejection(payload: Dictionary) -> void:
	if _translator == null:
		return
	# 숙련 흡수 거절(`skill.absorb.not_enough`)은 숙련 id 를 싣는다. 이름으로 바꿔 보인다
	var message: Dictionary = WeaponSkills.named_message(Protocol.as_dict(payload.get("message")),
		Protocol.as_array(_state.inventory.get("items")), Protocol.as_array(_state.player.get("skills")))
	var rule_key := Protocol.as_string(message.get("key"))
	if AccountRules.field_of(rule_key) == "display_name":
		_rename_server_key = rule_key
		_refresh_rename_note()
		return
	var text := _translator.render(message)
	# 거절에 번역 키가 없으면 코드별 안내로 떨어진다
	if text.is_empty():
		var key := RejectionPolicy.notice_key(
			Protocol.as_string(payload.get("reason_code")))
		text = "" if key.is_empty() else _translator.t(key)
	_notice.text = text
	(%Cosmetics as StatusCosmetics).on_rejected(payload)


func _refresh() -> void:
	if _state == null or _translator == null:
		return

	var player := _state.player
	_look.visible = Protocol.as_bool(player.get("look_free"))
	_look_guide.visible = player.get("look_free") is bool and not _look.visible
	_refresh_portrait()
	var me := StatusCosmetics.worn_entity(_state)
	StatusCosmetics.paint(_identity, Appearance.name_colour(me))
	_identity.text = _translator.t("ui.status.identity", {
		"display_name": Appearance.display_name(me, _name_text(player.get("display_name")), _translator),
		"username": Protocol.as_string(player.get("username"), "?"),
	})

	var faction := Protocol.as_string(player.get("faction_id"))
	_faction.text = (_translator.t("ui.status.no_faction") if faction.is_empty()
		else _translator.t("ui.status.faction", {
			"faction": ReputationView.faction_name(_translator, faction)}))

	_hp.text = _translator.t("ui.status.hp", {
		"hp": Protocol.as_int(player.get("hp")),
		"max_hp": Protocol.as_int(player.get("max_hp")),
	})
	_stamina.text = _translator.t("ui.status.stamina", {
		"stamina": Protocol.as_float(player.get("stamina")),
		"max_stamina": Protocol.as_float(player.get("max_stamina")),
	})

	_resting.visible = Protocol.as_bool(player.get("resting"))
	_resting.text = _translator.t("ui.status.resting")

	# 휴식 표시 옆에 둔다. 둘 다 같은 줄의 짧은 문구라 겹치지 않는다
	_overweight.visible = CarryLoad.is_over(player)
	_overweight.text = _translator.t("ui.status.overweight", {
		"multiplier": CarryLoad.multiplier(player)})
	_overweight.tooltip_text = _translator.t("ui.status.overweight_hint")
	# 서버 8 은 짐 단계를 보낸다. 배율 앞에 단계 이름을, 안내에 단계별 효과를 보인다
	var stage_key := CarryLoad.stage_key(player)
	if not stage_key.is_empty():
		_overweight.text = _translator.t("ui.status.overweight_stage", {
			"stage": _translator.t(stage_key), "multiplier": CarryLoad.multiplier(player)})
		_overweight.tooltip_text = _translator.t(stage_key + ".hint")

	_refresh_eol(player)
	_refresh_stats(player)
	_bonuses.text = _pairs_text(Protocol.as_dict(player.get("equipment_bonuses")))
	_effects.text = _pairs_text(Protocol.as_dict(player.get("temporary_effects")))
	_refresh_reputation(player)
	_refresh_skills(player)


## 숙련 행: 숙련 이름(쥔 무기 표시), 단계 이름, 연습치/다음 문턱, 흡수 버튼(서버 8 `skills`).
## 흡수 버튼은 EoL 비용을 보이며 전문이면 없다. 해금·성소·보유량 판정은 스탯 버튼과 같다.
## 무기 숙련은 필드가 없는 옛 서버에서 통째로 숨기고, 빈 목록이면 안내 한 줄을 보인다.
## 일반 스킬(지구력·대화·직감, item 178)은 항목이 있을 때만 보인다. 흡수 버튼은 서버가
## `eol_cost` 를 준 것(지금은 확정된 지구력)에만 붙는다.
func _refresh_skills(player: Dictionary) -> void:
	var general := WeaponSkills.general_entries(player)
	_general_title.visible = not general.is_empty()
	_general.visible = not general.is_empty()
	_fill_skill_rows(_general, general, player)

	var shown := WeaponSkills.has_skills(player)
	_skills_title.visible = shown
	_skills.visible = shown
	var entries := WeaponSkills.entries(player)
	_fill_skill_rows(_skills, entries, player)
	if shown and entries.is_empty():
		var none := Label.new()
		none.text = _translator.t("ui.status.skills_none")
		_skills.add_child(none)


func _fill_skill_rows(grid: GridContainer, entries: Array[Dictionary], player: Dictionary) -> void:
	for child: Node in grid.get_children():
		grid.remove_child(child)
		child.queue_free()
	var items := Protocol.as_array(_state.inventory.get("items"))
	var skills := Protocol.as_array(player.get("skills"))
	for entry: Dictionary in entries:
		var name := Label.new()
		name.custom_minimum_size = Vector2(110, 0)
		name.text = _translator.text_of(WeaponSkills.name_value(Protocol.as_string(entry.get("id")), items, skills))
		if Protocol.as_bool(entry.get("wielded")):
			name.text = _translator.t("ui.status.skill_wielded", {"name": name.text})
		grid.add_child(name)

		var tier := Label.new()
		tier.text = _translator.t(WeaponSkills.tier_key(Protocol.as_int(entry.get("tier"))))
		grid.add_child(tier)

		var progress := Label.new()
		var next: Variant = entry.get("next")
		progress.text = (_translator.t("ui.status.skill_progress_max", {"practice": Protocol.as_int(entry.get("practice"))})
			if next == null else _translator.t("ui.status.skill_progress", {
				"practice": Protocol.as_int(entry.get("practice")), "next": Protocol.as_int(next)}))
		grid.add_child(progress)
		grid.add_child(_skill_absorb_button(player, entry))


## 숙련 흡수 버튼. 전문이거나 EoL 요약이 없으면 빈 칸(격자 자리만 지킨다)
func _skill_absorb_button(player: Dictionary, entry: Dictionary) -> Control:
	var price := WeaponSkills.eol_cost(entry)
	if price < 0 or not EolRules.has_eol(player):
		return Control.new()
	var button := Button.new()
	button.text = _translator.t("ui.status.absorb", {"cost": price})
	button.disabled = EolRules.skill_block_reason(player, _state.room, price) != EolRules.OK
	button.pressed.connect(func() -> void:
		_notice.text = ""
		action_requested.emit("absorb", "", {"skill": Protocol.as_string(entry.get("id"))}))
	return button


## 세력별 평판 행: 세력 이름과 단계 이름(owner item 81: 값·막대는 보이지 않는다).
func _refresh_portrait() -> void:
	if _state == null:
		return
	var face := Faces.face_of(EntityGroups.self_entity(_state.player))
	_portrait.visible = not face.is_empty()
	_portrait.set_face(face)


func _refresh_reputation(player: Dictionary) -> void:
	for child: Node in _reputation.get_children():
		_reputation.remove_child(child)
		child.queue_free()

	var entries := ReputationView.entries(player)
	# 필드가 없는 옛 서버에서는 절째 숨긴다
	_reputation_title.visible = not entries.is_empty()
	_reputation.visible = not entries.is_empty()
	for entry: Dictionary in entries:
		var name := Label.new()
		name.custom_minimum_size = Vector2(110, 0)
		name.text = ReputationView.faction_name(_translator,
			Protocol.as_string(entry.get("faction_id")), entry.get("faction_name"))
		_reputation.add_child(name)

		var stage := Label.new()
		var key := ReputationView.stage_key(entry.get("standing"))
		stage.text = "" if key.is_empty() else _translator.t(key)
		_reputation.add_child(stage)


func _refresh_eol(player: Dictionary) -> void:
	var shown := EolRules.has_eol(player)
	_eol.visible = shown
	_eol_notice.visible = false
	if not shown:
		return
	_eol.text = _translator.t("ui.status.eol_held", {"held": EolRules.held(player)})
	var block := EolRules.screen_block(player, _state.room)
	if block != EolRules.OK:
		_eol_notice.visible = true
		_eol_notice.text = _translator.t("ui.status.eol_%s" % block)


func _refresh_stats(player: Dictionary) -> void:
	for child: Node in _stats.get_children():
		_stats.remove_child(child)
		child.queue_free()

	var absorbable := EolRules.has_eol(player)
	for stat: String in STATS:
		var name := Label.new()
		name.custom_minimum_size = Vector2(110, 0)
		name.text = _translator.t("ui.stat.%s" % stat)
		_stats.add_child(name)

		var value := Label.new()
		value.text = str(EolRules.base_value(player, stat))
		value.tooltip_text = _translator.t("ui.status.base")
		value.mouse_filter = Control.MOUSE_FILTER_PASS
		_stats.add_child(value)

		# 체형 보정("+1(성벽)")과 장비 보너스("(+2)")를 한 칸에 둔다
		var bonus := Label.new()
		var parts: Array[String] = []
		var from_body := BodyTraits.bonus_message(player, stat)
		if not from_body.is_empty():
			parts.append(_translator.render(from_body))
		var extra := EolRules.bonus(player, stat)
		if extra != 0:
			parts.append(_translator.t("ui.status.bonus", {"bonus": extra}))
		bonus.text = "  ".join(parts)
		_stats.add_child(bonus)

		if absorbable:
			_stats.add_child(_absorb_button(player, stat))
		else:
			# 격자 칸을 지킨다. 숨긴 칸은 GridContainer 가 건너뛴다
			_stats.add_child(Control.new())


func _absorb_button(player: Dictionary, stat: String) -> Button:
	var button := Button.new()
	var price := EolRules.cost(player, stat)
	button.text = (_translator.t("ui.status.eol_maxed") if price < 0
		else _translator.t("ui.status.absorb", {"cost": price}))
	button.disabled = EolRules.block_reason(player, _state.room, stat) != EolRules.OK
	button.pressed.connect(_on_absorb_pressed.bind(stat))
	return button


func _on_absorb_pressed(stat: String) -> void:
	_notice.text = ""
	action_requested.emit("absorb", "", {"stat": stat})


## 흡수·치장 성공 이벤트를 이 화면에도 보인다. 로그는 탐험 화면에 있다.
func _on_event(entry: Dictionary) -> void:
	if not visible or _translator == null:
		return
	var message: Dictionary = Protocol.as_dict(entry.get("message"))
	var key := Protocol.as_string(message.get("key"))
	if key.begins_with("eol.") or key.begins_with("wallet.skin_") or key.begins_with(WeaponSkills.EVENT_PREFIX):
		_notice.text = _translator.render(message)


## 장비 보너스와 임시 효과는 자유 형태 dict 다. 서버가 형태를 고정하지 않으므로
## 키와 값을 그대로 나열한다.
func _pairs_text(values: Dictionary) -> String:
	if values.is_empty():
		return _translator.t("ui.status.none")

	# 기본 스탯 키(장신구 보너스)는 스탯 이름으로, 숫자는 부호 붙은 정수로 보인다("체력 +1", "DEF +2")
	var parts: Array[String] = []
	for key: Variant in values:
		var name := Protocol.as_string(key)
		if STATS.has(name):
			name = _translator.t("ui.stat.%s" % name)
		var value: Variant = values[key]
		var shown := str(value)
		if value is int or value is float:
			var number := Protocol.as_int(value)
			shown = ("+%d" if number >= 0 else "%d") % number
		parts.append("%s %s" % [name, shown])
	return "  ".join(parts)


## 내 이름 값(문자열 또는 이름 없는 표기 번역 메시지)을 문장으로. 없으면 "?"
func _name_text(value: Variant) -> String:
	var name := _translator.text_of(value)
	return "?" if name.is_empty() else name


func _on_rename_pressed() -> void:
	var name := _rename_edit.text.strip_edges()
	if not AccountRules.display_name_error(name).is_empty():
		return
	_notice.text = ""
	_rename_edit.text = ""
	_rename_server_key = ""
	_refresh_rename_note()
	action_requested.emit("changename", "", {"display_name": name})


func _on_rename_changed(_text: String) -> void:
	_rename_server_key = ""
	_refresh_rename_note()


## 이름 칸 아래 안내와 변경 버튼. 빈 칸은 틀린 것으로 보이지 않지만 버튼은 꺼 둔다.
func _refresh_rename_note() -> void:
	var name := _rename_edit.text.strip_edges()
	var error_key := _rename_server_key
	if error_key.is_empty() and not name.is_empty():
		error_key = AccountRules.display_name_error(name)
	_rename_button.disabled = not AccountRules.display_name_error(name).is_empty()
	if _translator == null:
		return
	if error_key.is_empty():
		FieldNote.show_rule(_rename_note, _translator.t("ui.status.rename_rule", {
			"min": AccountRules.DISPLAY_NAME_MIN, "max": AccountRules.DISPLAY_NAME_MAX}))
	else:
		FieldNote.show_error(_rename_note,
			_translator.t(error_key, AccountRules.params_for(error_key)))


func _on_locale_changed(_locale: String) -> void:
	apply_texts()
