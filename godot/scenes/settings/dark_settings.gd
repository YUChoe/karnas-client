class_name DarkSettings
extends VBoxContainer

## 설정 화면의 "어두운 곳의 밝기" 칸. 어둠 막의 색만 바꾼다. 무엇이 보이는지(`RoomSight`)는 이 값을 보지 않는다.
## 서버가 기능 `light` 를 알리지 않으면 어두운 방이 없으므로 숨긴다.

const HINT_WIDTH := 420.0

var _translator: TranslatorService = null
var _config: ClientConfig = null
var _state: GameStateStore = null
var _label := Label.new()
var _levels := OptionButton.new()
var _hint := Label.new()


## 설정 화면에 붙이고 저장된 값을 건다. 방 전환 효과 다음, 게임패드 칸 앞이다
static func attach(
	settings: SettingsScreen, translator: TranslatorService, config: ClientConfig, state: GameStateStore
) -> DarkSettings:
	var box := DarkSettings.new()
	box.name = "DarkSettings"
	box._translator = translator
	box._config = config
	box._state = state
	settings.add_child(box)
	settings.move_child(box, settings.get_node("%RoomTransitionCheck").get_index() + 1)
	settings.visibility_changed.connect(box.refresh)
	translator.locale_changed.connect(func(_locale: String) -> void: box.refresh())
	box._levels.select(config.dark_brightness)
	RoomDark.brightness = config.dark_brightness
	box.refresh()
	return box


func _init() -> void:
	var row := HBoxContainer.new()
	row.add_child(_label)
	for i: int in RoomLight.AMBIENT.size():
		_levels.add_item("", i)
	row.add_child(_levels)
	add_child(row)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.custom_minimum_size.x = HINT_WIDTH
	add_child(_hint)
	_levels.item_selected.connect(_on_selected)


func refresh() -> void:
	visible = _state.has_feature(Protocol.FEATURE_LIGHT)
	_label.text = _translator.t("ui.settings.dark")
	_hint.text = _translator.t("ui.settings.dark.hint")
	for i: int in _levels.item_count:
		_levels.set_item_text(i, _translator.t("ui.settings.dark.%d" % i))


func _on_selected(index: int) -> void:
	_config.dark_brightness = index
	_config.save()
	RoomDark.brightness = index
