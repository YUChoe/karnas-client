class_name HudVitals
extends HBoxContainer

## HUD 의 HP·기력 막대와 수치, Condition_Text 꼬리표(UI/UX R1).
##
## `player_state` 를 받을 때마다 다시 그린다. 문턱을 넘나들 때만
## `condition_logged` 를 내보내고 탐험 화면이 그것을 일반 로그 한 줄로 남긴다.
##
## 꼬리표 옆에 상태 아이콘을 둔다(전투 중, 휴식, 과적, HP·기력 부족). 클라이언트가 지금 아는
## 상태만 보이고 서버의 상태 이상(중독 등)은 시스템이 없어 칸을 두지 않는다.

signal condition_logged(key: String)

@onready var _hp_name: Label = %HpName
@onready var _hp_bar: ProgressBar = %HpBar
@onready var _hp_value: Label = %HpValue
@onready var _stamina_name: Label = %StaminaName
@onready var _stamina_bar: ProgressBar = %StaminaBar
@onready var _stamina_value: Label = %StaminaValue
@onready var _tag: Label = %ConditionTag

const ICON_EDGE := 32
## 상태 → [아이콘 번호, 툴팁 번역 키]. 보이는 순서다
const STATUS_ICONS := {
	"combat": [ItemIcons.STATUS_COMBAT, "ui.combat.title"],
	"resting": [ItemIcons.STATUS_RESTING, "ui.status.resting"],
	"overweight": [ItemIcons.STATUS_OVERWEIGHT, "ui.status.overweight"],
	"wounded": [ItemIcons.STATUS_HP_LOW, Condition.KEY_WOUNDED],
	"winded": [ItemIcons.STATUS_STAMINA_LOW, Condition.KEY_WINDED],
}

var _state: GameStateStore = null
var _translator: TranslatorService = null
## 직전에 판정한 플레이어. 세션이 바뀌어 비면 다음 상태는 넘나듦으로 보지 않는다
var _previous: Dictionary = {}
## 상태 이름 → 아이콘 칸
var _status_icons: Dictionary[String, TextureRect] = {}


func bind(state: GameStateStore, translator: TranslatorService) -> void:
	_state = state
	_translator = translator
	_build_status_icons()
	_state.player_changed.connect(_on_player_changed)
	_state.combat_changed.connect(_render)
	_translator.locale_changed.connect(func(_locale: String) -> void: _render())
	_on_player_changed()


func _on_player_changed() -> void:
	var player := _state.player
	for key: String in Condition.log_keys(_previous, player):
		condition_logged.emit(key)
	_previous = player.duplicate()
	_render()


func _render() -> void:
	if _state == null or _translator == null:
		return
	var player := _state.player
	_hp_name.text = _translator.t("ui.hud.hp")
	_stamina_name.text = _translator.t("ui.hud.stamina")
	_fill(_hp_bar, _hp_value, player.get("hp"), player.get("max_hp"))
	_fill(_stamina_bar, _stamina_value, player.get("stamina"), player.get("max_stamina"))
	var tags: Array[String] = []
	for key: String in Condition.tag_keys(player):
		tags.append(_translator.t(key))
	_tag.text = " ".join(tags)
	_render_status_icons(player)


func _build_status_icons() -> void:
	for status: String in STATUS_ICONS:
		var info: Array = STATUS_ICONS[status]
		var icon := IconSheet.make_rect(Protocol.as_int(info[0]), ICON_EDGE)
		# 툴팁을 받으려면 마우스를 받아야 한다
		icon.mouse_filter = Control.MOUSE_FILTER_PASS
		icon.visible = false
		add_child(icon)
		_status_icons[status] = icon


func _render_status_icons(player: Dictionary) -> void:
	var active := {
		"combat": not _state.combat.is_empty() and not Protocol.as_bool(_state.combat.get("is_over")),
		"resting": Protocol.as_bool(player.get("resting")),
		"overweight": CarryLoad.is_over(player),
		"wounded": Condition.hp_band(player) == Condition.BAND_LOW,
		"winded": Condition.stamina_band(player) == Condition.BAND_LOW,
	}
	for status: String in _status_icons:
		var icon := _status_icons[status]
		var info: Array = STATUS_ICONS[status]
		icon.visible = Protocol.as_bool(active.get(status))
		icon.tooltip_text = _translator.t(Protocol.as_string(info[1]),
			{"multiplier": CarryLoad.multiplier(player)})


func _fill(bar: ProgressBar, label: Label, value: Variant, maximum: Variant) -> void:
	var top := maxf(0.0, Protocol.as_float(maximum))
	var current := clampf(Protocol.as_float(value), 0.0, top)
	bar.max_value = maxf(top, 1.0)
	bar.value = current
	label.text = _translator.t("ui.hud.amount", {"value": current, "max": top})
