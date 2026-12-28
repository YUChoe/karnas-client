class_name PadSettings
extends VBoxContainer

## 설정 화면의 게임패드 칸(게임패드 design 7절 첫 판)과 설정 화면의 패드 포커스(5.2).
##
## 확인·취소 바꾸기(A↔B), 버튼 그림(자동, Xbox, PlayStation, Switch), 스틱 데드존(0.1~0.6), 진동(웹은 숨김).
## 저장은 `ClientConfig` 의 pad 절이다. 시작할 때(설정 화면을 묶을 때) 저장된 값을 건다.
## 패드가 연결되어 있거나 패드를 쓰고 있을 때만 보인다. 마우스·키보드만 쓰는 사람의 설정 화면은 그대로다.
##
## 설정 화면의 처음 포커스는 언어 선택이다. 로그아웃과 게임 끝내기는 패드 A 한 번으로 되지 않는다(`pad_confirm`).

var keeper: FocusKeeper = null

var _translator: TranslatorService = null
var _config: ClientConfig = null
var _title := Label.new()
var _swap := CheckButton.new()
var _glyphs_label := Label.new()
var _glyphs := OptionButton.new()
var _deadzone_label := Label.new()
var _deadzone := HSlider.new()
var _rumble := CheckButton.new()


## 설정 화면에 붙인다. `settings.gd` 의 `bind` 가 한 줄로 부른다.
static func attach(settings: SettingsScreen, translator: TranslatorService, config: ClientConfig) -> PadSettings:
	var pad := PadSettings.new()
	pad.name = "PadSettings"
	pad._translator = translator
	pad._config = config
	settings.add_child(pad)
	settings.move_child(pad, settings.get_node("%RoomTransitionCheck").get_index() + 1)
	var options := settings.locale_selector().get_node("%LocaleOptions") as Control
	# 끊긴 뒤에는 연결 상태 줄의 [다시 시도]·[취소]가 처음 포커스다(로그인 화면에서 [설정]으로 온다)
	var retry := settings.connection_indicator().get_node("%CancelButton") as Control
	pad.keeper = FocusKeeper.attach(settings, func() -> Control: return retry if retry.visible else options,
		func() -> String: return translator.t("ui.pad.hint.window"))
	pad.keeper.translator = translator
	(settings.get_node("%LogoutButton") as Button).set_meta("pad_confirm", "ui.pad.confirm.logout")
	(settings.get_node("%QuitButton") as Button).set_meta("pad_confirm", "ui.pad.confirm.quit")
	pad.apply_config()
	return pad


func _init() -> void:
	add_child(_title)
	add_child(_swap)
	var row := HBoxContainer.new()
	row.add_child(_glyphs_label)
	for i: int in PadGlyphs.STYLES.size():
		_glyphs.add_item("", i)
	row.add_child(_glyphs)
	add_child(row)
	add_child(_deadzone_label)
	_deadzone.min_value = PadInput.DEADZONE_MIN
	_deadzone.max_value = PadInput.DEADZONE_MAX
	_deadzone.step = 0.05
	_deadzone.custom_minimum_size = Vector2(220, 24)
	add_child(_deadzone)
	add_child(_rumble)
	_rumble.visible = not OS.has_feature("web")
	_swap.toggled.connect(func(on: bool) -> void:
		_config.pad_swap = on
		_save())
	_glyphs.item_selected.connect(func(index: int) -> void:
		_config.pad_glyphs = PadGlyphs.STYLES[index]
		_save())
	_deadzone.value_changed.connect(func(value: float) -> void:
		_config.pad_deadzone = value
		_save())
	_rumble.toggled.connect(func(on: bool) -> void:
		_config.pad_rumble = on
		_save())


func _ready() -> void:
	Input.joy_connection_changed.connect(func(_device: int, _connected: bool) -> void: refresh_visible())
	if _translator != null:
		_translator.locale_changed.connect(func(_locale: String) -> void: apply_texts())
	visibility_changed.connect(apply_texts)
	apply_texts()


## 저장된 값을 컨트롤과 `PadInput`·`PadGlyphs` 에 건다.
func apply_config() -> void:
	_swap.set_pressed_no_signal(_config.pad_swap)
	_glyphs.select(maxi(0, PadGlyphs.STYLES.find(_config.pad_glyphs)))
	_deadzone.set_value_no_signal(_config.pad_deadzone)
	_rumble.set_pressed_no_signal(_config.pad_rumble)
	_apply()


func _save() -> void:
	_apply()
	_config.save()
	apply_texts()


func _apply() -> void:
	if PadInput.swapped != _config.pad_swap:
		PadInput.set_swapped(_config.pad_swap)
	PadGlyphs.style = _config.pad_glyphs if PadGlyphs.STYLES.has(_config.pad_glyphs) else PadGlyphs.AUTO
	PadInput.set_deadzone(_config.pad_deadzone)
	PadInput.rumble_on = _config.pad_rumble


## 패드가 연결되어 있거나 패드를 쓰고 있을 때만 보인다.
func refresh_visible() -> void:
	visible = PadInput.using_pad or not Input.get_connected_joypads().is_empty()


func _process(_delta: float) -> void:
	if get_parent() is Control and (get_parent() as Control).is_visible_in_tree():
		refresh_visible()


func apply_texts() -> void:
	if _translator == null:
		return
	_title.text = _translator.t("ui.settings.pad.title")
	_swap.text = _translator.t("ui.settings.pad.swap")
	_glyphs_label.text = _translator.t("ui.settings.pad.glyphs")
	for i: int in PadGlyphs.STYLES.size():
		_glyphs.set_item_text(i, _translator.t("ui.settings.pad.glyphs." + PadGlyphs.STYLES[i]))
	_deadzone_label.text = _translator.t("ui.settings.pad.deadzone", {"value": "%.2f" % _deadzone.value})
	_rumble.text = _translator.t("ui.settings.pad.rumble")
