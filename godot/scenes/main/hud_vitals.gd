class_name HudVitals
extends HBoxContainer

## HUD 의 HP·기력 막대와 수치, Condition_Text 꼬리표(UI/UX R1).
##
## `player_state` 를 받을 때마다 다시 그린다. 문턱을 넘나들 때만
## `condition_logged` 를 내보내고 탐험 화면이 그것을 일반 로그 한 줄로 남긴다.

signal condition_logged(key: String)

@onready var _hp_name: Label = %HpName
@onready var _hp_bar: ProgressBar = %HpBar
@onready var _hp_value: Label = %HpValue
@onready var _stamina_name: Label = %StaminaName
@onready var _stamina_bar: ProgressBar = %StaminaBar
@onready var _stamina_value: Label = %StaminaValue
@onready var _tag: Label = %ConditionTag

var _state: GameStateStore = null
var _translator: TranslatorService = null
## 직전에 판정한 플레이어. 세션이 바뀌어 비면 다음 상태는 넘나듦으로 보지 않는다
var _previous: Dictionary = {}


func bind(state: GameStateStore, translator: TranslatorService) -> void:
	_state = state
	_translator = translator
	_state.player_changed.connect(_on_player_changed)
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


func _fill(bar: ProgressBar, label: Label, value: Variant, maximum: Variant) -> void:
	var top := maxf(0.0, Protocol.as_float(maximum))
	var current := clampf(Protocol.as_float(value), 0.0, top)
	bar.max_value = maxf(top, 1.0)
	bar.value = current
	label.text = _translator.t("ui.hud.amount", {"value": current, "max": top})
